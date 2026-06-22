require "json"
require "securerandom"

class WebhookEventsController < ApplicationController
  before_action :load_shops, only: %i[new create]

  def index
    @webhook_events = WebhookEvent.includes(:shop).order(created_at: :desc)
    render_events_json if request.format.json?
  end

  def show
    @webhook_event = WebhookEvent.find(params.expect(:id))
    deliveries = @webhook_event.webhook_deliveries
    @webhook_deliveries = deliveries.includes(:webhook_subscription).order(created_at: :desc)
    @webhook_audit_logs = WebhookAuditLog.where(webhook_event: @webhook_event)
                                         .order(created_at: :desc)

    render_event_json if request.format.json?
  end

  def new
    @webhook_event = WebhookEvent.new(idempotency_key: SecureRandom.uuid)
    @payload_json = JSON.pretty_generate(order_id: 123, total: "49.99")
  end

  def create
    assign_form_values
    payload = normalized_payload
    return handle_invalid_payload unless payload.is_a?(Hash)

    event_existed = existing_event?
    handle_result(publish_event(payload), event_existed: event_existed)
  rescue JSON::ParserError
    if request.format.json?
      render_json_error(Webhooks::Errors::INVALID_PAYLOAD, status: :unprocessable_content)
    else
      render_error("Payload must be valid JSON.")
    end
  end

  private

  def load_shops
    @shops = Shop.order(:name)
  end

  def assign_form_values
    attributes = webhook_event_params
    @payload_json = attributes[:payload]
    @webhook_event = WebhookEvent.new(
      shop_id: attributes[:shop_id],
      topic: attributes[:topic],
      idempotency_key: attributes[:idempotency_key].presence || idempotency_key_header
    )
  end

  def idempotency_key_header
    request.headers["Idempotency-Key"].presence
  end

  def normalized_payload
    payload = @payload_json
    payload = JSON.parse(payload) if payload.is_a?(String)
    payload = payload.to_unsafe_h if payload.is_a?(ActionController::Parameters)
    payload
  end

  def handle_invalid_payload
    if request.format.json?
      render_json_error(Webhooks::Errors::INVALID_PAYLOAD, status: :unprocessable_content)
    else
      render_error(webhook_error_message(Webhooks::Errors::INVALID_PAYLOAD))
    end
  end

  def existing_event?
    WebhookEvent.exists?(
      shop_id: @webhook_event.shop_id,
      idempotency_key: @webhook_event.idempotency_key
    )
  end

  def publish_event(payload)
    Webhooks::PublishEvent.call(
      shop_id: @webhook_event.shop_id,
      topic: @webhook_event.topic,
      payload: payload,
      idempotency_key: @webhook_event.idempotency_key
    )
  end

  def handle_result(result, event_existed:)
    return render_json_result(result, event_existed: event_existed) if request.format.json?

    return redirect_to webhook_event_path(result.data) if result.success?

    render_error(webhook_error_message(result.error))
  end

  def render_json_result(result, event_existed:)
    return render_json_error(result.error, status: :unprocessable_content) unless result.success?

    render json: {
      webhook_event: serialize_event(result.data),
      metadata: result.metadata
    }, status: event_existed ? :ok : :created
  end

  def render_error(message)
    @error_message = message
    render :new, status: :unprocessable_content
  end

  def webhook_event_params
    if request.format.json?
      params.expect(
        webhook_event: [:shop_id, :topic, :idempotency_key, { payload: {} }]
      )
    else
      params.expect(webhook_event: %i[shop_id topic payload idempotency_key])
    end
  end

  def render_events_json
    render json: {
      webhook_events: @webhook_events.map { |event| serialize_event(event) }
    }
  end

  def render_event_json
    render json: {
      webhook_event: serialize_event(@webhook_event),
      webhook_deliveries: @webhook_deliveries.map { |delivery| serialize_delivery(delivery) }
    }
  end

  def serialize_event(event)
    {
      id: event.id,
      shop_id: event.shop_id,
      topic: event.topic,
      payload: event.payload,
      idempotency_key: event.idempotency_key,
      created_at: event.created_at.iso8601
    }
  end

  def serialize_delivery(delivery)
    {
      id: delivery.id,
      webhook_subscription_id: delivery.webhook_subscription_id,
      endpoint_url: delivery.webhook_subscription.endpoint_url,
      status: delivery.status,
      attempt_count: delivery.attempt_count,
      next_attempt_at: delivery.next_attempt_at&.iso8601
    }
  end
end
