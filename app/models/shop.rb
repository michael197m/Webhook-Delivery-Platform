class Shop < ApplicationRecord
  has_many :webhook_events, dependent: :destroy
  has_many :webhook_subscriptions, dependent: :destroy

  validates :name, presence: true
end
