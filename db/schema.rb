# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_06_22_025949) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "shops", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name"
    t.datetime "updated_at", null: false
  end

  create_table "webhook_audit_logs", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "event"
    t.string "message"
    t.jsonb "metadata", default: {}, null: false
    t.bigint "shop_id", null: false
    t.datetime "updated_at", null: false
    t.bigint "webhook_delivery_id"
    t.bigint "webhook_event_id"
    t.index ["event"], name: "index_webhook_audit_logs_on_event"
    t.index ["shop_id"], name: "index_webhook_audit_logs_on_shop_id"
    t.index ["webhook_delivery_id"], name: "index_webhook_audit_logs_on_webhook_delivery_id"
    t.index ["webhook_event_id"], name: "index_webhook_audit_logs_on_webhook_event_id"
  end

  create_table "webhook_deliveries", force: :cascade do |t|
    t.integer "attempt_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "last_attempted_at"
    t.string "last_error"
    t.datetime "next_attempt_at"
    t.bigint "shop_id", null: false
    t.string "status", null: false
    t.datetime "updated_at", null: false
    t.bigint "webhook_event_id", null: false
    t.bigint "webhook_subscription_id", null: false
    t.index ["next_attempt_at"], name: "index_webhook_deliveries_on_next_attempt_at"
    t.index ["shop_id"], name: "index_webhook_deliveries_on_shop_id"
    t.index ["status"], name: "index_webhook_deliveries_on_status"
    t.index ["webhook_event_id"], name: "index_webhook_deliveries_on_webhook_event_id"
    t.index ["webhook_subscription_id"], name: "index_webhook_deliveries_on_webhook_subscription_id"
  end

  create_table "webhook_delivery_attempts", force: :cascade do |t|
    t.datetime "attempted_at"
    t.datetime "created_at", null: false
    t.integer "duration_ms"
    t.string "error_message"
    t.text "response_body"
    t.integer "response_code"
    t.string "status"
    t.datetime "updated_at", null: false
    t.bigint "webhook_delivery_id", null: false
    t.index ["webhook_delivery_id"], name: "index_webhook_delivery_attempts_on_webhook_delivery_id"
  end

  create_table "webhook_events", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "idempotency_key"
    t.jsonb "payload", default: {}, null: false
    t.bigint "shop_id", null: false
    t.string "topic"
    t.datetime "updated_at", null: false
    t.index ["shop_id", "idempotency_key"], name: "index_webhook_events_on_shop_id_and_idempotency_key", unique: true
    t.index ["shop_id"], name: "index_webhook_events_on_shop_id"
  end

  create_table "webhook_subscriptions", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.string "endpoint_url"
    t.integer "max_deliveries_per_minute", default: 60, null: false
    t.string "secret"
    t.bigint "shop_id", null: false
    t.string "topic"
    t.datetime "updated_at", null: false
    t.index ["shop_id", "topic"], name: "index_webhook_subscriptions_on_shop_id_and_topic"
    t.index ["shop_id"], name: "index_webhook_subscriptions_on_shop_id"
  end

  add_foreign_key "webhook_audit_logs", "shops"
  add_foreign_key "webhook_audit_logs", "webhook_deliveries"
  add_foreign_key "webhook_audit_logs", "webhook_events"
  add_foreign_key "webhook_deliveries", "shops"
  add_foreign_key "webhook_deliveries", "webhook_events"
  add_foreign_key "webhook_deliveries", "webhook_subscriptions"
  add_foreign_key "webhook_delivery_attempts", "webhook_deliveries"
  add_foreign_key "webhook_events", "shops"
  add_foreign_key "webhook_subscriptions", "shops"
end
