class WebhookSubscription < ApplicationRecord
  belongs_to :shop
  has_many :webhook_deliveries, dependent: :destroy

  scope :active, -> { where(active: true) }

  validates :endpoint_url,
            presence: true,
            format: { with: URI::DEFAULT_PARSER.make_regexp(%w[http https]) }
  validates :max_deliveries_per_minute, numericality: { greater_than: 0 }
  validates :secret, presence: true
  validates :topic, presence: true
end
