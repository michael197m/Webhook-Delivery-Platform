module Webhooks
  class RetryPolicy
    DEFAULT_MAX_ATTEMPTS = 5
    RETRY_DELAYS = {
      1 => 30.seconds,
      2 => 2.minutes,
      3 => 10.minutes,
      4 => 30.minutes
    }.freeze

    attr_reader :max_attempts

    def initialize(max_attempts: DEFAULT_MAX_ATTEMPTS)
      @max_attempts = max_attempts
    end

    def retryable?(attempt_count)
      !exhausted?(attempt_count)
    end

    def exhausted?(attempt_count)
      attempt_count >= max_attempts
    end

    # This deterministic backoff is predictable; production systems often add jitter.
    def next_retry_at(attempt_count, now: Time.current)
      return if exhausted?(attempt_count)

      delay = RETRY_DELAYS[attempt_count]
      now + delay if delay
    end
  end
end
