module Webhooks
  class Deliver
    FINAL_STATUSES = %w[delivered dead cancelled].freeze
    DELIVERABLE_STATUSES = %w[pending retrying].freeze

    def self.call(delivery_id:)
      new(delivery_id: delivery_id).call
    end

    def initialize(delivery_id:, retry_policy: RetryPolicy.new)
      @delivery_id = delivery_id
      @retry_policy = retry_policy
    end

    def call
      delivery = WebhookDelivery.find_by(id: delivery_id)
      return ApplicationServiceResult.failure(error: Errors::DELIVERY_NOT_FOUND) unless delivery
      return ApplicationServiceResult.success(data: delivery) if final?(delivery)
      return ApplicationServiceResult.success(data: delivery) unless claim(delivery)

      return ApplicationServiceResult.success(data: rate_limit(delivery)) unless allowed?(delivery)

      ApplicationServiceResult.success(data: finalize(delivery, deliver_http(delivery)))
    end

    private

    attr_reader :delivery_id, :retry_policy

    def claim(delivery)
      delivery.with_lock do
        return false if final?(delivery)
        return false unless DELIVERABLE_STATUSES.include?(delivery.status)

        delivery.update!(status: "delivering")
        true
      end
    end

    def finalize(delivery, response)
      attempted_at = Time.current

      delivery.with_lock do
        create_attempt(delivery, response, attempted_at)
        return delivery if final?(delivery)

        update_delivery(delivery, response, attempted_at)
        log_delivery_result(delivery, response)
      end

      delivery
    end

    def allowed?(delivery)
      RateLimiter.allowed?(subscription: delivery.webhook_subscription)
    end

    def rate_limit(delivery)
      delivery.with_lock do
        return delivery if final?(delivery)

        mark_rate_limited(delivery)
        log_rate_limited(delivery)
      end

      delivery
    end

    def mark_rate_limited(delivery)
      delivery.update!(
        status: "retrying",
        next_attempt_at: 1.minute.from_now,
        last_error: Errors::RATE_LIMITED
      )
    end

    def log_rate_limited(delivery)
      create_audit_log(
        delivery,
        event: "webhook_delivery_rate_limited",
        message: "Webhook delivery rate limited",
        metadata: { next_attempt_at: delivery.next_attempt_at }
      )
    end

    def create_attempt(delivery, response, attempted_at)
      delivery.webhook_delivery_attempts.create!(
        status: attempt_status(response),
        response_code: response.status_code,
        response_body: response.body,
        error_message: response_error(response),
        duration_ms: response.duration_ms,
        attempted_at: attempted_at
      )
    end

    def update_delivery(delivery, response, attempted_at)
      attempt_count = delivery.attempt_count + 1
      attributes = response.success? ? success_attributes : failure_attributes(response, attempt_count)

      delivery.update!(
        attributes.merge(
          attempt_count: attempt_count,
          last_attempted_at: attempted_at
        )
      )
    end

    def success_attributes
      {
        status: "delivered",
        last_error: nil,
        next_attempt_at: nil
      }
    end

    def failure_attributes(response, attempt_count)
      return exhausted_attributes if retry_policy.exhausted?(attempt_count)

      {
        status: "retrying",
        last_error: response_error(response),
        next_attempt_at: retry_policy.next_retry_at(attempt_count)
      }
    end

    def exhausted_attributes
      {
        status: "dead",
        last_error: Errors::MAX_ATTEMPTS_EXHAUSTED,
        next_attempt_at: nil
      }
    end

    def attempt_status(response)
      return "success" if response.success?
      return "timeout" if response.error == Errors::HTTP_TIMEOUT

      "failure"
    end

    def response_error(response)
      return if response.success?

      response.error || Errors::HTTP_ERROR
    end

    def deliver_http(delivery)
      payload_json = JSON.generate(delivery.webhook_event.payload)
      timestamp = Time.current.to_i

      HttpClient.post_json(
        url: delivery.webhook_subscription.endpoint_url,
        body: payload_json,
        headers: request_headers(delivery, timestamp, payload_json)
      )
    end

    def request_headers(delivery, timestamp, payload_json)
      {
        "Content-Type" => "application/json",
        "X-Webhook-Id" => delivery.id.to_s,
        "X-Webhook-Topic" => delivery.webhook_event.topic,
        "X-Webhook-Timestamp" => timestamp.to_s,
        "X-Webhook-Signature" => signature(delivery, timestamp, payload_json)
      }
    end

    def signature(delivery, timestamp, payload_json)
      Signature.generate(
        secret: delivery.webhook_subscription.secret,
        timestamp: timestamp,
        payload_json: payload_json
      )
    end

    def log_delivery_result(delivery, response)
      if response.success?
        create_audit_log(
          delivery,
          event: "webhook_delivery_succeeded",
          message: "Webhook delivery succeeded",
          metadata: { response_code: response.status_code }
        )
      else
        log_delivery_failure(delivery, response)
      end
    end

    def log_delivery_failure(delivery, response)
      create_audit_log(
        delivery,
        event: "webhook_delivery_failed",
        message: "Webhook delivery failed",
        metadata: {
          response_code: response.status_code,
          error: response_error(response)
        }
      )

      delivery.dead? ? log_delivery_dead(delivery) : log_retry_scheduled(delivery)
    end

    def log_retry_scheduled(delivery)
      create_audit_log(
        delivery,
        event: "webhook_delivery_retry_scheduled",
        message: "Webhook delivery retry scheduled",
        metadata: { next_attempt_at: delivery.next_attempt_at }
      )
    end

    def log_delivery_dead(delivery)
      create_audit_log(
        delivery,
        event: "webhook_delivery_dead",
        message: "Webhook delivery marked dead",
        metadata: { attempt_count: delivery.attempt_count }
      )
    end

    def create_audit_log(delivery, event:, message:, metadata:)
      WebhookAuditLog.create!(
        shop: delivery.shop,
        webhook_event: delivery.webhook_event,
        webhook_delivery: delivery,
        event: event,
        message: message,
        metadata: metadata
      )
    end

    def final?(delivery)
      FINAL_STATUSES.include?(delivery.status)
    end
  end
end
