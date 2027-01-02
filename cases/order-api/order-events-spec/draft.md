# ORDER-EVENTS-v1: Order Events and Payment Commands

*Interface specification of the Order service's asynchronous contract*

2025-03-17
<a id="sec-overview"></a>

# Overview and Parties

ORDER-EVENTS-v1 is the asynchronous contract of the Order service: the integration events it publishes about every order, and the commands its saga sends to Payment [1]. It replaced a synchronous chain in which Ordering called Notification, Loyalty and the warehouse system in turn, so that a slow warehouse delayed confirmations and a Loyalty failure rolled back the order. Since the change, the p99 of a confirmation has fallen from 1.8 to 0.4 seconds, and orders were confirmed throughout a two-hour outage of Loyalty [1].

This document is for the teams that consume the events and for the ordering team that publishes them. The AsyncAPI 3.0 document at `contracts/order-events.yaml` is the readable form of the contract; the schemas themselves are registered in Avro in the schema registry, and the producer's build checks every change against it.

- **Producer:** the Ordering module of the Order service, through its transactional outbox.
- **Consumers:** Notification, Loyalty, Fulfilment and analytics for events; Payment for commands.
- **Version:** 1.1.0; the major version is in the channel address.

This document follows ISO/IEC/IEEE 29148, [OpenAPI 3.1](https://spec.openapis.org/oas/v3.1.0), [AsyncAPI 3.0](https://www.asyncapi.com/docs/reference/specification/v3.0.0) and [RFC 9457](https://www.rfc-editor.org/rfc/rfc9457). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-scope"></a>

## Scope and purpose

The contract separates intent from fact. `AuthorizePayment` is a command to one recipient, Payment, which must act on it; `OrderConfirmed` is an event that any subscriber may react to, and the producer does not wait for any of them [1]. Reactions to confirmation are independent of each other, so they are choreographed; the payment steps are ordered and compensated, so they are orchestrated by the saga (ADR-0002 of the Order service case). Payment answers with its own events, `PaymentAuthorized` and `PaymentFailed`, which belong to Payment's contract and are not repeated here.

<a id="sec-interaction"></a>

# Interaction Diagram

[Figure 1](#fig-flow) shows where each message goes. The outbox and the relay make publication atomic with the order's change; every consumer keeps an inbox or a version check.

<a id="fig-flow"></a>

![API clients place orders with Ordering, which writes order changes and outbox rows to its schema; the relay reads the outbox and publishes order events to the order-events topic and payment commands to the payment queue. Payment reads the commands and calls the payment provider. Notification, Loyalty, Fulfilment and analytics read the order events; analytics can replay thirty days.](draft_files/diagram-1.svg)

Figure 1. Data flow diagram: Order events and payment commands

<a id="sec-operations"></a>

# Operations or Messages

The table is generated from the AsyncAPI contract named in the front matter.

<a id="tbl-messages"></a>**Table 1.** Interface messages

| Channel | Operation | Message |
| :--- | :--- | :--- |
| orders.order-events.v1 | send publishOrderEvents | OrderAccepted |
| orders.order-events.v1 | send publishOrderEvents | OrderConfirmed |
| orders.order-events.v1 | send publishOrderEvents | OrderRejected |
| orders.order-events.v1 | send publishOrderEvents | OrderCancelled |
| payment.commands.v1 | send sendPaymentCommands | AuthorizePayment |
| payment.commands.v1 | send sendPaymentCommands | CapturePayment |
| payment.commands.v1 | send sendPaymentCommands | VoidAuthorization |
| payment.commands.v1 | send sendPaymentCommands | RefundPayment |

<a id="sec-envelope"></a>

## The envelope

Every message carries an envelope and a body [1]. The envelope holds:

<a id="tbl-envelope"></a>**Table 2.** Envelope fields

| Field | Purpose |
| :--- | :--- |
| `eventId` | Unique identifier; the key every inbox de-duplicates on |
| `type`, `schemaVersion` | What the body is and which registered schema it follows |
| `occurredAt` | Business time of the fact, not the time of publication |
| `orderId` | The order, and the partition key, so one order's events stay in order |
| `correlationId`, `causationId`, `traceparent` | Follow one order from the backend for frontend to the last consumer |

<a id="sec-msg-confirmed"></a>

## OrderConfirmed

`OrderConfirmed` carries the state a consumer needs to act without calling back: the customer reference, never the e-mail address; the customer-facing order number; each line's product identifier, quantity, unit price and line total; the order total, tax and currency; the delivery address; and the confirmation time. Payment details are deliberately absent: a consumer that needs payment status asks Payment [1].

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

<a id="sec-msg-commands"></a>

## Payment commands

`AuthorizePayment` carries the order, the `paymentAttemptId`, the amount and exactly one payment method, in one of the three forms of [Table 3](#tbl-payment-forms). `CapturePayment` takes the authorized amount; the saga sends it once the order is confirmed. `VoidAuthorization` releases an authorization that was not captured, when the order cannot proceed or is cancelled; `RefundPayment` returns captured money, with a `refundId` of its own because one payment can be refunded in parts. Each is idempotent by its identifier. Commands travel on a queue, not on the event topic, because each has exactly one recipient that must act.

<a id="tbl-payment-forms"></a>**Table 3.** The three forms of a payment

| Form | Field | Authorize | Capture | Void or refund |
| :--- | :--- | :------- | :--- | :--- |
| Card entered for this order | `paymentMethodToken` | Payment calls the provider with the token | At the provider | At the provider, by its reference to the payment |
| Saved card | `savedPaymentMethod` | Payment checks that the customer owns the method, records the use in the audit log and only then calls the provider | At the provider | At the provider, also when the method has been removed since |
| Gift card, since 1.1.0 | `giftCardCode` | Payment debits the card's balance in its own ledger; the provider is not called | Makes the debit final; the balance does not change again | Credits the balance of the same gift card |

A `savedPaymentMethod` is the method's identifier with the customer, session and device references that Ordering took from the customer's validated token. If the customer does not own the method, Payment answers `PaymentFailed` with the reason "card problem", without a call to the provider. An unknown or expired gift card, or one in another currency, gets the same reason; a balance that is too low gets "insufficient funds". For the order, each of these is a declined payment.

<a id="sec-msg-mixed"></a>

### Orders paid with two methods

The saga sends one `AuthorizePayment` per payment method, each with its own attempt and amount [2]. An order of €129.50 paid with €50.00 from a gift card and the rest with a saved card gives two commands:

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

An order has at most one attempt in progress, so the saga sends the second command only after `PaymentAuthorized` for the first. Gift cards go first, because their answer does not depend on the provider [3].

- **Confirmed.** When the authorized amounts add up to the order total, the order is confirmed and the saga sends one `CapturePayment` per attempt.
- **Declined.** If one method is declined, the order is rejected. The saga sends `VoidAuthorization` for each attempt already authorized, so a gift card gets its balance back.
- **Technical failure.** Only a card can fail this way. A new attempt, by the saga or by the customer's retry, replaces the failed one for the same amount; the other authorizations are kept. If no retry comes in time, the order is rejected and they are voided.
- **Cancelled.** The saga sends `VoidAuthorization` for each authorized attempt whose capture it has not asked for, and `RefundPayment` for the full amount of each of the others. If that refund finds the capture still waiting in Payment, Payment drops the capture and voids the authorization.
- **Refunded in part.** The saga sends the refund to the card first, up to the amount captured on it, and the rest to the gift card, one `RefundPayment` per attempt. A refund for part of an attempt that waits for its capture is carried out after it.

<a id="sec-data_model"></a>

# Data Model

<a id="tbl-messages-consumers"></a>**Table 4.** Messages and their consumers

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

<a id="sec-idempotency"></a>

# Idempotency

Delivery is at least once, so every consumer is written for a second delivery [1]:

- Loyalty and Notification keep an inbox: the `eventId` is recorded in the same transaction as the effect, and a repeated identifier is ignored.
- Fulfilment keeps the `occurredAt` of the last event applied per order and ignores an earlier one, so an older event never reverts a shipment to an earlier state.
- Payment uses `paymentAttemptId` as the provider's idempotency key, and as the key of a gift card's debit, so a repeated `AuthorizePayment` never charges twice.
- Each consumer's build includes the shared fixture that delivers every message twice and out of order and asserts a single effect.

[Figure 2](#fig-duplicate) shows the case every consumer is tested for: the relay publishes a confirmation, crashes before recording its position and publishes it again after restart.

<a id="fig-duplicate"></a>

![The relay publishes OrderConfirmed with event id e-81 and crashes before recording its position; after restart it publishes e-81 again. Loyalty records e-81 in its inbox with the points on the first delivery and ignores the second.](draft_files/diagram-2.svg)

Figure 2. Sequence diagram: A confirmation delivered twice

<a id="sec-errors"></a>

# Errors

<a id="tbl-event-errors"></a>**Table 5.** Failures and their handling

| Failure | Behaviour | Owner |
| :--- | :--- | :--- |
| Consumer fails to process a message | Five retries with backoff, then the subscription's dead-letter channel with an alert [1] | Consumer team |
| Message fails schema validation in the consumer | Dead-letter channel; the producer's registry check should have prevented it, so a defect is opened | Ordering team |
| Dead-lettered message | Replayed with the runbook after the fix | Consumer team |
| Broker unavailable | Events wait in the outbox; publication resumes in commit order | Ordering team |

<a id="sec-timeouts"></a>

# Timeouts and Retries

Publication is not on the customer's path: the order is acknowledged once it and its outbox row are committed. The relay retries publication indefinitely with backoff and alerts when the outbox lag exceeds thirty seconds [4]. Consumers retry five times with backoff and jitter before dead-lettering. Payment's command handling has its own provider timeout of 1.5 seconds and never changes the attempt identifier when it repeats a call [5].

<a id="sec-security"></a>

# Security

- Producers and consumers authenticate to the broker with service identities; the broker grants write on `orders.order-events.v1` to the Order service only, and read per consumer group.
- No message carries card data or the customer's e-mail address; the customer reference is resolved by the consumers that are allowed to.
- Whoever knows a gift card's code can spend it. The code travels only in `AuthorizePayment`, on the queue that Payment alone reads, and is redacted from logs like a token.
- Messages are encrypted in transit; the topic keeps them, delivery address included, for 30 days. A consumer that stores the address longer answers for it in its own retention schedule.

<a id="sec-nfr_sla"></a>

# Non-Functional Requirements and SLA

At the design peak, the confirmation flow produces about 500 `OrderConfirmed` events per second, each about two kilobytes; the order topic has 24 partitions, which keeps each consumer within its measured throughput with room for a doubling of load [1].

<a id="tbl-sla"></a>**Table 6.** Service levels

| Requirement | Target | Measured by |
| :--- | :--- | :--- |
| Publication delay | 95% within 2 seconds of the commit [3]; alert when the outbox lag passes 30 seconds | Outbox lag |
| Notification lag | Oldest unprocessed confirmation under 2 minutes; customers expect the e-mail within five | Consumer-group lag alert [1] |
| Retention | 30 days, so a defect found within a month can be repaired by replay | Topic configuration |
| Throughput | About 500 confirmations per second at peak | Producer metrics |

<a id="sec-versioning"></a>

# Versioning and Deprecation

Schemas are registered with full compatibility: a new version must be readable by old consumers and must read old messages [1]. Adding an optional field, such as `paymentMethods` or `giftCardCode` in 1.1.0, is compatible. A schema cannot say that a consumer acts on a new field, so Payment handled gift cards before Ordering sent the first one. Removing or renaming a field, or changing its meaning, requires a new channel version (`orders.order-events.v2`), published in parallel until every consumer has moved.

<a id="sec-conformance"></a>

# Conformance

| Test | Pass condition |
| :--- | :--- |
| Registry compatibility check in the producer build | Every schema change is fully compatible |
| Shared duplicate fixture in every consumer build | Each message delivered twice and out of order has one effect |
| Duplicate and reordered injection in the test environment | No loyalty points double-counted; no shipment reverted to an older state |
| Replay of one day into a new analytics consumer | Same totals as the finance report |
| Kill consumers mid-processing | No message lost; no duplicate effect |
| `AuthorizePayment` with none, or more than one, of the three payment forms | Refused by the producer's schema check |
| Card declined after a gift card was debited | Order rejected; one void; the gift card's balance as before the order [2] |
| Cancel a confirmed order paid with a gift card and a card, before and after the captures | Each method gets back exactly what it paid |

The replay mode of every consumer suppresses external side effects, so a replay never sends an e-mail twice [1].

<a id="sec-change_log"></a>

# Change Log

| Version | Date | Change |
| :--- | :--- | :--- |
| 1.0.0 | 2024-07-05 | Four order events and four payment commands |
| 1.1.0 | 2025-03-17 | Gift cards: optional `paymentMethods` on `OrderConfirmed`, optional `giftCardCode` on `AuthorizePayment` as the third payment form, one command per payment method; lag objectives and replay rules |

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 14.7: Event design for order confirmation*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch14-messaging-events.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.3: Adding a feature, gift cards*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
3. DocForge software architecture examples (2026). *Order API case: illustrative assumptions (cases/order-api/assumptions.yaml)*.
4. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 15.7: Making order placement resilient*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch15-distributed-workflows-resilience.qmd
5. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.7: Reference figures and case index*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
