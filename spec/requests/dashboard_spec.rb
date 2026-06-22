require "rails_helper"

RSpec.describe "Dashboard", type: :request do
  describe "GET /" do
    it "returns a successful response containing the dashboard summary" do
      get "/"

      expect(response).to have_http_status(:success)
      expect(response.body).to include("Webhook Delivery Platform")
      expect(response.body).to include("Dashboard Summary")
      expect(response.body).to include("Shops")
      expect(response.body).to include("Webhook Subscriptions")
      expect(response.body).to include("Webhook Events")
      expect(response.body).to include("Pending Deliveries")
      expect(response.body).to include("Delivered Deliveries")
      expect(response.body).to include("Retrying Deliveries")
      expect(response.body).to include("Dead Deliveries")
      expect(response.body).to include(%(href="#{shops_path}"))
      expect(response.body).to include(%(href="#{webhook_subscriptions_path}"))
      expect(response.body).to include(%(href="#{webhook_events_path}"))
      expect(response.body).to include(%(href="#{webhook_deliveries_path}"))
      expect(response.body).to include(%(href="#{metrics_path}"))
    end
  end
end
