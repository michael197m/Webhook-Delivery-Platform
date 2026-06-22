require "rails_helper"

RSpec.describe "Webhook Events", type: :request do
  describe "GET /webhook_events" do
    it "returns a successful response" do
      event = create(:webhook_event)

      get webhook_events_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include(event.shop.name)
      expect(response.body).to include(event.topic)
    end
  end

  describe "GET /webhook_events/new" do
    it "returns a successful response" do
      create(:shop, name: "Demo Shop")

      get new_webhook_event_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include("Publish Webhook Event")
      expect(response.body).to include("Demo Shop")
      expect(response.body).to include("order_id")
    end
  end

  describe "POST /webhook_events" do
    let(:shop) { create(:shop) }
    let(:event_params) do
      {
        shop_id: shop.id,
        topic: "order.created",
        payload: JSON.generate(order_id: 123),
        idempotency_key: "event-123"
      }
    end

    it "creates a webhook event with valid parameters" do
      expect do
        post webhook_events_path, params: { webhook_event: event_params }
      end.to change(WebhookEvent, :count).by(1)

      event = WebhookEvent.order(:created_at).last

      expect(response).to redirect_to(webhook_event_path(event))
      expect(event.payload).to eq("order_id" => 123)
    end

    it "creates a delivery for a matching active subscription" do
      subscription = create(
        :webhook_subscription,
        shop: shop,
        topic: "order.created",
        active: true
      )

      expect do
        post webhook_events_path, params: { webhook_event: event_params }
      end.to change(WebhookDelivery, :count).by(1)

      expect(WebhookDelivery.last.webhook_subscription).to eq(subscription)
    end

    it "does not create an event when the payload is invalid JSON" do
      invalid_params = event_params.merge(payload: "{invalid")

      expect do
        post webhook_events_path, params: { webhook_event: invalid_params }
      end.not_to change(WebhookEvent, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Payload must be valid JSON.")
    end

    it "does not duplicate an event with the same idempotency key" do
      post webhook_events_path, params: { webhook_event: event_params }
      existing_event = WebhookEvent.find_by!(shop: shop, idempotency_key: "event-123")

      expect do
        post webhook_events_path, params: { webhook_event: event_params }
      end.not_to change(WebhookEvent, :count)

      expect(response).to redirect_to(webhook_event_path(existing_event))
    end
  end

  describe "GET /webhook_events/:id" do
    it "returns a successful response containing the topic" do
      event = create(:webhook_event, topic: "order.created")
      audit_log = create(
        :webhook_audit_log,
        shop: event.shop,
        webhook_event: event,
        event: "webhook_event_published"
      )

      get webhook_event_path(event)

      expect(response).to have_http_status(:success)
      expect(response.body).to include("order.created")
      expect(response.body).to include("order_id")
      expect(response.body).to include("Audit Log")
      expect(response.body).to include(audit_log.event)
    end
  end
end
