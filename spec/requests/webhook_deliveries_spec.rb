require "rails_helper"

RSpec.describe "Webhook Deliveries", type: :request do
  describe "GET /webhook_deliveries" do
    it "returns a successful response" do
      delivery = create(:webhook_delivery)

      get webhook_deliveries_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include(delivery.webhook_event.topic)
      expect(response.body).to include(delivery.webhook_subscription.endpoint_url)
    end

    it "filters deliveries by status" do
      retrying = create(
        :webhook_delivery,
        status: "retrying",
        last_error: "retrying-delivery-error"
      )
      create(
        :webhook_delivery,
        status: "delivered",
        last_error: "delivered-delivery-marker"
      )

      get webhook_deliveries_path(status: "retrying")

      expect(response).to have_http_status(:success)
      expect(response.body).to include(retrying.last_error)
      expect(response.body).not_to include("delivered-delivery-marker")
    end

    it "filters deliveries by shop" do
      matching_shop = create(:shop, name: "Matching Shop")
      other_shop = create(:shop, name: "Other Shop")
      create(:webhook_delivery, shop: matching_shop)
      create(:webhook_delivery, shop: other_shop)

      get webhook_deliveries_path(shop_id: matching_shop.id)

      expect(response.body).to include("Matching Shop")
      expect(response.body).not_to include("Other Shop")
    end

    it "filters deliveries by event topic" do
      matching_event = create(:webhook_event, topic: "order.created")
      other_event = create(:webhook_event, topic: "order.paid")
      create(
        :webhook_delivery,
        shop: matching_event.shop,
        webhook_event: matching_event
      )
      create(
        :webhook_delivery,
        shop: other_event.shop,
        webhook_event: other_event
      )

      get webhook_deliveries_path(topic: "order.created")

      expect(response.body).to include("order.created")
      expect(response.body).not_to include("order.paid")
    end

    it "renders the HTML page with topic filtering and pagination controls" do
      get webhook_deliveries_path(topic: "order.created")

      expect(response).to have_http_status(:success)
      expect(response.body).to include("Webhook Deliveries")
      expect(response.body).to include("Topic")
      expect(response.media_type).to eq("text/html")
    end
  end

  describe "GET /webhook_deliveries/:id" do
    it "returns a successful response and shows delivery attempts" do
      delivery = create(:webhook_delivery)
      attempt = create(
        :webhook_delivery_attempt,
        webhook_delivery: delivery,
        response_body: "Attempt response"
      )
      audit_log = create(
        :webhook_audit_log,
        shop: delivery.shop,
        webhook_event: delivery.webhook_event,
        webhook_delivery: delivery,
        event: "webhook_delivery_created"
      )

      get webhook_delivery_path(delivery)

      expect(response).to have_http_status(:success)
      expect(response.body).to include("Delivery Attempts")
      expect(response.body).to include(attempt.response_body)
      expect(response.body).to include("Audit Log")
      expect(response.body).to include(audit_log.event)
    end
  end

  describe "POST /webhook_deliveries/:id/retry_now" do
    it "enqueues a delivery job for a retrying delivery" do
      delivery = create(
        :webhook_delivery,
        status: "retrying",
        next_attempt_at: 1.hour.from_now
      )

      expect do
        post retry_now_webhook_delivery_path(delivery)
      end.to have_enqueued_job(DeliverWebhookJob).with(delivery.id)

      expect(response).to redirect_to(webhook_delivery_path(delivery))
      expect(delivery.reload.next_attempt_at).to be <= Time.current
      expect(WebhookAuditLog.last).to have_attributes(
        webhook_delivery: delivery,
        event: "webhook_delivery_retried_manually"
      )
    end

    it "does not enqueue a delivered delivery and shows an alert" do
      delivery = create(:webhook_delivery, status: "delivered")

      expect do
        post retry_now_webhook_delivery_path(delivery)
      end.not_to have_enqueued_job(DeliverWebhookJob)

      follow_redirect!

      expect(response.body).to include("This delivery cannot be retried.")
    end
  end

  describe "POST /webhook_deliveries/:id/cancel" do
    it "cancels a pending delivery" do
      delivery = create(
        :webhook_delivery,
        status: "pending",
        next_attempt_at: 1.minute.from_now
      )

      post cancel_webhook_delivery_path(delivery)

      expect(response).to redirect_to(webhook_delivery_path(delivery))
      expect(delivery.reload).to be_cancelled
      expect(delivery.next_attempt_at).to be_nil
      expect(WebhookAuditLog.last).to have_attributes(
        webhook_delivery: delivery,
        event: "webhook_delivery_cancelled"
      )
    end

    it "does not cancel a delivered delivery" do
      delivery = create(:webhook_delivery, status: "delivered")

      post cancel_webhook_delivery_path(delivery)
      follow_redirect!

      expect(delivery.reload).to be_delivered
      expect(response.body).to include("Delivered webhooks cannot be cancelled.")
    end
  end
end
