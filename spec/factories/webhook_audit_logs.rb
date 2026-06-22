FactoryBot.define do
  factory :webhook_audit_log do
    shop
    webhook_event { nil }
    webhook_delivery { nil }
    event { "webhook_event_published" }
    message { "Webhook event published" }
    metadata { {} }
  end
end
