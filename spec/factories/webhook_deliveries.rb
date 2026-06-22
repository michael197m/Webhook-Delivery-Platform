FactoryBot.define do
  factory :webhook_delivery do
    shop
    webhook_event { association(:webhook_event, shop: shop) }
    webhook_subscription { association(:webhook_subscription, shop: shop) }
    status { "pending" }
    attempt_count { 0 }
    next_attempt_at { nil }
    last_attempted_at { nil }
    last_error { nil }
  end
end
