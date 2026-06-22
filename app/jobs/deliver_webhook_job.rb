class DeliverWebhookJob < ApplicationJob
  def perform(delivery_id)
    result = Webhooks::Deliver.call(delivery_id: delivery_id)

    if result.success?
      Rails.logger.info("Webhook delivery processed delivery_id=#{delivery_id}")
    else
      Rails.logger.error(
        "Webhook delivery failed delivery_id=#{delivery_id} error=#{result.error}"
      )
    end
  end
end
