module Webhooks
  class PublishEvent
    def self.call(shop_id:, topic:, payload:, idempotency_key:)
      new(
        shop_id: shop_id,
        topic: topic,
        payload: payload,
        idempotency_key: idempotency_key
      ).call
    end

    def initialize(shop_id:, topic:, payload:, idempotency_key:)
      @shop_id = shop_id
      @topic = topic
      @payload = payload
      @idempotency_key = idempotency_key
    end

    def call
      validation_failure = validate_inputs
      return validation_failure if validation_failure

      existing_event = find_existing_event
      return success(existing_event, deliveries_created: 0) if existing_event

      event, deliveries = publish_event
      enqueue_deliveries(deliveries)
      success(event, deliveries_created: deliveries.size)
    rescue ActiveRecord::RecordNotUnique
      success(find_existing_event!, deliveries_created: 0)
    end

    private

    attr_reader :shop_id, :topic, :payload, :idempotency_key, :shop

    def validate_inputs
      @shop = Shop.find_by(id: shop_id)

      return failure(Errors::SHOP_NOT_FOUND) unless shop
      return failure(Errors::INVALID_TOPIC) if topic.blank?
      return failure(Errors::INVALID_PAYLOAD) unless payload.is_a?(Hash)

      failure(Errors::IDEMPOTENCY_KEY_REQUIRED) if idempotency_key.blank?
    end

    def publish_event
      WebhookEvent.transaction do
        event = create_event
        log_event_published(event)
        [event, create_deliveries(event)]
      end
    end

    def create_event
      shop.webhook_events.create!(
        topic: topic,
        payload: payload,
        idempotency_key: idempotency_key
      )
    end

    def create_deliveries(event)
      subscriptions = shop.webhook_subscriptions.active.where(topic: topic)
      next_attempt_at = Time.current

      subscriptions.find_each.map do |subscription|
        create_delivery(event, subscription, next_attempt_at)
      end
    end

    def create_delivery(event, subscription, next_attempt_at)
      delivery = event.webhook_deliveries.create!(
        shop: shop,
        webhook_subscription: subscription,
        status: "pending",
        attempt_count: 0,
        next_attempt_at: next_attempt_at
      )
      log_delivery_created(delivery)
      delivery
    end

    def find_existing_event
      WebhookEvent.find_by(shop_id: shop_id, idempotency_key: idempotency_key)
    end

    def find_existing_event!
      WebhookEvent.find_by!(shop_id: shop_id, idempotency_key: idempotency_key)
    end

    def enqueue_deliveries(deliveries)
      deliveries.each do |delivery|
        DeliverWebhookJob.perform_later(delivery.id)
      end
    end

    def log_event_published(event)
      WebhookAuditLog.create!(
        shop: shop,
        webhook_event: event,
        event: "webhook_event_published",
        message: "Webhook event published",
        metadata: { topic: event.topic, idempotency_key: event.idempotency_key }
      )
    end

    def log_delivery_created(delivery)
      WebhookAuditLog.create!(
        shop: shop,
        webhook_event: delivery.webhook_event,
        webhook_delivery: delivery,
        event: "webhook_delivery_created",
        message: "Webhook delivery created",
        metadata: { webhook_subscription_id: delivery.webhook_subscription_id }
      )
    end

    def success(event, deliveries_created:)
      ApplicationServiceResult.success(
        data: event,
        metadata: { deliveries_created: deliveries_created }
      )
    end

    def failure(error)
      ApplicationServiceResult.failure(error: error)
    end
  end
end
