require "securerandom"

demo_shop = Shop.find_or_create_by!(name: "Demo Shop")

subscriptions = [
  {
    topic: "order.created",
    endpoint_url: "https://example.com/webhooks/orders",
    active: true
  },
  {
    topic: "order.paid",
    endpoint_url: "https://example.com/webhooks/payments",
    active: true
  },
  {
    topic: "inventory.low",
    endpoint_url: "https://example.com/webhooks/inventory",
    active: false
  },
  {
    topic: "test.success",
    endpoint_url: "http://127.0.0.1:3000/test_receiver/success",
    active: true
  },
  {
    topic: "test.failure",
    endpoint_url: "http://127.0.0.1:3000/test_receiver/failure",
    active: true
  }
]

subscriptions.each do |attributes|
  demo_shop.webhook_subscriptions.find_or_create_by!(attributes) do |subscription|
    subscription.secret = SecureRandom.hex(32)
  end
end
