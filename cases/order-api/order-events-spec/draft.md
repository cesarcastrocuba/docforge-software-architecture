---
title: "ORDER-EVENTS-v1: Order Events and Payment Commands"
subtitle: "Interface specification of the Order service's asynchronous contract"
doc_type: "interface-spec"
interface_id: "ORDER-EVENTS-v1"
version: "1.1.0"
provider: "Order service (ordering team)"
consumers:
  - "Notification"
  - "Loyalty"
  - "Fulfilment"
  - "Analytics"
  - "Payment (commands)"
style: "event"
contract: "contracts/order-events.yaml"
sla:
  availability: "Outbox lag under 30 seconds"
  latency_p95_ms: 2000
  throughput: "About 500 OrderConfirmed events per second at peak"
language: "en"
date: "2025-03-17"
document_control:
  version: "1.1.0"
  status: "Approved"
  owner: "Ordering team"
  reviewers:
    - "Notification team"
    - "Loyalty team"
    - "Fulfilment team"
    - "Analytics team"
  approvers:
    - "Head of engineering"
  history:
    - version: "1.0.0"
      date: "2024-07-05"
      author: "Ordering team"
      changes: "Schema of OrderConfirmed agreed with its four consumers before implementation; the e-mail address of the draft replaced by a customer reference"
    - version: "1.1.0"
      date: "2025-03-17"
      author: "Ordering team"
      changes: "Gift cards: optional paymentMethods on OrderConfirmed, optional giftCardCode on AuthorizePayment, one command per payment method; consumer lag objectives; replay rules"
---

# Overview and Parties {#sec-overview}

ORDER-EVENTS-v1 is the asynchronous contract of the Order service: the integration events it publishes about every order, and the commands its saga sends to Payment [@api-handbook-14-7]. It replaced a synchronous chain in which Ordering called Notification, Loyalty and the warehouse system in turn, so that a slow warehouse delayed confirmations and a Loyalty failure rolled back the order. Since the change, the p99 of a confirmation has fallen from 1.8 to 0.4 seconds, and orders were confirmed throughout a two-hour outage of Loyalty [@api-handbook-14-7].

This document is for the teams that consume the events and for the ordering team that publishes them. The AsyncAPI 3.0 document at `contracts/order-events.yaml` is the readable form of the contract; the schemas themselves are registered in Avro in the schema registry, and the producer's build checks every change against it.

- **Producer:** the Ordering module of the Order service, through its transactional outbox.
- **Consumers:** Notification, Loyalty, Fulfilment and analytics for events; Payment for commands.
- **Version:** 1.1.0; the major version is in the channel address.

<!-- standards -->

## Scope and purpose {#sec-scope}

The contract separates intent from fact. `AuthorizePayment` is a command to one recipient, Payment, which must act on it; `OrderConfirmed` is an event that any subscriber may react to, and the producer does not wait for any of them [@api-handbook-14-7]. Reactions to confirmation are independent of each other, so they are choreographed; the payment steps are ordered and compensated, so they are orchestrated by the saga (ADR-0002 of the Order service case). Payment answers with its own events, `PaymentAuthorized` and `PaymentFailed`, which belong to Payment's contract and are not repeated here.

# Interaction Diagram {#sec-interaction}

@fig-flow shows where each message goes. The outbox and the relay make publication atomic with the order's change; every consumer keeps an inbox or a version check.

```diagram
type: dataflow
id: fig-flow
title: "Order events and payment commands"
orientation: landscape
alt: "API clients place orders with Ordering, which writes order changes and outbox rows to its schema; the relay reads the outbox and publishes order events to the order-events topic and payment commands to the payment queue. Payment reads the commands and calls the payment provider. Notification, Loyalty, Fulfilment and analytics read the order events; analytics can replay thirty days."
elements:
  - {id: clients, kind: external, label: "API clients", at: [0, 0]}
  - {id: ordering, kind: process, label: "1. Ordering", at: [0, 1]}
  - {id: topic, kind: store, label: "D2 Order events topic", at: [0, 2]}
  - {id: subscribers, kind: external, label: "Notification, Loyalty, Fulfilment", at: [0, 3]}
  - {id: outbox, kind: store, label: "D1 Orders and outbox", at: [1, 1]}
  - {id: relay, kind: process, label: "2. Outbox relay", at: [1, 2]}
  - {id: analytics, kind: external, label: "Analytics", at: [1, 3]}
  - {id: queue, kind: store, label: "D3 Payment commands", at: [2, 1]}
  - {id: payment, kind: process, label: "3. Payment", at: [2, 2]}
  - {id: provider, kind: external, label: "Payment provider", at: [2, 3]}
relations:
  - {from: clients, to: ordering, label: "PlaceOrder"}
  - {from: ordering, to: outbox, label: "change, outbox row"}
  - {from: outbox, to: relay, label: "committed rows"}
  - {from: relay, to: topic, label: "order events"}
  - {from: relay, to: queue, label: "commands"}
  - {from: queue, to: payment, label: "one command"}
  - {from: payment, to: provider, label: "authorize"}
  - {from: topic, to: subscribers, label: "OrderConfirmed"}
  - {from: topic, to: analytics, label: "all events, replay"}
```

# Operations or Messages {#sec-operations}

The table is generated from the AsyncAPI contract named in the front matter.

<!-- interface-operations -->

## The envelope {#sec-envelope}

Every message carries an envelope and a body [@api-handbook-14-7]. The envelope holds:

| Field | Purpose |
| :--- | :--- |
| `eventId` | Unique identifier; the key every inbox de-duplicates on |
| `type`, `schemaVersion` | What the body is and which registered schema it follows |
| `occurredAt` | Business time of the fact, not the time of publication |
| `orderId` | The order, and the partition key, so one order's events stay in order |
| `correlationId`, `causationId`, `traceparent` | Follow one order from the backend for frontend to the last consumer |

: Envelope fields {#tbl-envelope}

## OrderConfirmed {#sec-msg-confirmed}

`OrderConfirmed` carries the state a consumer needs to act without calling back: the customer reference, never the e-mail address; the customer-facing order number; each line's product identifier, quantity, unit price and line total; the order total, tax and currency; the delivery address; and the confirmation time. Payment details are deliberately absent: a consumer that needs payment status asks Payment [@api-handbook-14-7].

```json
{
  "orderId": "ord_01JP4XHMFR", "orderNumber": "HL-2503-0941207", "customerRef": "cus_7Q2M",
  "lines": [{"sku": "JKT-ALP-M-BLU", "quantity": 1,
             "unitPrice": {"amount": 12950, "currency": "EUR"},
             "lineTotal": {"amount": 12950, "currency": "EUR"}}],
  "total": {"amount": 12950, "currency": "EUR"}, "tax": {"amount": 2158, "currency": "EUR"},
  "deliveryAddress": {"line1": "12 rue de la République", "city": "Lyon",
                      "postalCode": "69002", "country": "FR"},
  "confirmedAt": "2025-03-19T10:14:06Z", "paymentMethods": ["card"]
}
```

Every field is documented in the generated event catalogue with the consumers that use it, so a change to a field shows who is affected.

## Payment commands {#sec-msg-commands}

`AuthorizePayment` carries the order, the `paymentAttemptId`, the amount and exactly one payment method, in one of the three forms of @tbl-payment-forms. `CapturePayment` takes the authorized amount; the saga sends it once the order is confirmed. `VoidAuthorization` releases an authorization that was not captured, when the order cannot proceed or is cancelled; `RefundPayment` returns captured money, with a `refundId` of its own because one payment can be refunded in parts. Each is idempotent by its identifier. Commands travel on a queue, not on the event topic, because each has exactly one recipient that must act.

| Form | Field | Authorize | Capture | Void or refund |
| :--- | :--- | :------- | :--- | :--- |
| Card entered for this order | `paymentMethodToken` | Payment calls the provider with the token | At the provider | At the provider, by its reference to the payment |
| Saved card | `savedPaymentMethod` | Payment checks that the customer owns the method, records the use in the audit log and only then calls the provider | At the provider | At the provider, also when the method has been removed since |
| Gift card, since 1.1.0 | `giftCardCode` | Payment debits the card's balance in its own ledger; the provider is not called | Makes the debit final; the balance does not change again | Credits the balance of the same gift card |

: The three forms of a payment {#tbl-payment-forms}

A `savedPaymentMethod` is the method's identifier with the customer, session and device references that Ordering took from the customer's validated token. If the customer does not own the method, Payment answers `PaymentFailed` with the reason "card problem", without a call to the provider. An unknown or expired gift card, or one in another currency, gets the same reason; a balance that is too low gets "insufficient funds". For the order, each of these is a declined payment.

### Orders paid with two methods {#sec-msg-mixed}

The saga sends one `AuthorizePayment` per payment method, each with its own attempt and amount [@api-handbook-a3]. An order of €129.50 paid with €50.00 from a gift card and the rest with a saved card gives two commands:

```json
[
  {"orderId": "ord_01JP5C7T2D", "paymentAttemptId": "pay_01JP5C7W4A",
   "amount": {"amount": 5000, "currency": "EUR"},
   "giftCardCode": "GC-EXAMPLE-0001"},
  {"orderId": "ord_01JP5C7T2D", "paymentAttemptId": "pay_01JP5C7X8E",
   "amount": {"amount": 7950, "currency": "EUR"},
   "savedPaymentMethod": {"savedPaymentMethodId": "pm_4T8K", "customerRef": "cus_7Q2M",
                          "sessionRef": "ses_83HV", "deviceRef": "dev_2F6N"}}
]
```

An order has at most one attempt in progress, so the saga sends the second command only after `PaymentAuthorized` for the first. Gift cards go first, because their answer does not depend on the provider [@api-assumptions].

- **Confirmed.** When the authorized amounts add up to the order total, the order is confirmed and the saga sends one `CapturePayment` per attempt.
- **Declined.** If one method is declined, the order is rejected. The saga sends `VoidAuthorization` for each attempt already authorized, so a gift card gets its balance back.
- **Technical failure.** Only a card can fail this way. A new attempt, by the saga or by the customer's retry, replaces the failed one for the same amount; the other authorizations are kept. If no retry comes in time, the order is rejected and they are voided.
- **Cancelled.** The saga sends `VoidAuthorization` for each authorized attempt whose capture it has not asked for, and `RefundPayment` for the full amount of each of the others. If that refund finds the capture still waiting in Payment, Payment drops the capture and voids the authorization.
- **Refunded in part.** The saga sends the refund to the card first, up to the amount captured on it, and the rest to the gift card, one `RefundPayment` per attempt. A refund for part of an attempt that waits for its capture is carried out after it.

# Data Model {#sec-data_model}

| Message | Kind | Carries | Consumers |
| :--- | :--- | :--- | :--- |
| `OrderAccepted` | Event | Order state at acceptance | Analytics |
| `OrderConfirmed` | Event | Order state at confirmation | Notification, Loyalty, Fulfilment, analytics |
| `OrderRejected` | Event | Order identifier and number, customer reference, reason | Notification, analytics |
| `OrderCancelled` | Event | Order identifier and number, customer reference, business time of the request | Notification, Loyalty, Fulfilment, analytics |
| `AuthorizePayment` | Command | Attempt identifier, amount, and one of card token, saved method or gift-card code | Payment |
| `CapturePayment` | Command | Attempt identifier, amount | Payment |
| `VoidAuthorization` | Command | Attempt identifier | Payment |
| `RefundPayment` | Command | Attempt identifier, refund identifier, amount | Payment |

: Messages and their consumers {#tbl-messages-consumers}

# Idempotency {#sec-idempotency}

Delivery is at least once, so every consumer is written for a second delivery [@api-handbook-14-7]:

- Loyalty and Notification keep an inbox: the `eventId` is recorded in the same transaction as the effect, and a repeated identifier is ignored.
- Fulfilment keeps the `occurredAt` of the last event applied per order and ignores an earlier one, so an older event never reverts a shipment to an earlier state.
- Payment uses `paymentAttemptId` as the provider's idempotency key, and as the key of a gift card's debit, so a repeated `AuthorizePayment` never charges twice.
- Each consumer's build includes the shared fixture that delivers every message twice and out of order and asserts a single effect.

@fig-duplicate shows the case every consumer is tested for: the relay publishes a confirmation, crashes before recording its position and publishes it again after restart.

```diagram
type: sequence
id: fig-duplicate
title: "A confirmation delivered twice"
alt: "The relay publishes OrderConfirmed with event id e-81 and crashes before recording its position; after restart it publishes e-81 again. Loyalty records e-81 in its inbox with the points on the first delivery and ignores the second."
participants:
  - {id: relay, kind: container, label: "Outbox relay"}
  - {id: broker, kind: container, label: "Order events topic"}
  - {id: loyalty, kind: system, external: true, label: "Loyalty"}
messages:
  - {from: relay, to: broker, label: "OrderConfirmed, eventId e-81"}
  - {from: broker, to: loyalty, label: "e-81: inbox + points, one transaction"}
  - {from: relay, to: broker, label: "Restart: e-81 again"}
  - {from: broker, to: loyalty, label: "e-81 known: ignored"}
```

# Errors {#sec-errors}

| Failure | Behaviour | Owner |
| :--- | :--- | :--- |
| Consumer fails to process a message | Five retries with backoff, then the subscription's dead-letter channel with an alert [@api-handbook-14-7] | Consumer team |
| Message fails schema validation in the consumer | Dead-letter channel; the producer's registry check should have prevented it, so a defect is opened | Ordering team |
| Dead-lettered message | Replayed with the runbook after the fix | Consumer team |
| Broker unavailable | Events wait in the outbox; publication resumes in commit order | Ordering team |

: Failures and their handling {#tbl-event-errors}

# Timeouts and Retries {#sec-timeouts}

Publication is not on the customer's path: the order is acknowledged once it and its outbox row are committed. The relay retries publication indefinitely with backoff and alerts when the outbox lag exceeds thirty seconds [@order-handbook-15-7]. Consumers retry five times with backoff and jitter before dead-lettering. Payment's command handling has its own provider timeout of 1.5 seconds and never changes the attempt identifier when it repeats a call [@swa-handbook-a7].

# Security {#sec-security}

- Producers and consumers authenticate to the broker with service identities; the broker grants write on `orders.order-events.v1` to the Order service only, and read per consumer group.
- No message carries card data or the customer's e-mail address; the customer reference is resolved by the consumers that are allowed to.
- Whoever knows a gift card's code can spend it. The code travels only in `AuthorizePayment`, on the queue that Payment alone reads, and is redacted from logs like a token.
- Messages are encrypted in transit; the topic keeps them, delivery address included, for 30 days. A consumer that stores the address longer answers for it in its own retention schedule.

# Non-Functional Requirements and SLA {#sec-nfr_sla}

At the design peak, the confirmation flow produces about 500 `OrderConfirmed` events per second, each about two kilobytes; the order topic has 24 partitions, which keeps each consumer within its measured throughput with room for a doubling of load [@api-handbook-14-7].

| Requirement | Target | Measured by |
| :--- | :--- | :--- |
| Publication delay | 95% within 2 seconds of the commit [@api-assumptions]; alert when the outbox lag passes 30 seconds | Outbox lag |
| Notification lag | Oldest unprocessed confirmation under 2 minutes; customers expect the e-mail within five | Consumer-group lag alert [@api-handbook-14-7] |
| Retention | 30 days, so a defect found within a month can be repaired by replay | Topic configuration |
| Throughput | About 500 confirmations per second at peak | Producer metrics |

: Service levels {#tbl-sla}

# Versioning and Deprecation {#sec-versioning}

Schemas are registered with full compatibility: a new version must be readable by old consumers and must read old messages [@api-handbook-14-7]. Adding an optional field, such as `paymentMethods` or `giftCardCode` in 1.1.0, is compatible. A schema cannot say that a consumer acts on a new field, so Payment handled gift cards before Ordering sent the first one. Removing or renaming a field, or changing its meaning, requires a new channel version (`orders.order-events.v2`), published in parallel until every consumer has moved.

# Conformance {#sec-conformance}

| Test | Pass condition |
| :--- | :--- |
| Registry compatibility check in the producer build | Every schema change is fully compatible |
| Shared duplicate fixture in every consumer build | Each message delivered twice and out of order has one effect |
| Duplicate and reordered injection in the test environment | No loyalty points double-counted; no shipment reverted to an older state |
| Replay of one day into a new analytics consumer | Same totals as the finance report |
| Kill consumers mid-processing | No message lost; no duplicate effect |
| `AuthorizePayment` with none, or more than one, of the three payment forms | Refused by the producer's schema check |
| Card declined after a gift card was debited | Order rejected; one void; the gift card's balance as before the order [@api-handbook-a3] |
| Cancel a confirmed order paid with a gift card and a card, before and after the captures | Each method gets back exactly what it paid |

The replay mode of every consumer suppresses external side effects, so a replay never sends an e-mail twice [@api-handbook-14-7].

# Change Log {#sec-change_log}

| Version | Date | Change |
| :--- | :--- | :--- |
| 1.0.0 | 2024-07-05 | Four order events and four payment commands |
| 1.1.0 | 2025-03-17 | Gift cards: optional `paymentMethods` on `OrderConfirmed`, optional `giftCardCode` on `AuthorizePayment` as the third payment form, one command per payment method; lag objectives and replay rules |
