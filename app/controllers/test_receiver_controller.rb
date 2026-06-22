class TestReceiverController < ApplicationController
  skip_forgery_protection

  def success
    log_request
    render json: { ok: true }
  end

  def failure
    log_request
    render json: { ok: false, error: "forced_failure" }, status: :internal_server_error
  end

  def timeout
    log_request
    sleep 6
    render json: { ok: true }
  end

  private

  def log_request
    Rails.logger.info(
      "Test receiver request headers=#{webhook_headers.to_json} body=#{request.raw_post}"
    )
  end

  def webhook_headers
    request.headers.env.filter_map do |key, value|
      next unless key == "CONTENT_TYPE" || key.start_with?("HTTP_X_WEBHOOK_")

      [key, value]
    end.to_h
  end
end
