class WebhookDelivery < ApplicationRecord
  STATUSES = %w[pending delivering delivered retrying dead cancelled].freeze

  belongs_to :shop
  belongs_to :webhook_event
  belongs_to :webhook_subscription
  has_many :webhook_delivery_attempts, dependent: :destroy

  validates :attempt_count, numericality: { greater_than_or_equal_to: 0 }
  validates :status, inclusion: { in: STATUSES }

  STATUSES.each do |delivery_status|
    define_method(:"#{delivery_status}?") do
      status == delivery_status
    end
  end
end
