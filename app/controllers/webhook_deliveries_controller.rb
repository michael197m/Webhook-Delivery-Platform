class WebhookDeliveriesController < ApplicationController
  DEFAULT_LIMIT = 25
  MAX_LIMIT = 100

  before_action :set_webhook_delivery, only: %i[show retry_now cancel]

  def index
    assign_filter_params
    @webhook_deliveries = filtered_delivery_scope.limit(@limit).offset(@offset)
    render_deliveries_json if request.format.json?
  end

  def show
    attempts = @webhook_delivery.webhook_delivery_attempts
    @webhook_delivery_attempts = attempts.order(attempted_at: :desc)
    @webhook_audit_logs = delivery_audit_logs

    render_delivery_json if request.format.json?
  end

  def retry_now
    retried = @webhook_delivery.with_lock do
      next false unless retryable_manually?

      @webhook_delivery.update!(
        status: @webhook_delivery.dead? ? "pending" : "retrying",
        next_attempt_at: Time.current
      )
      create_delivery_audit_log(
        event: "webhook_delivery_retried_manually",
        message: "Webhook delivery retried manually"
      )
      true
    end
    return retry_unavailable_response unless retried

    DeliverWebhookJob.perform_later(@webhook_delivery.id)

    respond_to do |format|
      format.html { redirect_to @webhook_delivery, notice: t(".queued") }
      format.json { render json: { webhook_delivery: serialize_delivery(@webhook_delivery) } }
    end
  end

  def cancel
    cancelled = @webhook_delivery.with_lock do
      next false if @webhook_delivery.delivered?

      unless @webhook_delivery.cancelled?
        @webhook_delivery.update!(status: "cancelled", next_attempt_at: nil)
        create_delivery_audit_log(
          event: "webhook_delivery_cancelled",
          message: "Webhook delivery cancelled"
        )
      end
      true
    end
    return cancel_unavailable_response unless cancelled

    respond_to do |format|
      format.html { redirect_to @webhook_delivery, notice: t(".cancelled") }
      format.json { render json: { webhook_delivery: serialize_delivery(@webhook_delivery) } }
    end
  end

  private

  def set_webhook_delivery
    @webhook_delivery = WebhookDelivery.includes(
      :shop,
      :webhook_event,
      :webhook_subscription
    ).find(params.expect(:id))
  end

  def delivery_scope
    WebhookDelivery.includes(:shop, :webhook_event, :webhook_subscription)
                   .order(created_at: :desc)
  end

  def delivery_audit_logs
    WebhookAuditLog.where(webhook_delivery: @webhook_delivery)
                   .order(created_at: :desc)
  end

  def create_delivery_audit_log(event:, message:)
    WebhookAuditLog.create!(
      shop: @webhook_delivery.shop,
      webhook_event: @webhook_delivery.webhook_event,
      webhook_delivery: @webhook_delivery,
      event: event,
      message: message
    )
  end

  def assign_filter_params
    @status = params[:status] if WebhookDelivery::STATUSES.include?(params[:status])
    @shop_id = params[:shop_id].presence
    @topic = params[:topic].presence
    @limit = sanitized_limit
    @offset = [params.fetch(:offset, 0).to_i, 0].max
  end

  def filtered_delivery_scope
    scope = delivery_scope
    scope = scope.where(status: @status) if @status
    scope = scope.where(shop_id: @shop_id) if @shop_id
    scope = scope.where(webhook_events: { topic: @topic }) if @topic
    scope
  end

  def sanitized_limit
    requested_limit = params.fetch(:limit, DEFAULT_LIMIT).to_i
    return DEFAULT_LIMIT unless requested_limit.positive?

    [requested_limit, MAX_LIMIT].min
  end

  def retryable_manually?
    @webhook_delivery.retrying? || @webhook_delivery.dead?
  end

  def render_deliveries_json
    render json: {
      webhook_deliveries: @webhook_deliveries.map { |delivery| serialize_delivery(delivery) },
      pagination: {
        limit: @limit,
        offset: @offset,
        count: @webhook_deliveries.size
      }
    }
  end

  def render_delivery_json
    render json: {
      webhook_delivery: serialize_delivery(@webhook_delivery),
      webhook_delivery_attempts: @webhook_delivery_attempts.map { |attempt| serialize_attempt(attempt) }
    }
  end

  def retry_unavailable_response
    respond_to do |format|
      format.html { redirect_to @webhook_delivery, alert: t(".unavailable") }
      format.json do
        render_json_error(Webhooks::Errors::DELIVERY_ALREADY_FINAL, status: :unprocessable_content)
      end
    end
  end

  def cancel_unavailable_response
    respond_to do |format|
      format.html { redirect_to @webhook_delivery, alert: t(".delivered") }
      format.json do
        render_json_error(Webhooks::Errors::DELIVERY_ALREADY_FINAL, status: :unprocessable_content)
      end
    end
  end

  def serialize_delivery(delivery)
    {
      id: delivery.id,
      shop_id: delivery.shop_id,
      webhook_event_id: delivery.webhook_event_id,
      webhook_subscription_id: delivery.webhook_subscription_id,
      topic: delivery.webhook_event.topic,
      endpoint_url: delivery.webhook_subscription.endpoint_url,
      status: delivery.status,
      attempt_count: delivery.attempt_count,
      next_attempt_at: delivery.next_attempt_at&.iso8601,
      last_attempted_at: delivery.last_attempted_at&.iso8601,
      last_error: delivery.last_error,
      created_at: delivery.created_at.iso8601
    }
  end

  def serialize_attempt(attempt)
    {
      id: attempt.id,
      status: attempt.status,
      response_code: attempt.response_code,
      response_body: attempt.response_body,
      error_message: attempt.error_message,
      duration_ms: attempt.duration_ms,
      attempted_at: attempt.attempted_at.iso8601
    }
  end
end
