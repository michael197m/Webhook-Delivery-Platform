class RetryDueWebhookDeliveriesJob < ApplicationJob
  def perform
    enqueued_count = enqueue_due_deliveries
    Rails.logger.info("Enqueued #{enqueued_count} due webhook deliveries")
    enqueued_count
  end

  private

  def enqueue_due_deliveries
    due_deliveries.find_each.sum do |delivery|
      DeliverWebhookJob.perform_later(delivery.id)
      1
    end
  end

  def due_deliveries
    WebhookDelivery.where(status: "retrying")
                   .where(next_attempt_at: ..Time.current)
  end
end
