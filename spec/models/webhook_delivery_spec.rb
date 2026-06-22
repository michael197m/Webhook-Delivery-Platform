require "rails_helper"

RSpec.describe WebhookDelivery, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:shop) }
    it { is_expected.to belong_to(:webhook_event) }
    it { is_expected.to belong_to(:webhook_subscription) }
    it { is_expected.to have_many(:webhook_delivery_attempts) }
  end

  describe "validations" do
    it { is_expected.to validate_inclusion_of(:status).in_array(described_class::STATUSES) }

    it do
      expect(subject).to validate_numericality_of(:attempt_count)
        .is_greater_than_or_equal_to(0)
    end
  end

  describe "status predicates" do
    described_class::STATUSES.each do |status|
      it "reports #{status} status" do
        delivery = build(:webhook_delivery, status: status)

        expect(delivery.public_send(:"#{status}?")).to be(true)

        (described_class::STATUSES - [status]).each do |other_status|
          expect(delivery.public_send(:"#{other_status}?")).to be(false)
        end
      end
    end
  end
end
