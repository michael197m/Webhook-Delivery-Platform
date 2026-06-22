require "rails_helper"

RSpec.describe Webhooks::PublishEvent do
  subject(:publish_event) do
    described_class.call(
      shop_id: shop.id,
      topic: topic,
      payload: payload,
      idempotency_key: idempotency_key
    )
  end

  let(:shop) { create(:shop) }
  let(:topic) { "order.created" }
  let(:payload) { { "order_id" => 123 } }
  let(:idempotency_key) { "event-123" }

  def call_service
    described_class.call(
      shop_id: shop.id,
      topic: topic,
      payload: payload,
      idempotency_key: idempotency_key
    )
  end

  it "creates a webhook event" do
    expect { publish_event }.to change(WebhookEvent, :count).by(1)

    event = publish_event.data

    expect(event).to have_attributes(
      shop: shop,
      topic: topic,
      payload: payload,
      idempotency_key: idempotency_key
    )
  end

  it "creates audit logs for the published event and new deliveries" do
    create(:webhook_subscription, shop: shop, topic: topic, active: true)

    expect { publish_event }.to change(WebhookAuditLog, :count).by(2)

    expect(WebhookAuditLog.pluck(:event)).to contain_exactly(
      "webhook_event_published",
      "webhook_delivery_created"
    )
  end

  it "creates a delivery for a matching active subscription" do
    subscription = create(:webhook_subscription, shop: shop, topic: topic, active: true)

    expect { publish_event }.to change(WebhookDelivery, :count).by(1)

    delivery = WebhookDelivery.last
    expect(delivery).to have_attributes(
      shop: shop,
      webhook_subscription: subscription,
      status: "pending",
      attempt_count: 0
    )
    expect(delivery.webhook_event).to eq(publish_event.data)
    expect(delivery.next_attempt_at).to be_present
  end

  it "does not create a delivery for an inactive subscription" do
    create(:webhook_subscription, shop: shop, topic: topic, active: false)

    expect { publish_event }.not_to change(WebhookDelivery, :count)
  end

  it "does not create a delivery for a different topic" do
    create(:webhook_subscription, shop: shop, topic: "order.paid", active: true)

    expect { publish_event }.not_to change(WebhookDelivery, :count)
  end

  it "creates multiple deliveries for matching active subscriptions" do
    create_list(:webhook_subscription, 3, shop: shop, topic: topic, active: true)

    expect { publish_event }.to change(WebhookDelivery, :count).by(3)
  end

  it "enqueues a delivery job for each newly created delivery" do
    create_list(:webhook_subscription, 2, shop: shop, topic: topic, active: true)

    expect { publish_event }.to have_enqueued_job(DeliverWebhookJob).exactly(2).times
  end

  it "returns the existing event for a duplicate idempotency key" do
    existing_event = create(
      :webhook_event,
      shop: shop,
      topic: topic,
      payload: payload,
      idempotency_key: idempotency_key
    )

    result = publish_event

    expect(result).to be_success
    expect(result.data).to eq(existing_event)
    expect(WebhookEvent.count).to eq(1)
  end

  it "does not create duplicate deliveries for a duplicate idempotency key" do
    subscription = create(:webhook_subscription, shop: shop, topic: topic, active: true)
    first_result = call_service
    original_delivery = first_result.data.webhook_deliveries.find_by!(
      webhook_subscription: subscription
    )

    expect { call_service }.not_to change(WebhookDelivery, :count)
    expect(original_delivery.reload).to be_present
  end

  it "does not enqueue delivery jobs for a duplicate idempotency key" do
    create(:webhook_subscription, shop: shop, topic: topic, active: true)
    call_service

    expect do
      call_service
    end.not_to(change { ActiveJob::Base.queue_adapter.enqueued_jobs.size })
  end

  it "does not create duplicate audit logs for an idempotent publish" do
    create(:webhook_subscription, shop: shop, topic: topic, active: true)
    call_service

    expect { call_service }.not_to change(WebhookAuditLog, :count)
  end

  it "returns SHOP_NOT_FOUND when the shop does not exist" do
    result = described_class.call(
      shop_id: 0,
      topic: topic,
      payload: payload,
      idempotency_key: idempotency_key
    )

    expect(result).to be_failure
    expect(result.error).to eq(Webhooks::Errors::SHOP_NOT_FOUND)
  end

  it "returns INVALID_TOPIC when the topic is blank" do
    result = described_class.call(
      shop_id: shop.id,
      topic: " ",
      payload: payload,
      idempotency_key: idempotency_key
    )

    expect(result).to be_failure
    expect(result.error).to eq(Webhooks::Errors::INVALID_TOPIC)
  end

  it "returns INVALID_PAYLOAD when the payload is not a hash" do
    result = described_class.call(
      shop_id: shop.id,
      topic: topic,
      payload: "invalid",
      idempotency_key: idempotency_key
    )

    expect(result).to be_failure
    expect(result.error).to eq(Webhooks::Errors::INVALID_PAYLOAD)
  end

  it "returns IDEMPOTENCY_KEY_REQUIRED when the idempotency key is missing" do
    result = described_class.call(
      shop_id: shop.id,
      topic: topic,
      payload: payload,
      idempotency_key: nil
    )

    expect(result).to be_failure
    expect(result.error).to eq(Webhooks::Errors::IDEMPOTENCY_KEY_REQUIRED)
  end

  it "includes the number of deliveries created in metadata" do
    create_list(:webhook_subscription, 2, shop: shop, topic: topic, active: true)

    result = publish_event

    expect(result.metadata).to eq(deliveries_created: 2)
  end
end
