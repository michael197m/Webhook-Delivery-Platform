require "rails_helper"

RSpec.describe "Webhook Subscriptions", type: :request do
  describe "GET /webhook_subscriptions" do
    it "returns a successful response" do
      subscription = create(:webhook_subscription)

      get webhook_subscriptions_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include(subscription.shop.name)
      expect(response.body).to include(subscription.topic)
    end
  end

  describe "GET /webhook_subscriptions/new" do
    it "returns a successful response" do
      create(:shop, name: "Demo Shop")

      get new_webhook_subscription_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include("New Webhook Subscription")
      expect(response.body).to include("Demo Shop")
    end
  end

  describe "POST /webhook_subscriptions" do
    let(:shop) { create(:shop) }

    it "creates a subscription with valid parameters" do
      expect do
        post webhook_subscriptions_path, params: {
          webhook_subscription: {
            shop_id: shop.id,
            topic: "order.created",
            endpoint_url: "https://example.com/webhooks/orders",
            active: true,
            secret: "provided-secret",
            max_deliveries_per_minute: 30
          }
        }
      end.to change(WebhookSubscription, :count).by(1)

      subscription = WebhookSubscription.order(:created_at).last

      expect(response).to redirect_to(webhook_subscription_path(subscription))
      expect(subscription.secret).to eq("provided-secret")
      expect(subscription.max_deliveries_per_minute).to eq(30)
    end

    it "generates a secret when none is provided" do
      post webhook_subscriptions_path, params: {
        webhook_subscription: {
          shop_id: shop.id,
          topic: "order.paid",
          endpoint_url: "https://example.com/webhooks/payments",
          active: true,
          secret: ""
        }
      }

      subscription = WebhookSubscription.order(:created_at).last

      expect(subscription.secret).to be_present
      expect(subscription.secret.length).to eq(64)
    end

    it "does not create a subscription with an invalid endpoint URL" do
      expect do
        post webhook_subscriptions_path, params: {
          webhook_subscription: {
            shop_id: shop.id,
            topic: "order.created",
            endpoint_url: "not-a-url",
            active: true,
            secret: "provided-secret"
          }
        }
      end.not_to change(WebhookSubscription, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Endpoint url is invalid")
    end
  end

  describe "GET /webhook_subscriptions/:id" do
    it "returns a successful response" do
      subscription = create(
        :webhook_subscription,
        topic: "order.created",
        max_deliveries_per_minute: 45
      )

      get webhook_subscription_path(subscription)

      expect(response).to have_http_status(:success)
      expect(response.body).to include("order.created")
      expect(response.body).to include(subscription.secret.first(6))
      expect(response.body).not_to include(subscription.secret)
      expect(response.body).to include("Maximum Deliveries per Minute")
      expect(response.body).to include("45")
    end
  end

  describe "PATCH /webhook_subscriptions/:id" do
    it "updates the endpoint URL without changing the secret" do
      subscription = create(:webhook_subscription, secret: "unchanged-secret")

      patch webhook_subscription_path(subscription), params: {
        webhook_subscription: {
          topic: subscription.topic,
          endpoint_url: "https://example.com/webhooks/updated",
          active: subscription.active,
          max_deliveries_per_minute: 25,
          secret: "replacement-secret"
        }
      }

      expect(response).to redirect_to(webhook_subscription_path(subscription))
      expect(subscription.reload.endpoint_url).to eq("https://example.com/webhooks/updated")
      expect(subscription.secret).to eq("unchanged-secret")
      expect(subscription.max_deliveries_per_minute).to eq(25)
    end
  end

  describe "POST /webhook_subscriptions/:id/deactivate" do
    it "sets the subscription to inactive" do
      subscription = create(:webhook_subscription, active: true)

      post deactivate_webhook_subscription_path(subscription)

      expect(response).to redirect_to(webhook_subscription_path(subscription))
      expect(subscription.reload).not_to be_active
    end
  end

  describe "POST /webhook_subscriptions/:id/activate" do
    it "sets the subscription to active" do
      subscription = create(:webhook_subscription, active: false)

      post activate_webhook_subscription_path(subscription)

      expect(response).to redirect_to(webhook_subscription_path(subscription))
      expect(subscription.reload).to be_active
    end
  end
end
