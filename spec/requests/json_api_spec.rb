require "rails_helper"

RSpec.describe "JSON API", type: :request do
  describe "webhook events" do
    let(:shop) { create(:shop) }
    let(:event_params) do
      {
        shop_id: shop.id,
        topic: "order.created",
        payload: {
          order_id: 123,
          total: "99.99"
        },
        idempotency_key: "event-abc-123"
      }
    end

    it "creates a webhook event with the idempotency key in the body" do
      create_list(
        :webhook_subscription,
        2,
        shop: shop,
        topic: "order.created",
        active: true
      )

      expect do
        post webhook_events_path,
             params: { webhook_event: event_params },
             as: :json
      end.to change(WebhookEvent, :count).by(1)

      body = response.parsed_body

      expect(response).to have_http_status(:created)
      expect(body.dig("webhook_event", "payload")).to eq(
        "order_id" => 123,
        "total" => "99.99"
      )
      expect(body.dig("metadata", "deliveries_created")).to eq(2)
    end

    it "creates a webhook event with the Idempotency-Key header" do
      header_params = event_params.except(:idempotency_key)

      expect do
        post webhook_events_path,
             params: { webhook_event: header_params },
             headers: { "Idempotency-Key" => "header-event-123" },
             as: :json
      end.to change(WebhookEvent, :count).by(1)

      expect(response).to have_http_status(:created)
      expect(response.parsed_body.dig("webhook_event", "idempotency_key"))
        .to eq("header-event-123")
    end

    it "returns idempotency_key_required when body and header are missing" do
      missing_key_params = event_params.except(:idempotency_key)

      post webhook_events_path,
           params: { webhook_event: missing_key_params },
           as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code"))
        .to eq(Webhooks::Errors::IDEMPOTENCY_KEY_REQUIRED)
    end

    it "returns the same event for a duplicate Idempotency-Key header" do
      header_params = event_params.except(:idempotency_key)
      headers = { "Idempotency-Key" => "header-event-123" }

      post webhook_events_path,
           params: { webhook_event: header_params },
           headers: headers,
           as: :json
      event_id = response.parsed_body.dig("webhook_event", "id")

      expect do
        post webhook_events_path,
             params: { webhook_event: header_params },
             headers: headers,
             as: :json
      end.not_to change(WebhookEvent, :count)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig("webhook_event", "id")).to eq(event_id)
    end

    it "does not duplicate deliveries for a duplicate Idempotency-Key header" do
      create(:webhook_subscription, shop: shop, topic: "order.created", active: true)
      header_params = event_params.except(:idempotency_key)
      headers = { "Idempotency-Key" => "header-event-123" }

      post webhook_events_path,
           params: { webhook_event: header_params },
           headers: headers,
           as: :json

      expect do
        post webhook_events_path,
             params: { webhook_event: header_params },
             headers: headers,
             as: :json
      end.not_to change(WebhookDelivery, :count)
    end

    it "returns a structured error for an invalid payload" do
      invalid_params = event_params.merge(payload: %w[not an object])

      post webhook_events_path,
           params: { webhook_event: invalid_params },
           as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body).to eq(
        "error" => {
          "code" => Webhooks::Errors::INVALID_PAYLOAD,
          "message" => "Payload must be a JSON object."
        }
      )
    end

    it "returns webhook events" do
      event = create(:webhook_event, shop: shop, topic: "order.created")

      get webhook_events_path, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.fetch("webhook_events")).to include(
        hash_including(
          "id" => event.id,
          "shop_id" => shop.id,
          "topic" => "order.created"
        )
      )
    end

    it "returns an event with its deliveries" do
      event = create(:webhook_event, shop: shop, topic: "order.created")
      delivery = create(:webhook_delivery, shop: shop, webhook_event: event)

      get webhook_event_path(event), as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig("webhook_event", "id")).to eq(event.id)
      expect(response.parsed_body.fetch("webhook_deliveries")).to include(
        hash_including("id" => delivery.id)
      )
    end
  end

  describe "webhook deliveries" do
    it "returns webhook deliveries" do
      delivery = create(:webhook_delivery, status: "retrying")

      get webhook_deliveries_path, params: { status: "retrying" }, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.fetch("webhook_deliveries")).to include(
        hash_including(
          "id" => delivery.id,
          "status" => "retrying"
        )
      )
    end

    it "defaults the limit to 25" do
      create_deliveries(30)

      get webhook_deliveries_path, as: :json

      expect(response.parsed_body.fetch("webhook_deliveries").size).to eq(25)
      expect(response.parsed_body.dig("pagination", "limit")).to eq(25)
    end

    it "caps the limit at 100" do
      create_deliveries(105)

      get webhook_deliveries_path, params: { limit: 500 }, as: :json

      expect(response.parsed_body.fetch("webhook_deliveries").size).to eq(100)
      expect(response.parsed_body.dig("pagination", "limit")).to eq(100)
    end

    it "applies the requested offset" do
      older = create(:webhook_delivery, created_at: 2.minutes.ago)
      newer = create(:webhook_delivery, created_at: 1.minute.ago)

      get webhook_deliveries_path, params: { limit: 1, offset: 1 }, as: :json

      expect(response.parsed_body.fetch("webhook_deliveries").sole.fetch("id"))
        .to eq(older.id)
      expect(response.parsed_body.dig("pagination", "offset")).to eq(1)
      expect(newer.id).not_to eq(older.id)
    end

    it "includes pagination metadata" do
      create_deliveries(3)

      get webhook_deliveries_path,
          params: { status: "pending", limit: 10, offset: 0 },
          as: :json

      expect(response.parsed_body.fetch("pagination")).to eq(
        "limit" => 10,
        "offset" => 0,
        "count" => 3
      )
    end

    it "returns a delivery with its attempts" do
      delivery = create(:webhook_delivery)
      attempt = create(:webhook_delivery_attempt, webhook_delivery: delivery)

      get webhook_delivery_path(delivery), as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig("webhook_delivery", "id")).to eq(delivery.id)
      expect(response.parsed_body.fetch("webhook_delivery_attempts")).to include(
        hash_including("id" => attempt.id)
      )
    end

    it "queues an immediate retry" do
      delivery = create(:webhook_delivery, status: "retrying")

      expect do
        post retry_now_webhook_delivery_path(delivery), as: :json
      end.to have_enqueued_job(DeliverWebhookJob).with(delivery.id)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig("webhook_delivery", "id")).to eq(delivery.id)
    end

    it "cancels a delivery" do
      delivery = create(:webhook_delivery, status: "pending")

      post cancel_webhook_delivery_path(delivery), as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig("webhook_delivery", "status")).to eq("cancelled")
      expect(delivery.reload).to be_cancelled
    end
  end

  def create_deliveries(count)
    shop = create(:shop)
    event = create(:webhook_event, shop: shop)
    subscription = create(:webhook_subscription, shop: shop)

    create_list(
      :webhook_delivery,
      count,
      shop: shop,
      webhook_event: event,
      webhook_subscription: subscription
    )
  end
end
