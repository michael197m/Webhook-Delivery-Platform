require "rails_helper"

RSpec.describe "Shops", type: :request do
  describe "GET /shops" do
    it "returns a successful response with shops ordered by name" do
      create(:shop, name: "Zulu Shop")
      create(:shop, name: "Alpha Shop")

      get shops_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include("Shops")
      expect(response.body.index("Alpha Shop")).to be < response.body.index("Zulu Shop")
    end
  end

  describe "GET /shops/new" do
    it "returns a successful response" do
      get new_shop_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include("New Shop")
    end
  end

  describe "POST /shops" do
    context "with valid parameters" do
      it "creates a shop and redirects to its show page" do
        expect do
          post shops_path, params: { shop: { name: "Example Shop" } }
        end.to change(Shop, :count).by(1)

        shop = Shop.order(:created_at).last

        expect(response).to redirect_to(shop_path(shop))
      end
    end

    context "with invalid parameters" do
      it "does not create a shop and renders validation errors" do
        expect do
          post shops_path, params: { shop: { name: "" } }
        end.not_to change(Shop, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("Name can&#39;t be blank")
      end
    end
  end

  describe "GET /shops/:id" do
    it "returns a successful response containing the shop name" do
      shop = create(:shop, name: "Demo Shop")

      get shop_path(shop)

      expect(response).to have_http_status(:success)
      expect(response.body).to include("Demo Shop")
    end
  end
end
