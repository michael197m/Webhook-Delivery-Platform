require "rails_helper"

RSpec.describe "Test Receiver", type: :request do
  describe "POST /test_receiver/success" do
    it "returns a successful JSON response" do
      post "/test_receiver/success", params: { order_id: 123 }, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to eq("ok" => true)
    end

    it "accepts a JSON body" do
      post "/test_receiver/success",
           params: { event: "order.created", order_id: 123 },
           as: :json

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("application/json")
    end
  end

  describe "POST /test_receiver/failure" do
    it "returns a forced failure response" do
      post "/test_receiver/failure", params: { order_id: 123 }, as: :json

      expect(response).to have_http_status(:internal_server_error)
      expect(response.parsed_body).to eq(
        "ok" => false,
        "error" => "forced_failure"
      )
    end
  end
end
