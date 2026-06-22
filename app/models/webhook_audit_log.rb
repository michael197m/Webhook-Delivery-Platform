class WebhookAuditLog < ApplicationRecord
  belongs_to :shop
  belongs_to :webhook_event, optional: true
  belongs_to :webhook_delivery, optional: true

  validates :event, presence: true
end
