class ApplicationController < ActionController::Base
  WEBHOOK_ERROR_MESSAGES = {
    Webhooks::Errors::SHOP_NOT_FOUND => "Shop could not be found.",
    Webhooks::Errors::INVALID_TOPIC => "Topic is required.",
    Webhooks::Errors::INVALID_PAYLOAD => "Payload must be a JSON object.",
    Webhooks::Errors::IDEMPOTENCY_KEY_REQUIRED => "Idempotency key is required.",
    Webhooks::Errors::DELIVERY_NOT_FOUND => "Webhook delivery could not be found.",
    Webhooks::Errors::DELIVERY_ALREADY_FINAL => "Webhook delivery is already final.",
    Webhooks::Errors::SUBSCRIPTION_NOT_FOUND => "Webhook subscription could not be found.",
    Webhooks::Errors::HTTP_TIMEOUT => "Webhook request timed out.",
    Webhooks::Errors::HTTP_ERROR => "Webhook endpoint returned an error.",
    Webhooks::Errors::NETWORK_ERROR => "Webhook endpoint could not be reached.",
    Webhooks::Errors::MAX_ATTEMPTS_EXHAUSTED => "Maximum delivery attempts were exhausted.",
    Webhooks::Errors::RATE_LIMITED => "Webhook subscription rate limit was reached."
  }.freeze

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  private

  def render_json_error(code, status:)
    render json: {
      error: {
        code: code,
        message: webhook_error_message(code)
      }
    }, status: status
  end

  def webhook_error_message(code)
    WEBHOOK_ERROR_MESSAGES.fetch(code, "Webhook request could not be completed.")
  end
end
