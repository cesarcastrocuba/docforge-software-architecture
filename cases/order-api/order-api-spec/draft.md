---
title: "ORDER-API-v1: Order Service API for Storefronts and Partners"
subtitle: "Interface specification of the Order service's public API"
doc_type: "interface-spec"
interface_id: "ORDER-API-v1"
version: "1.2.0"
provider: "Order service (ordering team)"
consumers:
  - "Web storefront backend for frontend"
  - "Mobile backend for frontend"
  - "Three logistics partners"
style: "rest"
contract: "contracts/order-api.yaml"
sla:
  availability: "99.9% of valid requests over 28 days"
  latency_p95_ms: 1000
  throughput: "500 order placements per second at peak"
language: "en"
date: "2026-12-08"
document_control:
  version: "1.2.0"
  status: "Approved"
  owner: "Ordering team"
  reviewers:
    - "Storefront team"
    - "Mobile team"
    - "Partner integration lead"
    - "Security engineering"
  approvers:
    - "Ordering team's software architect"
  history:
    - version: "1.0.0"
      date: "2026-11-20"
      author: "Ordering team"
      changes: "First contract after the consumer-goal workshops; validated by prototypes against the mock server"
    - version: "1.1.0"
      date: "2026-12-02"
      author: "Ordering team"
      changes: "Optional payments array for gift cards, within version 1"
    - version: "1.2.0"
      date: "2026-12-08"
      author: "Ordering team"
      changes: "Default date range on the order list; service levels and rate limits per partner; conformance tests"
---

# Overview and Parties {#sec-overview}

ORDER-API-v1 is the public API of the Order service: the contract through which the web and mobile storefronts, by way of their backends for frontend, and three logistics partners place, read and cancel orders [@api-handbook-12-7]. It replaces an API that had grown endpoint by endpoint over eight years, in which some consumer goals needed up to six calls.

This document is for the teams that build the consumers and for the ordering team, which owns the provider side. Where this document and the OpenAPI contract differ, the contract decides and the difference is a defect in this document.

- **Provider:** the Order service; operational owner is the ordering team's on-call engineer.
- **Consumers:** the web and mobile backends for frontend (storefront and mobile teams) and three logistics partners (partner integration lead).
- **Contract:** the OpenAPI 3.1 specification at `contracts/order-api.yaml`, designed first, linted and diffed in every build.
- **Version:** 1.2.0, following Semantic Versioning 2.0.0; the major version is in the path.

The events the service publishes are a separate interface, ORDER-EVENTS-v1, with its own specification in this case.

<!-- standards -->

## Scope and purpose {#sec-scope}

Workshops with each consumer produced nine goals, among them "place an order and know its outcome", "show a customer's order history", "cancel before shipment" and "retrieve shipped orders since a time" [@api-handbook-12-7]. Each goal was mapped to operations and to the number of calls it needed; in this version every goal takes at most two calls.

The interface must make three behaviours safe at 500 placements per second: a retried request, an outcome that is not yet known when the request returns, and a partner that sends a large batch at once.

# Interaction Diagram {#sec-interaction}

@fig-place shows the main exchange as the specification's examples write it: the backend for frontend places an order, receives `202 Accepted` with the order in a pending state, and polls the order resource until the outcome is known [@api-handbook-12-7].

```diagram
type: sequence
id: fig-place
title: "Placing an order and learning its outcome"
alt: "The backend for frontend sends POST v1 orders with an idempotency key; the Order API answers 202 Accepted with a Location header, the order in PAYMENT_PENDING and a Retry-After of two seconds. A retry with the same key returns the same response. The backend for frontend then reads the order until it is CONFIRMED."
participants:
  - {id: bff, kind: system, external: true, label: "Backend for frontend"}
  - {id: api, kind: container, label: "Order API"}
  - {id: core, kind: container, label: "Ordering"}
messages:
  - {from: bff, to: api, label: "POST /v1/orders, Idempotency-Key"}
  - {from: api, to: core, label: "PlaceOrder, 3 s deadline"}
  - {from: api, to: bff, label: "202, Location, Retry-After: 2", kind: reply}
  - {from: bff, to: api, label: "Same key, same body (retry)"}
  - {from: api, to: bff, label: "Same 202, no new order", kind: reply}
  - {from: bff, to: api, label: "GET /v1/orders/{orderId}"}
  - {from: api, to: bff, label: "200 CONFIRMED", kind: reply}
```

The mobile app does not poll: it receives status pushes, and its account screens read through a query API that this specification does not cover [@api-handbook-12-7].

# Operations or Messages {#sec-operations}

The table is generated from the OpenAPI contract named in the front matter.

<!-- interface-operations -->

## Place an order {#sec-op-place}

`POST /v1/orders` turns a priced cart into an order. The backend for frontend sends the cart identifier, the delivery address and the payment-method token, with an `Idempotency-Key` and the customer's token, which it adds server-side [@api-handbook-12-7].

```json
{
  "cartId": "cart_01JH9A2B7Q",
  "deliveryAddress": {"line1": "12 Harbour Street", "city": "Bristol", "postalCode": "BS1 4QA", "country": "GB"},
  "paymentMethodToken": "tok_hf_9f2c41"
}
```

The API answers `202 Accepted` with a `Location` header pointing to `/v1/orders/{orderId}` and a body with the order identifier, the customer-facing order number and the status:

```json
{ "orderId": "ord_01JH9A3C2X", "orderNumber": "HL-2612-48213", "status": "PAYMENT_PENDING",
  "total": {"amount": 12950, "currency": "EUR"}, "placedAt": "2026-12-08T10:14:03Z" }
```

`Retry-After: 2` tells the client when to read the order first. When the stock for a line is no longer available, the API returns `409` with the problem type for out-of-stock items and the affected line identifiers, so the client can offer the customer a choice.

## Read and list orders {#sec-op-read}

`GET /v1/orders/{orderId}` returns one order; reads of a single order are answered within 300 milliseconds at p99 [@api-handbook-12-7]. `GET /v1/orders` lists the caller's orders newest first, with cursor pagination of at most 100 items. A list without `placedSince` covers the last 12 months [@api-assumptions]; the default was added in 1.2.0 after usage monitoring showed a few clients fetching several years of history with every line.

The order list is served from the order-history read model, which is consistent within one second and offers read-your-writes for thirty seconds after the customer's own change [@swa-handbook-a7].

## Cancel an order and retry a payment {#sec-op-actions}

Actions that are not simple updates are modelled as action resources [@api-handbook-12-7]. `POST /v1/orders/{orderId}/cancellation` asks to cancel an order before shipment; the time of the request is the business time the Order aggregate compares with the shipment time. `POST /v1/orders/{orderId}/payment-retries` pays a declined order again with another method and starts a new payment attempt. Both answer `202` with the order and `409` when the order's state does not allow the action.

## Partner operations {#sec-op-partners}

`GET /v1/partner/shipped-orders?shippedSince=` returns orders shipped since a time, with their tracking numbers. The tracking number was missing from the first draft of this representation; the partner team found the gap while prototyping against the mock server, and it was added before any code was written [@api-handbook-12-7].

`POST /v1/partner/tracking-updates` updates tracking for up to 500 shipments in one call and answers `207` with a result per item. The partner whose nightly loop had made 40,000 calls now makes about eighty [@api-handbook-12-7]. Larger uploads go to an asynchronous job outside this version.

# Data Model {#sec-data_model}

| Field | Type | Required | Rule |
| :--- | :--- | :--- | :--- |
| `cartId` | string | yes | A priced cart of the caller; the price is final at checkout |
| `deliveryAddress` | object | yes | `country` as ISO 3166-1 alpha-2 |
| `paymentMethodToken` | string | one of the two | Token from the provider's hosted fields; never card data |
| `payments` | array | one of the two | Since 1.1.0: one entry per method (`card`, `gift_card`) with its amount |

: Place-order request fields {#tbl-place-fields}

| Field | Type | Rule |
| :--- | :--- | :--- |
| `orderId` | string | Opaque and stable; safe to show in partner systems |
| `orderNumber` | string | Customer-facing number used in e-mails and the contact centre |
| `status` | string | `ACCEPTED`, `PAYMENT_PENDING`, `CONFIRMED`, `REJECTED` or `CANCELLED` [@swa-handbook-a7] |
| `statusReason` | string | Present for `REJECTED` and `CANCELLED`: `out_of_stock`, `payment_declined`, `customer_request` |
| `total` | object | Integer amount in minor units and an ISO 4217 currency |
| `trackingNumber` | string | Present once shipped |

: Order representation fields {#tbl-order-fields}

Consumers ignore fields they do not know, and treat an unknown `status` as "in progress", so that adding a field or a state is a compatible change.

# Idempotency {#sec-idempotency}

Every `POST` requires an `Idempotency-Key`, stored for 24 hours [@api-handbook-12-7].

- The same key with the same body returns the stored response, without creating a second order or a second cancellation.
- The same key with a different body returns `422` with the problem type for a key conflict.
- The key is stored in the same transaction as the order, so a crash after the commit and before the response is answered correctly when the client retries.
- A new attempt to buy, after a rejection, is a new order with a new key; a new attempt to pay is a payment retry on the same order.

`GET` operations are safe and can be repeated freely.

# Errors {#sec-errors}

Errors are RFC 9457 problem details (`application/problem+json`) with stable `type` URIs. No internal code, stack trace or provider decline code appears in a problem [@api-handbook-12-7].

| Status | Problem type | Meaning | Consumer action |
| :--- | :--- | :--- | :--- |
| 401 | `/problems/unauthenticated` | Missing or invalid token | Refresh the token; do not retry unchanged |
| 404 | `/problems/order-not-found` | No such order for this caller | Do not retry; the caller may not see other customers' orders |
| 409 | `/problems/out-of-stock` | Lines no longer available; `affectedLines` lists them | Offer the customer a choice |
| 409 | `/problems/invalid-state` | The order's state does not allow the action | Read the order; show its state |
| 413 | `/problems/batch-too-large` | More than 500 items in one tracking update | Split the batch |
| 422 | `/problems/idempotency-key-conflict` | Same key, different body | Fix the client; do not retry |
| 422 | `/problems/validation` | The request failed validation | Fix the request |
| 429 | `/problems/rate-limited` | Rate limit reached | Wait for `Retry-After` |
| 503 | `/problems/unavailable` | Overloaded or a dependency failed before commit | Retry with the same key after `Retry-After` |

: Problems and consumer actions {#tbl-errors}

A `404` is returned, not a `403`, when a caller asks for an order that exists but is not theirs, so that identifiers cannot be probed.

# Timeouts and Retries {#sec-timeouts}

| Operation | Server deadline | Client advice | Why |
| :--- | :--- | :--- | :--- |
| Place an order | 3 seconds, propagated to every call inside [@swa-handbook-a7] | Timeout at 4 seconds; retry with the same key, at most twice, with jittered backoff | The key makes a retry safe; the client's timeout must exceed the server's deadline |
| Read an order | 1 second | Retry freely with backoff | Safe operation |
| Cancel, retry payment | 3 seconds | Retry with the same key | Idempotent by key |
| Tracking update | 10 seconds for 500 items | Retry the whole batch with the same key | Per-item results are stored with the key |

A `503` before commit means no order was created; a timeout on the client side does not say whether one was. In both cases the client retries with the same key and receives either the stored response or a new acceptance, never two orders.

# Security {#sec-security}

- **Customers.** Tokens stay out of the browser: the backend for frontend holds the session and adds the customer's token server-side [@order-handbook-a2]. The HTTP adapter validates the token; every use case checks that the caller may act on this customer's order, deny by default.
- **Partners.** OAuth 2.0 client credentials with scopes per operation (`orders.place`, `orders.read`, `tracking.write`); a partner sees only orders it placed.
- **Data.** No card data crosses this interface; payment methods are tokens from the provider's hosted fields. Customer e-mail addresses are not part of the order representation.
- **Abuse.** Per-caller rate limits; request size and depth limits from the shared parsing configuration [@api-handbook-18-8].

The threat model of this case covers the saved-payment-method endpoints, which use the same backend for frontend and authorization model.

# Non-Functional Requirements and SLA {#sec-nfr_sla}

The objectives, limits and retirement notice are part of the specification, so that a consumer can read in one place what the API promises and what it expects in return [@api-handbook-12-7].

| Requirement | Target | Measured by |
| :--- | :--- | :--- |
| Placement latency | 99% within 2 seconds at 500 per second | Server-side histogram per operation |
| Read latency | 99% of single-order reads within 300 ms | Server-side histogram |
| Availability | 99.9% of valid requests over 28 days [@swa-handbook-a7] | Error budget per operation |
| Partner rate limit | 50 requests per second per partner; a bulk tracking call counts as one | `429` count per partner |
| Storefront rate limit | Set per backend for frontend from the capacity model | `429` count per client |
| Page size | At most 100 items | Contract |

: Service levels {#tbl-sla}

| Ownership | Provider | Consumers |
| :--- | :--- | :--- |
| Operational owner | Ordering on-call | Each consumer team's on-call |
| Support window | 24 hours, every day | As agreed per partner |
| Change notification | Changelog per release; six months before a version's retirement | Contract tests in every consumer build |

: Ownership and escalation {#tbl-ownership}

# Versioning and Deprecation {#sec-versioning}

The major version is in the path. Compatible changes, such as an optional field, a new problem type or a new state the consumer treats as "in progress", stay within a version; the build diffs the contract against the last release and fails on a breaking change [@api-handbook-12-7]. A breaking change needs a new major version, published alongside the old one, and the old version is retired with six months' notice. The decision and its alternatives are recorded in ADR-0003.

# Conformance {#sec-conformance}

| Test | Pass condition |
| :--- | :--- |
| Contract lint and diff in the provider build | No breaking change against the last release within v1 |
| Consumer-driven contract per consumer | Every consumer's recorded expectations pass against the provider |
| Repeat `POST /v1/orders` with the same key and body | One order; identical response |
| Same key, different body | `422` with the key-conflict problem type |
| Read another customer's order | `404` |
| 501 tracking items | `413` with the batch-too-large problem type |
| Exceed a partner's rate limit | `429` with `Retry-After` |
| Mock server from the contract | Each consumer's prototype runs against it before implementation |

# Change Log {#sec-change_log}

| Version | Date | Change |
| :--- | :--- | :--- |
| 1.0.0 | 2026-11-20 | Placement, reads, cancellation, payment retry, partner operations |
| 1.1.0 | 2026-12-02 | Optional `payments` array for gift cards; the single-method field is still accepted |
| 1.2.0 | 2026-12-08 | Default 12-month range on the order list; service levels and partner rate limits stated in the contract |
