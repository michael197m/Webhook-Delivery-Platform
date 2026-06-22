FactoryBot.define do
  factory :webhook_subscription do
    shop
    topic { "orders/create" }
    endpoint_url { Faker::Internet.url(scheme: "https") }
    active { true }
    secret { Faker::Alphanumeric.alphanumeric(number: 32) }
    max_deliveries_per_minute { 60 }
  end
end
