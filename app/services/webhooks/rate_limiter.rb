module Webhooks
  class RateLimiter
    def self.allowed?(subscription:, now: Time.current)
      new(subscription: subscription, now: now).allowed?
    end

    def initialize(subscription:, now:)
      @subscription = subscription
      @now = now
    end

    def allowed?
      recent_attempts_count < subscription.max_deliveries_per_minute
    end

    private

    attr_reader :subscription, :now

    def recent_attempts_count
      WebhookDeliveryAttempt.joins(:webhook_delivery)
                            .where(webhook_deliveries: { webhook_subscription_id: subscription.id })
                            .where(attempted_at: (now - 1.minute)..)
                            .count
    end
  end
end
