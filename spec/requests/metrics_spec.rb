require "rails_helper"

RSpec.describe "Metrics", type: :request do
  describe "GET /metrics" do
    it "returns a successful response with metric labels" do
      get metrics_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include("Total deliveries")
      expect(response.body).to include("Dead deliveries")
      expect(response.body).to include("Average duration")
    end
  end
end
