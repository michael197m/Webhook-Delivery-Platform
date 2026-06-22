require "rails_helper"

RSpec.describe WebhookEvent, type: :model do
  subject(:webhook_event) { build(:webhook_event) }

  describe "associations" do
    it { is_expected.to belong_to(:shop) }
    it { is_expected.to have_many(:webhook_deliveries) }
  end

  describe "validations" do
    it { is_expected.to validate_presence_of(:topic) }
    it { is_expected.to validate_presence_of(:idempotency_key) }
    it { is_expected.to validate_presence_of(:payload) }

    it "validates idempotency key uniqueness within a shop" do
      existing_event = create(:webhook_event)

      duplicate = build(
        :webhook_event,
        shop: existing_event.shop,
        idempotency_key: existing_event.idempotency_key
      )

      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:idempotency_key]).to include("has already been taken")
    end

    it "allows the same idempotency key for different shops" do
      existing_event = create(:webhook_event)
      event_for_another_shop = build(
        :webhook_event,
        idempotency_key: existing_event.idempotency_key
      )

      expect(event_for_another_shop).to be_valid
    end
  end
end
