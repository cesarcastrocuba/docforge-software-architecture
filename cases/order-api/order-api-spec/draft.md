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
date: "2025-06-16"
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
    - "Head of engineering"
  history:
    - version: "1.0.0"
      date: "2024-07-05"
      author: "Ordering team"
      changes: "First contract after the consumer-goal workshops; validated by prototypes against the mock server"
    - version: "1.1.0"
      date: "2025-03-17"
      author: "Ordering team"
      changes: "Optional payments array for gift cards and four other optional fields, within version 1"
    - version: "1.2.0"
      date: "2025-06-16"
      author: "Ordering team"
      changes: "Default date range on the order list and five other compatible changes, drawn from almost a year of usage data"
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

@fig-place shows the main exchange as the specification's examples write it: the backend for frontend places an order, receives `202 Accepted` with the order in `ACCEPTED`, and polls the order resource until the outcome is known [@api-handbook-12-7].

```diagram
type: sequence
id: fig-place
title: "Placing an order and learning its outcome"
alt: "The backend for frontend sends POST v1 orders with an idempotency key; the Order API answers 202 Accepted with a Location header, the order in ACCEPTED and a Retry-After of two seconds. A retry with the same key returns the same response. The backend for frontend then reads the order until it is CONFIRMED."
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

`POST /v1/orders` turns a priced cart into an order. The backend for frontend sends the cart identifier, the delivery address and the payment method, with an `Idempotency-Key` and the customer's token, which it adds server-side [@api-handbook-12-7].

```json
{
  "cartId": "cart_01JP4XF3E0",
  "deliveryAddress": {"line1": "12 rue de la République", "city": "Lyon",
                      "postalCode": "69002", "country": "FR"},
  "paymentMethodToken": "tok_hf_9f2c41"
}
```

A customer who chose a saved card sends its identifier instead of a token: `"savedPaymentMethodId": "pm_4T8K"`. The storefront gets the identifiers from Payment's saved-method endpoints (@sec-security). A customer who pays with a gift card, alone or together with a card, sends `payments` instead, with one entry per method:

```json
"payments": [
  {"method": "gift_card", "token": "GC-EXAMPLE-0001",
   "amount": {"amount": 5000, "currency": "EUR"}},
  {"method": "card", "savedPaymentMethodId": "pm_4T8K",
   "amount": {"amount": 7950, "currency": "EUR"}}
]
```

The gift card is debited first and the card is authorized after it, each as a payment attempt of its own; ORDER-EVENTS-v1 gives the commands.

The API answers `202 Accepted` with a `Location` header pointing to `/v1/orders/{orderId}` and a body with the order identifier, the customer-facing order number and the status:

```json
{ "orderId": "ord_01JP4XHMFR", "orderNumber": "HL-2503-0941207", "status": "ACCEPTED",
  "total": {"amount": 12950, "currency": "EUR"}, "placedAt": "2025-03-19T10:14:03Z" }
```

`Retry-After: 2` tells the client when to read the order first. By then the order is usually `PAYMENT_PENDING` or already `CONFIRMED`.

The API answers `409` with the affected line identifiers when a line is known to be sold out, so the client can offer the customer a choice [@api-handbook-12-7]. The check uses the Order service's own count of sellable units; the reservation in Inventory follows after the `202`. In the rare case that the reservation fails, the order becomes `REJECTED` with the reason `out_of_stock` and nothing is charged. A client must therefore handle both: the refusal at once and the rejection later.

The same holds for a saved card. The API checks only the form of the identifier. Ownership is checked by Payment, which holds the saved methods, when the order saga asks it to authorize. An identifier that belongs to another customer, was removed or never existed ends the order as `REJECTED` with the reason `payment_declined`, and nothing is charged. The three cases look the same to the caller, so identifiers cannot be probed. Checking before the `202` would make every such placement wait for Payment, and the storefront offers only methods it has just listed for this customer. A gift card is checked by Payment too: one that is unknown, expired or holds too little ends the order in the same way. If one of two methods is declined, what the other has already paid is given back.

## Read and list orders {#sec-op-read}

`GET /v1/orders/{orderId}` returns one order; reads of a single order are answered within 300 milliseconds at p99 [@api-handbook-12-7]. `GET /v1/orders` lists the caller's orders newest first, with cursor pagination of at most 100 items. A list without `placedSince` covers the last 12 months [@api-assumptions]; the default was added in 1.2.0. Usage monitoring had shown a few queries of the mobile app fetching two years of history with every line; a default range and a cost limit there cut the load on the database by an order of magnitude [@api-handbook-12-7], and the list received the same default. No contract diff reports such a change, so it was announced to every consumer before the release.

The order list is served from the order-history read model, which is consistent within one second and offers read-your-writes for thirty seconds after the customer's own change [@swa-handbook-a7].

## Cancel an order and retry a payment {#sec-op-actions}

Actions that are not simple updates are modelled as action resources [@api-handbook-12-7]. Both answer `202` with the order, and `409` when the order's state does not allow the action.

`POST /v1/orders/{orderId}/cancellation` asks to cancel an order before shipment. The time at which the request arrives is the business time the service compares with the shipment time.

`POST /v1/orders/{orderId}/payment-retries` starts a new payment attempt with the same or another card. It exists for technical failures, when the provider could not be reached or never received the attempt; the service has then already tried once more on its own. The order shows `paymentRetryUntil`, ten minutes later, and is rejected if nobody retries by then [@api-assumptions]. A payment that the bank declined makes the order `REJECTED`, which is final: the customer places a new order with another method.

In an order with several `payments`, the retry replaces the card payment that failed, for the same amount. What a gift card has already paid stays debited and is given back if the order is rejected or cancelled. A gift card cannot be sent in a retry: Payment debits it without the provider, so it is accepted or declined, but never fails for a technical reason.

| Status of the order | Cancellation | Payment retry |
| :--- | :--- | :--- |
| `ACCEPTED` | Accepted; becomes `CANCELLED` | `409` |
| `PAYMENT_PENDING`, attempt in progress | Accepted; stays pending with `cancellationRequestedAt` and becomes `CANCELLED` when the outcome is known, or `REJECTED` if the payment is declined | `409` |
| `PAYMENT_PENDING` with `paymentRetryUntil` | Accepted; becomes `CANCELLED` | Accepted |
| `CONFIRMED`, not shipped | Accepted; becomes `CANCELLED`; each payment is voided or refunded to the method that made it | `409` |
| `CONFIRMED`, shipped | `409`; the customer uses the returns process | `409` |
| `REJECTED`, `CANCELLED` | `409` | `409` |

: Actions allowed per state {#tbl-actions}

## Partner operations {#sec-op-partners}

`GET /v1/partner/shipped-orders?shippedSince=` returns orders shipped since a time, with their tracking numbers. The tracking number was missing from the first draft of this representation; the partner team found the gap while prototyping against the mock server, and it was added before any code was written [@api-handbook-12-7].

`POST /v1/partner/tracking-updates` updates tracking for up to 500 shipments in one call and answers `207` with a result per item. The partner whose nightly loop had made 40,000 calls now makes about eighty [@api-handbook-12-7]. Larger uploads go to an asynchronous job, which has a contract of its own.

# Data Model {#sec-data_model}

| Field | Type | Required | Rule |
| :--- | :--- | :--- | :--- |
| `cartId` | string | yes | A priced cart of the caller; the price is final at checkout |
| `deliveryAddress` | object | yes | `country` as ISO 3166-1 alpha-2 |
| `paymentMethodToken` | string | one of the three | Token from the provider's hosted fields; never card data |
| `savedPaymentMethodId` | string | one of the three | A method the customer saved; customers only, in use since saved cards launched in October 2024 |
| `payments` | array | one of the three | Since 1.1.0: one entry per method (`card`, `gift_card`) with its amount; a `card` entry takes a `token` or a `savedPaymentMethodId`, a `gift_card` entry the gift card's code as `token`. The amounts add up to the order total, in its currency |

: Place-order request fields {#tbl-place-fields}

A request carries exactly one of the three payment fields. With none or more than one, or with `payments` that do not add up to the total, the answer is `422` with the validation problem type. A partner that sends `savedPaymentMethodId` gets the same answer, because its credentials name no customer. A payment retry takes either `paymentMethodToken` or `savedPaymentMethodId`, under the same rules.

| Field | Type | Rule |
| :--- | :--- | :--- |
| `orderId` | string | Opaque and stable; the key in links, calls and events |
| `orderNumber` | string | Customer-facing number used in e-mails and the contact centre |
| `status` | string | `ACCEPTED`, `PAYMENT_PENDING`, `CONFIRMED`, `REJECTED` or `CANCELLED` [@swa-handbook-a7] |
| `statusReason` | string | Present for `REJECTED` and `CANCELLED`: `out_of_stock`, `payment_declined`, `payment_not_completed`, `customer_request` |
| `cancellationRequestedAt` | date-time | Present while a cancellation waits for a payment outcome |
| `paymentRetryUntil` | date-time | Present after a technical payment failure; a retry is accepted until then |
| `total` | object | Integer amount in minor units and an ISO 4217 currency |
| `trackingNumber` | string | Present once shipped |
| `shippedAt` | date-time | Since 1.2.0: present once shipped; a partner continues its poll of shipped orders from the latest value it received |

: Order representation fields {#tbl-order-fields}

Consumers ignore fields they do not know, and treat an unknown `status` as "in progress", so that adding a field or a state is a compatible change.

# Idempotency {#sec-idempotency}

Every `POST` requires an `Idempotency-Key`, stored for 24 hours [@api-handbook-12-7].

- A key belongs to one caller and one operation. The same value from another caller, or on another operation, is a different key, so no caller can receive an answer stored for someone else.
- The same key with the same body returns the stored response, without creating a second order or a second cancellation.
- The same key with a different body returns `422` with the problem type for a key conflict.
- The same key while the first request is still running returns `409` with the problem type for a request in progress; the client waits and repeats.
- The transaction that creates the order first tries to lock the key, without waiting. A second request that finds the lock taken answers the `409` above; it does not need to see the uncommitted order.
- The key and the response are stored in that same transaction, so a crash after the commit and before the response is answered correctly when the client retries. A crash before the commit releases the lock and leaves nothing behind.
- Only final answers are stored. A `429` or `503` is not, so the same key can succeed later.
- A new attempt to buy, after a rejection, is a new order with a new key. A payment retry has its own key too, on the same order.

`GET` operations are safe and can be repeated freely.

# Errors {#sec-errors}

Errors are RFC 9457 problem details (`application/problem+json`) with stable `type` URIs under `https://api.harbourline.example`. The table is the registry of version 1; the API design guidelines reproduce it, and the build fails when a type is missing there. No internal code, stack trace or provider decline code appears in a problem [@api-handbook-12-7].

| Status | Problem type | Meaning | Consumer action |
| :--- | :--- | :--- | :--- |
| 401 | `/problems/unauthenticated` | Missing or invalid token | Refresh the token; do not retry unchanged |
| 403 | `/problems/insufficient-scope` | The partner's credentials lack the operation's scope | Ask the partner integration lead for the scope |
| 404 | `/problems/order-not-found` | No such order for this caller | Do not retry; the caller may not see other customers' orders |
| 409 | `/problems/out-of-stock` | Lines no longer available; `affectedLines` lists them | Offer the customer a choice |
| 409 | `/problems/invalid-state` | The order's state does not allow the action | Read the order; show its state |
| 409 | `/problems/request-in-progress` | The first request with this key has not finished | Wait for `Retry-After`; repeat with the same key |
| 413 | `/problems/batch-too-large` | More than 500 items in one tracking update | Split the batch |
| 422 | `/problems/idempotency-key-conflict` | Same key, different body | Fix the client; do not retry |
| 422 | `/problems/validation` | The body cannot be read or a field is wrong; `errors` lists the fields | Fix the request |
| 429 | `/problems/rate-limited` | Rate limit reached | Wait for `Retry-After` |
| 503 | `/problems/unavailable` | Overloaded or a dependency failed before commit | Retry with the same key after `Retry-After` |

: Problems and consumer actions {#tbl-errors}

A `404` is returned, not a `403`, when a caller asks for an order that exists but is not theirs, so that identifiers cannot be probed.

# Timeouts and Retries {#sec-timeouts}

| Operation | Server deadline | Client advice | Why |
| :--- | :--- | :--- | :--- |
| Place an order | 3 seconds, propagated to every call inside [@swa-handbook-a7] | Timeout at 4 seconds; retry with the same key, at most twice, with jittered backoff | The key makes a retry safe; the client's timeout must exceed the server's deadline |
| Read an order | 1 second [@api-assumptions] | Retry freely with backoff | Safe operation |
| Cancel, retry payment | 3 seconds | Retry with the same key | Idempotent by key |
| Tracking update | 10 seconds for 500 items | Retry the whole batch with the same key | Per-item results are stored with the key |

A `503` before commit means no order was created; a timeout on the client side does not say whether one was. In both cases the client retries with the same key and receives either the stored response or a new acceptance, never two orders.

# Security {#sec-security}

- **Customers.** Tokens stay out of the browser: the backend for frontend holds the session and adds the customer's token server-side [@order-handbook-a2]. The HTTP adapter validates the token; every use case checks that the caller may act on this customer's order, deny by default.
- **Partners.** OAuth 2.0 client credentials with scopes per operation (`orders.place`, `orders.read`, `tracking.write`); a partner sees only orders it placed.
- **Saved methods.** Ordering passes a saved-method identifier to Payment together with the customer reference from the validated token, never one from the request body. Payment uses the method only if that customer owns it [@api-handbook-18-8].
- **Data.** No card data crosses this interface; payment methods are tokens from the provider's hosted fields, identifiers of saved methods or gift-card codes. A gift-card code is redacted from logs like a token and never returned. Customer e-mail addresses are not part of the order representation.
- **Abuse.** Per-caller rate limits; request size and depth limits from the shared parsing configuration [@api-handbook-18-8].

The endpoints that add, list and remove saved payment methods are not part of this contract: only the backends for frontend and the support screen call them, and they are specified with the Payment module. The threat model of this case covers them.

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
| Place an order with no payment field, or with more than one | `422` with the validation problem type |
| Place an order with another customer's saved method, and with a removed one | Both orders end `REJECTED` with `payment_declined`; nothing sent to the provider |
| Place an order as a partner with a saved method | `422` with the validation problem type |
| Place an order with `payments` that do not add up to the total, or with a `gift_card` entry that names a saved method | `422` with the validation problem type |
| Place an order with a gift card and a card that the bank declines | Order ends `REJECTED` with `payment_declined`; the gift card's balance is as before |
| Retry the card payment of an order whose gift card was debited | One new attempt for the card's amount; the gift card is not debited again |
| Send the same key twice at once | One order; the second answer is `409` with the request-in-progress problem type, or the stored response |
| Send a key that another caller has used | A new order; the other caller's response is never returned |
| Read another customer's order | `404` |
| Call any operation without its scope | `403` with the insufficient-scope problem type |
| 501 tracking items | `413` with the batch-too-large problem type |
| Empty batch of tracking items | `422` with the validation problem type |
| Exceed a partner's rate limit | `429` with `Retry-After` |
| Any operation while the database is unavailable | `503` with `Retry-After`; the same key succeeds later |
| Mock server from the contract | Each consumer's prototype runs against it before implementation |

# Change Log {#sec-change_log}

| Version | Date | Change |
| :--- | :--- | :--- |
| 1.0.0 | 2024-07-05 | Placement, reads, cancellation, payment retry, partner operations; service levels and partner rate limits. `savedPaymentMethodId` is in the contract from the start and answers `422` until saved cards launch |
| 1.1.0 | 2025-03-17 | Optional `payments` array for gift cards, the two single-method fields are still accepted; four other optional fields, among them `cancellationRequestedAt` and `paymentRetryUntil` |
| 1.2.0 | 2025-06-16 | Default 12-month range on the order list; five other compatible changes, among them the per-item `problem` in tracking results and `shippedAt` |

The two releases carry the eleven compatible changes of the first year; the repository's changelog lists each with the consumers it affects [@api-assumptions]. There has been no breaking change [@api-handbook-12-7].
