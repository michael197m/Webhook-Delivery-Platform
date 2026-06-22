class WebhookEvent < ApplicationRecord
  belongs_to :shop
  has_many :webhook_deliveries, dependent: :destroy

  validates :idempotency_key, presence: true, uniqueness: { scope: :shop_id }
  validates :payload, presence: true
  validates :topic, presence: true
end
