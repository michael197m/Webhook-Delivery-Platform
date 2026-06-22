require "rails_helper"

RSpec.describe WebhookDeliveryAttempt, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:webhook_delivery) }
  end

  describe "validations" do
    it { is_expected.to validate_inclusion_of(:status).in_array(described_class::STATUSES) }
    it { is_expected.to validate_presence_of(:attempted_at) }
  end
end
