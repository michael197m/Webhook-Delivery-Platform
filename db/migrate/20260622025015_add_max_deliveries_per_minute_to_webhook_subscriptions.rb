class AddMaxDeliveriesPerMinuteToWebhookSubscriptions < ActiveRecord::Migration[8.1]
  def change
    add_column :webhook_subscriptions,
               :max_deliveries_per_minute,
               :integer,
               default: 60,
               null: false
  end
end
