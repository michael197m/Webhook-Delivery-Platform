class MetricsController < ApplicationController
  def index
    load_delivery_metrics
    load_attempt_metrics
    @top_dead_subscriptions = top_dead_subscriptions
  end

  private

  def load_delivery_metrics
    @total_deliveries = WebhookDelivery.count
    @pending_deliveries = delivery_count("pending")
    @delivered_deliveries = delivery_count("delivered")
    @retrying_deliveries = delivery_count("retrying")
    @dead_deliveries = delivery_count("dead")
    @cancelled_deliveries = delivery_count("cancelled")
  end

  def load_attempt_metrics
    @total_attempts = WebhookDeliveryAttempt.count
    @successful_attempts = attempt_count("success")
    @failed_attempts = attempt_count("failure")
    @timeout_attempts = attempt_count("timeout")
    @average_duration_ms = WebhookDeliveryAttempt.where.not(duration_ms: nil).average(:duration_ms)
  end

  def delivery_count(status)
    WebhookDelivery.where(status: status).count
  end

  def attempt_count(status)
    WebhookDeliveryAttempt.where(status: status).count
  end

  def top_dead_subscriptions
    WebhookSubscription.joins(:webhook_deliveries)
                       .where(webhook_deliveries: { status: "dead" })
                       .group("webhook_subscriptions.id")
                       .select(
                         "webhook_subscriptions.*",
                         "COUNT(webhook_deliveries.id) AS dead_deliveries_count"
                       )
                       .order(Arel.sql("COUNT(webhook_deliveries.id) DESC"))
                       .limit(5)
  end
end
