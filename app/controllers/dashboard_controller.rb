class DashboardController < ApplicationController
  def index
    @shop_count = Shop.count
    @webhook_subscription_count = WebhookSubscription.count
    @webhook_event_count = WebhookEvent.count
    @pending_delivery_count = WebhookDelivery.where(status: "pending").count
    @delivered_delivery_count = WebhookDelivery.where(status: "delivered").count
    @retrying_delivery_count = WebhookDelivery.where(status: "retrying").count
    @dead_delivery_count = WebhookDelivery.where(status: "dead").count
  end
end
