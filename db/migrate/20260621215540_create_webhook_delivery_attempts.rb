class CreateWebhookDeliveryAttempts < ActiveRecord::Migration[8.1]
  def change
    create_table :webhook_delivery_attempts do |t|
      t.references :webhook_delivery, null: false, foreign_key: true
      t.string :status
      t.integer :response_code
      t.text :response_body
      t.string :error_message
      t.integer :duration_ms
      t.datetime :attempted_at

      t.timestamps
    end
  end
end
