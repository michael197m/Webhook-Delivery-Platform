module Webhooks
  module Errors
    # Shared constants prevent typo-based bugs across service and controller boundaries.
    SHOP_NOT_FOUND = "shop_not_found".freeze
    INVALID_TOPIC = "invalid_topic".freeze
    INVALID_PAYLOAD = "invalid_payload".freeze
    IDEMPOTENCY_KEY_REQUIRED = "idempotency_key_required".freeze
    DELIVERY_NOT_FOUND = "delivery_not_found".freeze
    DELIVERY_ALREADY_FINAL = "delivery_already_final".freeze
    SUBSCRIPTION_NOT_FOUND = "subscription_not_found".freeze
    HTTP_TIMEOUT = "http_timeout".freeze
    HTTP_ERROR = "http_error".freeze
    NETWORK_ERROR = "network_error".freeze
    MAX_ATTEMPTS_EXHAUSTED = "max_attempts_exhausted".freeze
    RATE_LIMITED = "rate_limited".freeze
  end
end
