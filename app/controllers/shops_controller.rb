class ShopsController < ApplicationController
  def index
    @shops = Shop.order(:name)
  end

  def show
    @shop = Shop.find(params.expect(:id))
    @webhook_subscriptions = @shop.webhook_subscriptions.order(:topic)
    @webhook_events = @shop.webhook_events.order(created_at: :desc).limit(10)
  end

  def new
    @shop = Shop.new
  end

  def create
    @shop = Shop.new(shop_params)

    if @shop.save
      redirect_to @shop
    else
      render :new, status: :unprocessable_content
    end
  end

  private

  def shop_params
    params.expect(shop: [:name])
  end
end
