require "rails_helper"

RSpec.describe WebhookAuditLog, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:shop) }
    it { is_expected.to belong_to(:webhook_event).optional }
    it { is_expected.to belong_to(:webhook_delivery).optional }
  end

  describe "validations" do
    it { is_expected.to validate_presence_of(:event) }
  end
end
