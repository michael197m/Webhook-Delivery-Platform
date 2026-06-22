class CreateWebhookEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :webhook_events do |t|
      t.references :shop, null: false, foreign_key: true
      t.string :topic
      t.jsonb :payload, default: {}, null: false
      t.string :idempotency_key

      t.timestamps
    end

    add_index :webhook_events, %i[shop_id idempotency_key], unique: true
  end
end
