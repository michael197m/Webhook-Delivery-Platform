class CreateWebhookAuditLogs < ActiveRecord::Migration[8.1]
  def change
    create_table :webhook_audit_logs do |t|
      t.references :shop, null: false, foreign_key: true
      t.references :webhook_event, null: true, foreign_key: true
      t.references :webhook_delivery, null: true, foreign_key: true
      t.string :event
      t.string :message
      t.jsonb :metadata, default: {}, null: false

      t.timestamps
    end

    add_index :webhook_audit_logs, :event
  end
end
