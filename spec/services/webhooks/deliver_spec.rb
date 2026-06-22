require "rails_helper"

RSpec.describe Webhooks::Deliver do
  subject(:deliver) { described_class.call(delivery_id: delivery.id) }

  let(:delivery) { create(:webhook_delivery, attempt_count: attempt_count) }
  let(:attempt_count) { 0 }

  def http_response(success:, status_code: nil, body: nil, error: nil, duration_ms: 25)
    Webhooks::HttpClient::Response.new(
      success?: success,
      status_code: status_code,
      body: body,
      duration_ms: duration_ms,
      error: error
    )
  end

  def stub_http(response)
    allow(Webhooks::HttpClient).to receive(:post_json).and_return(response)
  end

  context "with a successful HTTP response" do
    it "marks a 200 delivery as delivered" do
      stub_http(http_response(success: true, status_code: 200, body: "OK"))

      expect(deliver.data.reload).to be_delivered
    end

    it "marks a 204 delivery as delivered" do
      stub_http(http_response(success: true, status_code: 204))

      expect(deliver.data.reload).to be_delivered
    end

    it "creates a successful delivery attempt" do
      stub_http(http_response(success: true, status_code: 200, body: "OK", duration_ms: 42))

      expect { deliver }.to change(WebhookDeliveryAttempt, :count).by(1)

      expect(WebhookDeliveryAttempt.last).to have_attributes(
        status: "success",
        response_code: 200,
        response_body: "OK",
        duration_ms: 42
      )
    end

    it "increments the attempt count" do
      stub_http(http_response(success: true, status_code: 200))

      expect { deliver }.to change { delivery.reload.attempt_count }.from(0).to(1)
    end

    it "creates a succeeded audit log" do
      stub_http(http_response(success: true, status_code: 200))

      expect { deliver }.to change(WebhookAuditLog, :count).by(1)
      expect(WebhookAuditLog.last).to have_attributes(
        webhook_delivery: delivery,
        event: "webhook_delivery_succeeded"
      )
    end
  end

  context "with a failed HTTP response" do
    it "marks a 500 delivery as retrying when attempts remain" do
      stub_http(http_response(success: false, status_code: 500, body: "Error"))

      expect(deliver.data.reload).to be_retrying
      expect(delivery.reload.last_error).to eq(Webhooks::Errors::HTTP_ERROR)
    end

    it "sets the next attempt time for a 500 response" do
      now = Time.zone.parse("2026-06-21 12:00:00")
      allow(Time).to receive(:current).and_return(now)
      stub_http(http_response(success: false, status_code: 500))

      deliver

      expect(delivery.reload.next_attempt_at).to eq(now + 30.seconds)
    end

    it "creates failed and retry scheduled audit logs" do
      stub_http(http_response(success: false, status_code: 500))

      expect { deliver }.to change(WebhookAuditLog, :count).by(2)
      expect(WebhookAuditLog.pluck(:event)).to contain_exactly(
        "webhook_delivery_failed",
        "webhook_delivery_retry_scheduled"
      )
    end

    it "creates a timeout attempt" do
      stub_http(
        http_response(success: false, error: Webhooks::Errors::HTTP_TIMEOUT)
      )

      expect { deliver }.to change(WebhookDeliveryAttempt, :count).by(1)
      expect(WebhookDeliveryAttempt.last).to have_attributes(
        status: "timeout",
        error_message: Webhooks::Errors::HTTP_TIMEOUT
      )
    end

    it "creates a failure attempt for a network error" do
      stub_http(
        http_response(success: false, error: Webhooks::Errors::NETWORK_ERROR)
      )

      expect { deliver }.to change(WebhookDeliveryAttempt, :count).by(1)
      expect(WebhookDeliveryAttempt.last).to have_attributes(
        status: "failure",
        error_message: Webhooks::Errors::NETWORK_ERROR
      )
    end

    it "marks the delivery dead when max attempts are exhausted" do
      delivery.update!(attempt_count: 4)
      stub_http(http_response(success: false, status_code: 500))

      result = deliver.data.reload

      expect(result).to be_dead
      expect(result.attempt_count).to eq(5)
      expect(result.next_attempt_at).to be_nil
      expect(result.last_error).to eq(Webhooks::Errors::MAX_ATTEMPTS_EXHAUSTED)
      expect(WebhookAuditLog.where(webhook_delivery: delivery).pluck(:event)).to include(
        "webhook_delivery_dead"
      )
    end
  end

  context "when the subscription is rate limited" do
    let(:now) { Time.zone.parse("2026-06-21 12:00:00") }

    before do
      allow(Time).to receive(:current).and_return(now)
      delivery.webhook_subscription.update!(max_deliveries_per_minute: 1)
      previous_delivery = create(
        :webhook_delivery,
        shop: delivery.shop,
        webhook_subscription: delivery.webhook_subscription
      )
      create(
        :webhook_delivery_attempt,
        webhook_delivery: previous_delivery,
        attempted_at: now - 30.seconds
      )
      allow(Webhooks::HttpClient).to receive(:post_json)
    end

    it "does not send HTTP" do
      deliver

      expect(Webhooks::HttpClient).not_to have_received(:post_json)
    end

    it "marks the delivery as retrying" do
      expect(deliver.data.reload).to be_retrying
      expect(delivery.reload.last_error).to eq(Webhooks::Errors::RATE_LIMITED)
    end

    it "sets the next attempt time" do
      deliver

      expect(delivery.reload.next_attempt_at).to eq(now + 1.minute)
    end

    it "does not create a delivery attempt" do
      expect { deliver }.not_to change(WebhookDeliveryAttempt, :count)
    end

    it "creates a rate limited audit log" do
      deliver

      expect(WebhookAuditLog.last).to have_attributes(
        webhook_delivery: delivery,
        event: "webhook_delivery_rate_limited"
      )
    end
  end

  %w[delivered dead cancelled].each do |status|
    it "does not send HTTP for an already #{status} delivery" do
      allow(Webhooks::HttpClient).to receive(:post_json)
      delivery.update!(status: status)

      deliver

      expect(Webhooks::HttpClient).not_to have_received(:post_json)
    end
  end

  it "records an in-flight attempt without overwriting a cancelled delivery" do
    response = http_response(success: true, status_code: 200)
    allow(Webhooks::HttpClient).to receive(:post_json) do
      delivery.update!(status: "cancelled")
      response
    end

    expect { deliver }.to change(WebhookDeliveryAttempt, :count).by(1)
    expect(delivery.reload).to be_cancelled
  end

  it "returns DELIVERY_NOT_FOUND when the delivery does not exist" do
    result = described_class.call(delivery_id: 0)

    expect(result).to be_failure
    expect(result.error).to eq(Webhooks::Errors::DELIVERY_NOT_FOUND)
  end

  it "sends the expected headers" do
    now = Time.zone.parse("2026-06-21 12:00:00")
    allow(Time).to receive(:current).and_return(now)
    stub_http(http_response(success: true, status_code: 200))

    deliver

    expect(Webhooks::HttpClient).to have_received(:post_json).with(
      hash_including(
        headers: hash_including(
          "Content-Type" => "application/json",
          "X-Webhook-Id" => delivery.id.to_s,
          "X-Webhook-Topic" => delivery.webhook_event.topic,
          "X-Webhook-Timestamp" => now.to_i.to_s
        )
      )
    )
  end

  it "sends the event payload as the exact signed JSON string" do
    stub_http(http_response(success: true, status_code: 200))
    payload_json = JSON.generate(delivery.webhook_event.payload)

    deliver

    expect(Webhooks::HttpClient).to have_received(:post_json).with(
      hash_including(body: payload_json)
    )
  end

  it "sends a signature matching the timestamp and payload" do
    now = Time.zone.parse("2026-06-21 12:00:00")
    allow(Time).to receive(:current).and_return(now)
    stub_http(http_response(success: true, status_code: 200))
    payload_json = JSON.generate(delivery.webhook_event.payload)
    expected_signature = Webhooks::Signature.generate(
      secret: delivery.webhook_subscription.secret,
      timestamp: now.to_i,
      payload_json: payload_json
    )

    deliver

    expect(Webhooks::HttpClient).to have_received(:post_json).with(
      hash_including(
        headers: hash_including(
          "X-Webhook-Signature" => expected_signature
        )
      )
    )
  end

  it "uses the subscription secret when signing" do
    delivery.webhook_subscription.update!(secret: "subscription-secret")
    allow(Webhooks::Signature).to receive(:generate).and_call_original
    stub_http(http_response(success: true, status_code: 200))

    deliver

    expect(Webhooks::Signature).to have_received(:generate).with(
      hash_including(secret: "subscription-secret")
    )
  end

  it "uses the event payload when signing" do
    delivery.webhook_event.update!(payload: { "order_id" => 999 })
    payload_json = JSON.generate("order_id" => 999)
    allow(Webhooks::Signature).to receive(:generate).and_call_original
    stub_http(http_response(success: true, status_code: 200))

    deliver

    expect(Webhooks::Signature).to have_received(:generate).with(
      hash_including(payload_json: payload_json)
    )
  end
end
