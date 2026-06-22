require "securerandom"

class WebhookSubscriptionsController < ApplicationController
  before_action :set_webhook_subscription, only: %i[show edit update activate deactivate]
  before_action :load_shops, only: %i[new create]

  def index
    @webhook_subscriptions = WebhookSubscription.includes(:shop).order(created_at: :desc)
  end

  def show
    deliveries = @webhook_subscription.webhook_deliveries
    @recent_deliveries = deliveries.includes(:webhook_event).order(created_at: :desc).limit(10)
  end

  def new
    @webhook_subscription = WebhookSubscription.new(shop_id: params[:shop_id])
  end

  def edit; end

  def create
    attributes = create_params
    attributes[:secret] = SecureRandom.hex(32) if attributes[:secret].blank?
    @webhook_subscription = WebhookSubscription.new(attributes)

    if @webhook_subscription.save
      redirect_to @webhook_subscription
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    if @webhook_subscription.update(update_params)
      redirect_to @webhook_subscription
    else
      render :edit, status: :unprocessable_content
    end
  end

  def activate
    @webhook_subscription.update!(active: true)
    redirect_to @webhook_subscription
  end

  def deactivate
    @webhook_subscription.update!(active: false)
    redirect_to @webhook_subscription
  end

  private

  def set_webhook_subscription
    @webhook_subscription = WebhookSubscription.find(params.expect(:id))
  end

  def load_shops
    @shops = Shop.order(:name)
  end

  def create_params
    params.expect(
      webhook_subscription: %i[
        shop_id topic endpoint_url active secret max_deliveries_per_minute
      ]
    )
  end

  def update_params
    params.expect(
      webhook_subscription: %i[topic endpoint_url active max_deliveries_per_minute]
    )
  end
end
