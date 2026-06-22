require "rails_helper"

RSpec.describe WebhookSubscription, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:shop) }
    it { is_expected.to have_many(:webhook_deliveries) }
  end

  describe "validations" do
    it { is_expected.to validate_presence_of(:topic) }
    it { is_expected.to validate_presence_of(:endpoint_url) }
    it { is_expected.to validate_presence_of(:secret) }
    it do
      expect(subject).to validate_numericality_of(:max_deliveries_per_minute)
        .is_greater_than(0)
    end

    it "accepts HTTP and HTTPS endpoint URLs" do
      subscription = build(:webhook_subscription)

      expect(subscription).to allow_value("http://example.com/webhooks").for(:endpoint_url)
      expect(subscription).to allow_value("https://example.com/webhooks").for(:endpoint_url)
    end

    it "rejects non-HTTP endpoint URLs" do
      subscription = build(:webhook_subscription)

      expect(subscription).not_to allow_value("ftp://example.com/webhooks").for(:endpoint_url)
      expect(subscription).not_to allow_value("not-a-url").for(:endpoint_url)
    end
  end

  describe ".active" do
    it "returns only active subscriptions" do
      active_subscription = create(:webhook_subscription, active: true)
      create(:webhook_subscription, active: false)

      expect(described_class.active).to contain_exactly(active_subscription)
    end
  end
end
