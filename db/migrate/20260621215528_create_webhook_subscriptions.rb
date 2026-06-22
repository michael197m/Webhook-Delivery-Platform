class CreateWebhookSubscriptions < ActiveRecord::Migration[8.1]
  def change
    create_table :webhook_subscriptions do |t|
      t.references :shop, null: false, foreign_key: true
      t.string :topic
      t.string :endpoint_url
      t.boolean :active, default: true, null: false
      t.string :secret

      t.timestamps
    end

    add_index :webhook_subscriptions, %i[shop_id topic]
  end
end
