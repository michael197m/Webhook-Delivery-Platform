FactoryBot.define do
  factory :webhook_delivery_attempt do
    webhook_delivery
    status { "success" }
    response_code { 200 }
    response_body { "OK" }
    error_message { nil }
    duration_ms { 100 }
    attempted_at { Time.current }
  end
end
