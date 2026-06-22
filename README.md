# Webhook Delivery Platform

A Ruby on Rails and PostgreSQL application that simulates a multi-tenant
webhook delivery platform. Shops publish idempotent events, subscriptions select
which topics they receive, and deliveries move through asynchronous retry,
dead-letter, cancellation, signing, rate-limiting, and audit-log workflows.

This project is intentionally small enough to study, but it models the backend
concerns that appear in production webhook infrastructure.

## What This Project Teaches

- Rails MVC conventions and ERB server-rendered views
- Active Record models, associations, validations, scopes, and transactions
- PostgreSQL foreign keys, defaults, null constraints, JSONB, and unique indexes
- Idempotency keys and race-safe duplicate handling
- Active Job background processing
- HTTP webhook delivery with timeout and network-error handling
- Deterministic exponential backoff and maximum-attempt policies
- Dead-letter behavior and manual replay
- Per-subscription rate limiting
- HMAC-SHA256 webhook signing
- Lifecycle audit logs
- JSON APIs alongside an ERB frontend
- RSpec, FactoryBot, Shoulda Matchers, and WebMock testing

## Tech Stack

- Ruby 3.3
- Rails 8.1
- PostgreSQL 17
- Docker Compose
- Active Record
- Active Job
- Solid Queue support
- Net::HTTP
- RSpec
- FactoryBot
- Shoulda Matchers
- WebMock
- RuboCop Rails

## Setup

PostgreSQL runs in Docker and is exposed on local port `5433`.

```sh
docker compose up -d
bundle install
bin/rails db:create
bin/rails db:migrate
bin/rails db:seed
bin/rails server
```

Open [http://localhost:3000](http://localhost:3000).

The database connection can be overridden with:

- `POSTGRES_HOST`
- `POSTGRES_PORT`
- `POSTGRES_USER`
- `POSTGRES_PASSWORD`

The default local credentials are defined in `compose.yml` and
`config/database.yml`.

## Running Tests

```sh
bundle exec rspec
```

## Running Lint

```sh
bundle exec rubocop
```

## Main Workflows

1. Create a shop.
2. Create one or more webhook subscriptions for that shop and topic.
3. Publish a webhook event through the ERB form or JSON API.
4. Create one delivery per matching active subscription.
5. Enqueue `DeliverWebhookJob` for each new delivery.
6. POST the event payload to each subscription endpoint.
7. Mark successful deliveries as `delivered`.
8. Schedule failed deliveries using the retry policy.
9. Mark deliveries `dead` after attempts are exhausted.
10. Manually retry dead or retrying deliveries when needed.
11. Cancel pending, retrying, or dead deliveries.

The dashboard links to shops, subscriptions, events, deliveries, and a simple
metrics page.

## Manual Jobs and Tasks

Enqueue every retrying delivery whose `next_attempt_at` is due:

```sh
bin/rails webhooks:retry_due_deliveries
```

This runs `RetryDueWebhookDeliveriesJob` synchronously and prints the number of
delivery jobs enqueued.

## JSON API Examples

The API uses the same routes as the ERB frontend. Send
`Accept: application/json` to request JSON responses.

Set values used by the examples:

```sh
export BASE_URL=http://localhost:3000
export SHOP_ID=1
export EVENT_ID=1
export DELIVERY_ID=1
```

### Create a Webhook Event

The idempotency key can be supplied in the request body:

```sh
curl --request POST "$BASE_URL/webhook_events" \
  --header "Accept: application/json" \
  --header "Content-Type: application/json" \
  --data '{
    "webhook_event": {
      "shop_id": 1,
      "topic": "order.created",
      "payload": {
        "order_id": 123,
        "total": "99.99"
      },
      "idempotency_key": "event-abc-123"
    }
  }'
```

A newly created event returns HTTP `201`. An idempotent replay returns HTTP
`200` with the existing event.

### Create an Event with the Idempotency-Key Header

```sh
curl --request POST "$BASE_URL/webhook_events" \
  --header "Accept: application/json" \
  --header "Content-Type: application/json" \
  --header "Idempotency-Key: event-abc-123" \
  --data '{
    "webhook_event": {
      "shop_id": 1,
      "topic": "order.created",
      "payload": {
        "order_id": 123,
        "total": "99.99"
      }
    }
  }'
```

If the body and header both contain an idempotency key, the body value wins.

### List Events

```sh
curl --header "Accept: application/json" \
  "$BASE_URL/webhook_events"
```

### Show an Event

The response includes the event and its deliveries:

```sh
curl --header "Accept: application/json" \
  "$BASE_URL/webhook_events/$EVENT_ID"
```

### List Deliveries

```sh
curl --header "Accept: application/json" \
  "$BASE_URL/webhook_deliveries?status=retrying&limit=10&offset=0"
```

Supported filters:

- `status`
- `shop_id`
- `topic`
- `limit` — defaults to `25`, maximum `100`
- `offset` — defaults to `0`

### Show a Delivery

The response includes the delivery and its attempts:

```sh
curl --header "Accept: application/json" \
  "$BASE_URL/webhook_deliveries/$DELIVERY_ID"
```

### Retry a Delivery

Manual retry is allowed for `retrying` and `dead` deliveries:

```sh
curl --request POST \
  --header "Accept: application/json" \
  "$BASE_URL/webhook_deliveries/$DELIVERY_ID/retry_now"
```

### Cancel a Delivery

Delivered webhooks cannot be cancelled:

```sh
curl --request POST \
  --header "Accept: application/json" \
  "$BASE_URL/webhook_deliveries/$DELIVERY_ID/cancel"
```

## Local Test Receivers

Development and test environments expose local receiver endpoints:

- `POST /test_receiver/success` returns HTTP `200`
- `POST /test_receiver/failure` returns HTTP `500`
- `POST /test_receiver/timeout` sleeps longer than the default HTTP timeout

Seed data includes subscriptions for the success and failure endpoints. Publish
topics `test.success` or `test.failure` to exercise delivered and retry/dead
behavior without an external service.

## Data Model Overview

```text
Shop
├── WebhookSubscription
├── WebhookEvent
│   └── WebhookDelivery
│       └── WebhookDeliveryAttempt
└── WebhookAuditLog
```

Relationships:

- A shop owns subscriptions and published events.
- An event creates a delivery for each matching active subscription.
- A delivery represents the lifecycle of sending one event to one subscription.
- A delivery attempt records one HTTP request and response.
- Audit logs record event and delivery lifecycle changes.

## Delivery Lifecycle

```text
pending -> delivering -> delivered
pending -> delivering -> retrying -> delivering -> delivered
pending -> delivering -> retrying -> dead
pending/retrying -> cancelled
```

Rate-limited deliveries return to `retrying` without creating an HTTP attempt.
A manual retry makes a dead delivery pending and immediately enqueues it.

## Idempotency Strategy

`webhook_events` has a unique PostgreSQL index on:

```text
[:shop_id, :idempotency_key]
```

The publish service first checks for an existing event. It also rescues
`ActiveRecord::RecordNotUnique` to handle concurrent publishers racing on the
same key.

For duplicate publishes:

- The existing event is returned.
- No duplicate event is inserted.
- No duplicate deliveries are created.
- No duplicate delivery jobs are enqueued.
- No duplicate publish audit logs are created.

## Retry Strategy

`Webhooks::RetryPolicy` uses deterministic backoff:

| Completed attempts | Next retry |
| ---: | ---: |
| 1 | 30 seconds |
| 2 | 2 minutes |
| 3 | 10 minutes |
| 4 | 30 minutes |
| 5 or more | No retry |

The default maximum is five completed attempts. A failed attempt below the
maximum changes the delivery to `retrying` and sets `next_attempt_at`. The fifth
failure changes it to `dead`.

The schedule intentionally has no jitter so it is easy to understand and test.
Production retry systems usually add jitter to prevent synchronized retry
spikes.

## Rate Limiting

Each subscription has a `max_deliveries_per_minute` setting, defaulting to `60`.
Before an HTTP request, the application counts attempts for that subscription
within the last minute.

When the limit is reached:

- No HTTP request is sent.
- No delivery attempt is created.
- The delivery returns to `retrying`.
- `next_attempt_at` is set one minute ahead.
- `last_error` is set to `rate_limited`.

This database-backed implementation is simple and consistent, but it is not
ideal for high-scale distributed traffic.

## Webhook Signing

Every outgoing request includes:

- `Content-Type: application/json`
- `X-Webhook-Id`
- `X-Webhook-Topic`
- `X-Webhook-Timestamp`
- `X-Webhook-Signature`

The signature is an HMAC-SHA256 hex digest using the subscription secret:

```text
signed_payload = "#{timestamp}.#{raw_json_body}"
signature = HMAC_SHA256(subscription_secret, signed_payload)
```

The JSON body is serialized once. The exact same string is signed and sent over
HTTP.

Example Rails verification:

```ruby
timestamp = request.headers.fetch("X-Webhook-Timestamp")
received_signature = request.headers.fetch("X-Webhook-Signature")
signed_payload = "#{timestamp}.#{request.raw_post}"

expected_signature = OpenSSL::HMAC.hexdigest(
  "SHA256",
  subscription_secret,
  signed_payload
)

valid = ActiveSupport::SecurityUtils.secure_compare(
  expected_signature,
  received_signature
)
```

Receivers should also reject timestamps outside an acceptable time window to
reduce replay risk.

## Audit Logs

Lifecycle changes are recorded in `webhook_audit_logs`, including:

- Event published
- Delivery created
- Delivery succeeded or failed
- Retry scheduled
- Delivery marked dead
- Delivery rate limited
- Manual retry
- Cancellation

Event and delivery show pages display their audit history newest first.

## Production Improvements

This application is a learning platform, not a production webhook service. A
production design should consider:

- Sidekiq or a fully operated Solid Queue deployment
- Durable scheduled jobs instead of periodic polling alone
- Transactional outbox pattern for reliable event/job publication
- Structured, searchable logging
- Metrics, tracing, and per-tenant dashboards
- Dead-letter queue replay and bulk recovery tools
- Per-shop and global rate limits
- Authentication and authorization
- Pagination across every collection endpoint
- Distributed locking and stronger delivery leases
- Database sharding or partitioning by shop
- Circuit breakers and endpoint health tracking
- A more robust HTTP client with connection pooling
- Retry jitter and endpoint-aware backoff
- Secret rotation and signature-version support
- Alerting for dead deliveries, latency, and queue depth
