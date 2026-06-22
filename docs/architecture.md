# Webhook Delivery Platform Architecture

These notes frame the project as a backend platform engineering design
discussion. The focus is not only what the code does, but which invariants it
protects, where failure can occur, and how the design would evolve under
Shopify-scale traffic.

## 1. Problem Statement

Merchants and internal systems need to publish domain events such as
`order.created`. External subscribers register HTTP endpoints for selected
topics. The platform must fan each event out to the correct endpoints, track
every delivery attempt, retry transient failures, stop retrying permanent
failures, and expose enough state for operators to diagnose and recover
problems.

The core challenge is reliable delivery across an unreliable boundary:

- Publishers can retry requests.
- Workers can execute concurrently or crash.
- Receiver endpoints can be slow, unavailable, or return errors.
- Database writes and job enqueueing are separate side effects.
- A platform must preserve tenant isolation while processing high fan-out.

This implementation uses Rails and PostgreSQL as the primary application and
consistency boundary. It aims for understandable reliability semantics before
introducing distributed infrastructure.

## 2. Core Requirements

The platform must:

1. Accept and persist webhook events for a shop.
2. Match each event to active subscriptions for the same shop and topic.
3. Create one independently trackable delivery per matching subscription.
4. Deliver the event payload over HTTP.
5. Record every real HTTP attempt and its outcome.
6. Retry transient failures according to a bounded backoff policy.
7. Move exhausted deliveries into a dead-letter state.
8. Allow operators to inspect, retry, or cancel deliveries.
9. Prevent duplicate events and duplicate fan-out when clients retry a publish
   request.
10. Preserve an audit trail of important lifecycle transitions.

## 3. Data Model

```text
Shop
├── WebhookSubscription
├── WebhookEvent
│   └── WebhookDelivery
│       └── WebhookDeliveryAttempt
└── WebhookAuditLog
```

### Shop

The tenant boundary. Events, subscriptions, deliveries, and audit records are
associated with a shop.

At larger scale, `shop_id` would also be a natural partitioning, sharding,
authorization, and workload-isolation key.

### WebhookSubscription

Defines where a topic should be delivered.

Important fields include:

- `shop_id`
- `topic`
- `endpoint_url`
- `active`
- `secret`
- `max_deliveries_per_minute`

The secret signs outgoing requests. The per-minute limit protects one endpoint
from being overwhelmed by delivery attempts.

### WebhookEvent

Represents one event published by a shop.

Important fields include:

- `shop_id`
- `topic`
- `payload` as JSONB
- `idempotency_key`

PostgreSQL enforces uniqueness on `[:shop_id, :idempotency_key]`. This is the
authoritative idempotency guarantee.

### WebhookDelivery

Represents delivery of one event to one subscription. It is the durable state
machine for delivery processing.

Statuses:

- `pending`
- `delivering`
- `delivered`
- `retrying`
- `dead`
- `cancelled`

It also stores attempt count, scheduling timestamps, and the latest error.

### WebhookDeliveryAttempt

Represents one HTTP request made for a delivery.

It stores:

- Outcome: `success`, `failure`, or `timeout`
- HTTP response code and body
- Transport error
- Duration
- Attempt timestamp

An attempt is created only when an HTTP request occurs. A rate-limited delivery
is rescheduled without creating an attempt.

### WebhookAuditLog

Records business-relevant lifecycle transitions, including publication,
delivery creation, success, failure, retry scheduling, dead-letter transition,
rate limiting, manual retry, and cancellation.

Attempts answer, "What happened on the wire?" Audit logs answer, "How did the
platform lifecycle change?"

## 4. Event Publish Flow

The publish path is implemented by `Webhooks::PublishEvent`.

```text
Client request
    |
    v
Validate shop, topic, payload, idempotency key
    |
    v
Look up existing event by shop + idempotency key
    | existing
    +--------------------> Return existing event; create nothing
    |
    | new
    v
PostgreSQL transaction
    ├── Create WebhookEvent
    ├── Write event-published audit log
    ├── Find active subscriptions for shop + topic
    ├── Create one WebhookDelivery per subscription
    └── Write delivery-created audit logs
    |
    v
Commit
    |
    v
Enqueue DeliverWebhookJob for each new delivery
```

Input validation returns explicit service errors rather than raising expected
domain failures.

The event, deliveries, and audit records are created atomically. Jobs are
enqueued after the transaction returns, so workers do not observe uncommitted
delivery rows.

There is still a production-grade reliability gap: the database transaction
can commit and the process can crash before enqueueing all jobs. A
transactional outbox would close this gap.

## 5. Delivery Flow

The delivery path is implemented by `Webhooks::Deliver`.

The design deliberately does not hold a database transaction open during the
network request.

```text
Load delivery
    |
    +--> Missing: return delivery_not_found
    |
    +--> delivered/dead/cancelled: no-op success
    |
    v
Transaction + row lock
    ├── Re-check status
    └── pending/retrying -> delivering
    |
    v
Commit claim
    |
    v
Check per-subscription rate limit
    |
    +--> Limited: lock, set retrying, schedule +1 minute, audit, stop
    |
    v
Serialize payload once
Sign exact serialized body
HTTP POST outside transaction
    |
    v
Transaction + row lock
    ├── Create WebhookDeliveryAttempt
    ├── Update delivery state
    └── Create lifecycle audit logs
```

On HTTP success:

- Create a successful attempt.
- Increment `attempt_count`.
- Set status to `delivered`.
- Clear `last_error` and `next_attempt_at`.

On HTTP or transport failure:

- Create a failure or timeout attempt.
- Increment `attempt_count`.
- Set status to `retrying` with a future `next_attempt_at`, or `dead` when
  attempts are exhausted.

## 6. Retry Flow

Retry state is durable in PostgreSQL:

- `status = "retrying"`
- `next_attempt_at = <scheduled timestamp>`

The deterministic schedule is:

| Attempts completed | Delay |
| ---: | ---: |
| 1 | 30 seconds |
| 2 | 2 minutes |
| 3 | 10 minutes |
| 4 | 30 minutes |
| 5 | Exhausted |

`RetryDueWebhookDeliveriesJob` scans for:

```text
status = retrying
next_attempt_at <= current time
```

It enqueues `DeliverWebhookJob` for each due row. The same scan can be invoked
manually:

```sh
bin/rails webhooks:retry_due_deliveries
```

This design makes the database the source of truth for scheduling. If the queue
loses a retry job, the next scan can recover it.

The deterministic schedule is easy to reason about and test. Production
systems normally add jitter to prevent many failed deliveries from retrying at
the same instant.

## 7. Dead-Letter Behavior

`dead` means the platform exhausted its automatic delivery policy and will not
schedule another attempt without operator action.

Dead is a state, not deletion:

- The original event remains available.
- The delivery remains inspectable.
- Every HTTP attempt remains available.
- Audit history explains how the delivery reached the state.

An operator can manually retry a dead delivery. The controller moves it back to
`pending`, sets `next_attempt_at` to the current time, writes an audit record,
and enqueues a delivery job.

Dead-letter state matters because infinite retries are operationally dangerous:

- They consume worker capacity.
- They repeatedly hit unhealthy customer systems.
- They hide permanent configuration failures.
- They prevent clear alerting and ownership.

At production scale, dead deliveries would have bulk replay, filtering,
retention, escalation, and tenant-facing recovery tooling.

## 8. Idempotency

Clients retry publish requests because they cannot always determine whether a
timed-out request succeeded. Without idempotency, a retry could create:

- A duplicate event.
- Duplicate deliveries for every matching subscription.
- Duplicate HTTP notifications to customer systems.
- Duplicate jobs and audit records.

The platform accepts an idempotency key in the request body or
`Idempotency-Key` header.

Protection has two layers:

1. Application lookup by `shop_id` and `idempotency_key` provides the common
   fast path and returns the existing event.
2. A unique PostgreSQL index on `[:shop_id, :idempotency_key]` is the final
   concurrency-safe guarantee.

`ActiveRecord::RecordNotUnique` is handled by finding and returning the winning
event. Existing events do not trigger delivery creation, job enqueueing, or
publish audit logging.

The database constraint is essential. An application-only check has a race:
two publishers can both observe "not found" before either inserts.

## 9. Concurrency

Multiple workers may receive jobs for the same delivery. Delivery claiming uses
a PostgreSQL row lock:

1. Lock the delivery row.
2. Re-read and re-check its status.
3. Only `pending` or `retrying` may move to `delivering`.
4. Commit the claim before performing HTTP.

A second worker that acquires the lock later sees `delivering` or a final state
and does not send another request.

The final-state re-check after acquiring the lock is important. Checking only
before the lock leaves a race between concurrent workers.

The implementation has an intentional limitation: if a worker crashes after
committing `delivering` but before finalization, the row can remain stuck.
Production systems need a delivery lease, claim timestamp, worker token, and a
reaper that safely recovers expired claims.

Exactly-once HTTP delivery is not achievable across a database and arbitrary
remote endpoint. The practical target is at-least-once processing with:

- Idempotent publication.
- Strong internal state transitions.
- Signed requests.
- Receiver-side deduplication using `X-Webhook-Id`.

## 10. Webhook Signing

Every delivery includes:

- `X-Webhook-Id`
- `X-Webhook-Topic`
- `X-Webhook-Timestamp`
- `X-Webhook-Signature`

The payload is serialized once. The exact serialized string is signed and sent.

```text
signed_payload = "#{unix_timestamp}.#{raw_json_body}"
signature = HMAC_SHA256(subscription_secret, signed_payload)
```

Receiver verification:

1. Read the raw request body without parsing and re-serializing it.
2. Read `X-Webhook-Timestamp`.
3. Compute HMAC-SHA256 with the shared subscription secret.
4. Compare signatures using a constant-time comparison.
5. Reject timestamps outside an acceptable replay window.

Signing proves possession of the shared secret and detects body modification.
It does not encrypt the payload, so HTTPS remains required in production.

Production signing should also support secret rotation, signature versions,
multiple active secrets during rotation, and strict replay protection.

## 11. Rate Limiting

Each subscription has a `max_deliveries_per_minute` value.

The current limiter counts attempts joined through deliveries for that
subscription where:

```text
attempted_at >= now - 1 minute
```

The request is allowed while the count is below the configured limit.

This database implementation is useful because it is:

- Simple.
- Transactionally visible.
- Easy to inspect.
- Sufficient for low-volume learning and local testing.

Its limitations are important:

- Each decision performs a count query.
- Concurrent workers can make decisions from the same pre-increment count.
- A sliding-window count can become expensive.
- The database becomes the rate-limiting coordination bottleneck.

At higher scale, use Redis or another low-latency distributed store with a
token-bucket or leaky-bucket algorithm. Atomic scripts can enforce the limit
across workers, while PostgreSQL remains the source of delivery history.

## 12. Failure Cases

### Timeout

`Net::OpenTimeout` and `Net::ReadTimeout` map to `http_timeout`. A timeout
attempt is recorded and the delivery is retried or marked dead.

Timeouts are ambiguous: the receiver may have processed the request before the
client timed out. Receiver-side idempotency is therefore still necessary.

### HTTP 500

Non-2xx responses are transport successes but delivery failures. The response
code and body are recorded. The delivery follows the retry policy.

In production, retryability should depend on status:

- Most 5xx responses are retryable.
- `429` should respect `Retry-After`.
- Many 4xx responses are permanent and should fail faster.

### Network Error

DNS, connection, and socket failures map to `network_error`. They are recorded
as failed attempts and retried.

### Invalid URL

Subscription validation accepts only HTTP and HTTPS URLs. Production validation
must also address SSRF:

- Block private and link-local networks where appropriate.
- Re-resolve DNS safely.
- Validate redirects.
- Restrict ports and schemes.

### Duplicate Publish

The application lookup returns the existing event. The database unique index
handles concurrent races. No duplicate fan-out occurs.

### Rate Limit

No HTTP request or attempt record is created. The delivery moves to `retrying`
with a one-minute delay and a rate-limit audit entry.

### Exhausted Retries

The fifth failed attempt moves the delivery to `dead`, clears
`next_attempt_at`, and records dead-letter audit history.

## 13. Tradeoffs

### Single Rails Application

Benefits:

- Fast iteration.
- Shared domain model and transaction boundary.
- Simple local development.
- One place to inspect state.

Costs:

- Web, scheduling, and worker concerns share deployment and scaling boundaries.
- A busy delivery workload can contend with operator UI and API traffic.

### Active Job First

Active Job keeps domain code independent of a specific queue backend and makes
tests straightforward. It does not by itself define queue durability,
throughput, scheduling precision, or isolation.

### Database as Source of Truth

Delivery status, attempts, scheduling, idempotency, and audit history live in
PostgreSQL. This improves recoverability and observability.

The tradeoff is database load from polling, rate-limit counts, audit writes, and
high-cardinality delivery history.

### Simple Deterministic Retry

The retry policy is explicit and predictable. It lacks jitter, receiver-aware
classification, adaptive backoff, and `Retry-After` support.

### ERB Frontend

Server-rendered pages make operational state visible without introducing a
separate frontend stack. This is appropriate for an internal operations tool.

### No Authentication Initially

This keeps the learning project focused on delivery mechanics. It is not
acceptable for production: every tenant-scoped query and mutation needs
authentication, authorization, and audit attribution.

## 14. What Would Change at Shopify Scale

### Queue and Scheduling

- Operate Solid Queue with dedicated capacity or use a backend such as Sidekiq.
- Separate queues by priority and workload class.
- Apply per-shop concurrency limits and fairness.
- Use durable scheduled jobs rather than relying only on periodic table scans.
- Track queue latency, execution latency, and retry lag.

### Transactional Outbox

Write an outbox row in the same transaction as event and delivery creation.
Outbox consumers publish jobs and mark rows dispatched. This removes the
commit-before-enqueue crash window.

Inbox/deduplication tables may also be used when consuming events from upstream
systems.

### Partitioning and Sharding

- Shard by `shop_id` to preserve tenant locality.
- Partition deliveries and attempts by time, shop, or hash.
- Separate hot operational data from long-term history.
- Design globally unique identifiers that do not require a single sequence.

### Per-Shop Isolation

- Enforce shop-level queue quotas.
- Prevent a large merchant or failing endpoint from starving others.
- Add bulkheads for workers, database pools, and downstream connections.
- Expose tenant-specific SLOs and throttling.

### Circuit Breakers

Track endpoint health and stop sending when failure thresholds are exceeded.
Probe periodically and transition through closed, open, and half-open states.
This avoids spending capacity on endpoints known to be unhealthy.

### Adaptive Backoff and Jitter

- Add randomized jitter.
- Honor `Retry-After`.
- Classify permanent versus transient HTTP responses.
- Adapt delay based on endpoint history and fleet pressure.

### Redis Rate Limiting

Use atomic token-bucket operations in Redis for low-latency distributed
coordination. Support subscription, shop, endpoint-host, and global limits.

### Observability

- Structured logs with shop, event, delivery, attempt, endpoint, and worker IDs.
- Distributed traces from publish request through job execution and HTTP call.
- Metrics for publish rate, fan-out, success rate, latency, retry depth, dead
  deliveries, rate limiting, and queue delay.
- Alerts tied to SLOs rather than raw error counts.

### Replay Tooling

- Search and bulk-select dead deliveries.
- Preview impact before replay.
- Apply per-shop throttles.
- Preserve operator identity and reason in audit logs.
- Support replay from the original payload and subscription snapshot.

### Multi-Region Delivery

Multi-region operation introduces harder questions:

- Which region owns a shop or delivery?
- How are jobs routed to the owning region?
- How is failover handled without duplicate delivery?
- Is the event payload replicated synchronously or asynchronously?
- How are idempotency and unique constraints enforced globally?
- How are clocks and retry schedules interpreted across regions?

A practical design might assign each shop a home region, route writes and
delivery work there, asynchronously replicate history, and fail over using an
explicit ownership epoch or fencing token. Active-active delivery without
fencing would increase duplicate-send risk.

## Interview Summary

The strongest way to describe this design is:

> PostgreSQL is the durable source of truth for tenant-scoped events, delivery
> state, attempts, scheduling, idempotency, and audit history. Workers claim
> deliveries under row locks, perform HTTP outside transactions, and finalize
> outcomes atomically. The design provides understandable at-least-once
> semantics, while an outbox, delivery leases, distributed rate limiting,
> workload isolation, and stronger observability are the next steps for
> production scale.

That answer makes the guarantees and limitations explicit, which is more useful
in a platform engineering interview than claiming exactly-once delivery.
