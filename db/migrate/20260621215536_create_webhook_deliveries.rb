class CreateWebhookDeliveries < ActiveRecord::Migration[8.1]
  def change
    create_table :webhook_deliveries do |t|
      t.references :shop, null: false, foreign_key: true
      t.references :webhook_event, null: false, foreign_key: true
      t.references :webhook_subscription, null: false, foreign_key: true
      t.string :status, null: false
      t.integer :attempt_count, default: 0, null: false
      t.datetime :next_attempt_at
      t.datetime :last_attempted_at
      t.string :last_error

      t.timestamps
    end

    add_index :webhook_deliveries, :next_attempt_at
    add_index :webhook_deliveries, :status
  end
end
