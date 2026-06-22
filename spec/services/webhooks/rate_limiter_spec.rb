require "rails_helper"

RSpec.describe Webhooks::RateLimiter do
  let(:now) { Time.zone.parse("2026-06-21 12:00:00") }
  let(:subscription) do
    create(:webhook_subscription, max_deliveries_per_minute: 2)
  end

  def create_attempt(attempted_at:)
    delivery = create(
      :webhook_delivery,
      shop: subscription.shop,
      webhook_subscription: subscription
    )
    create(
      :webhook_delivery_attempt,
      webhook_delivery: delivery,
      attempted_at: attempted_at
    )
  end

  it "allows delivery when recent attempts are under the limit" do
    create_attempt(attempted_at: now - 30.seconds)

    expect(described_class.allowed?(subscription: subscription, now: now)).to be(true)
  end

  it "blocks delivery when recent attempts are at the limit" do
    create_attempt(attempted_at: now - 30.seconds)
    create_attempt(attempted_at: now - 10.seconds)

    expect(described_class.allowed?(subscription: subscription, now: now)).to be(false)
  end
end
