class WebhookDeliveryAttempt < ApplicationRecord
  STATUSES = %w[success failure timeout].freeze

  belongs_to :webhook_delivery

  validates :attempted_at, presence: true
  validates :status, inclusion: { in: STATUSES }
end
