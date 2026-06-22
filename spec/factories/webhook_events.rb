FactoryBot.define do
  factory :webhook_event do
    shop
    topic { "orders/create" }
    payload { { "order_id" => Faker::Number.number(digits: 8) } }
    sequence(:idempotency_key) { |number| "event-#{number}" }
  end
end
