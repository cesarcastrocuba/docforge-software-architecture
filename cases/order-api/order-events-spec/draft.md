# ORDER-EVENTS-v1: Order Events and Payment Commands

*Interface specification of the Order service's asynchronous contract*

2026-12-08
<a id="sec-overview"></a>

# Overview and Parties

ORDER-EVENTS-v1 is the asynchronous contract of the Order service: the integration events it publishes about every order, and the commands its saga sends to Payment [1]. It replaced a synchronous chain in which Ordering called Notification, Loyalty and the warehouse system in turn, so that a slow warehouse delayed confirmations and a Loyalty failure rolled back the order.

This document is for the teams that consume the events and for the ordering team that publishes them. The AsyncAPI 3.0 document at `contracts/order-events.yaml` is the readable form of the contract; the schemas themselves are registered in Avro in the schema registry, and the producer's build checks every change against it.

- **Producer:** the Ordering module of the Order service, through its transactional outbox.
- **Consumers:** Notification, Loyalty, Fulfilment and analytics for events; Payment for commands.
- **Version:** 1.1.0; the major version is in the channel address.

This document follows ISO/IEC/IEEE 29148, [OpenAPI 3.1](https://spec.openapis.org/oas/v3.1.0), [AsyncAPI 3.0](https://www.asyncapi.com/docs/reference/specification/v3.0.0) and [RFC 9457](https://www.rfc-editor.org/rfc/rfc9457). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-scope"></a>

## Scope and purpose

The contract separates intent from fact. `AuthorizePayment` is a command to one recipient, Payment, which must act on it; `OrderConfirmed` is an event that any subscriber may react to, and the producer does not know or wait for them [1]. Reactions to confirmation are independent of each other, so they are choreographed; the payment steps are ordered and compensated, so they are orchestrated by the saga (ADR-0002 of the Order service case).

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
| payment.commands.v1 | send sendPaymentCommands | VoidAuthorization |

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
  "orderId": "ord_01JH9A3C2X", "orderNumber": "HL-2612-48213", "customerRef": "cus_7Q2M",
  "lines": [{"sku": "JKT-ALP-M-BLU", "quantity": 1,
             "unitPrice": {"amount": 12950, "currency": "EUR"}, "lineTotal": {"amount": 12950, "currency": "EUR"}}],
  "total": {"amount": 12950, "currency": "EUR"}, "tax": {"amount": 2158, "currency": "EUR"},
  "deliveryAddress": {"city": "Bristol", "country": "GB"}, "confirmedAt": "2026-12-08T10:14:06Z"
}
```

Every field is documented in the generated event catalogue with the consumers that use it, so a change to a field shows who is affected.

<a id="sec-msg-commands"></a>

## Payment commands

`AuthorizePayment` carries the order, the `paymentAttemptId` and the amount; Payment uses the attempt identifier as the provider's idempotency key. `VoidAuthorization` undoes an authorization when the order cannot proceed; it is a new business action, idempotent by the same attempt identifier. Commands travel on a queue, not on the event topic, because each has exactly one recipient that must act.

<a id="sec-data_model"></a>

# Data Model

<a id="tbl-messages-consumers"></a>**Table 3.** Messages and their consumers

| Message | Kind | Carries | Consumers |
| :--- | :--- | :--- | :--- |
| `OrderAccepted` | Event | Order state at acceptance | Analytics |
| `OrderConfirmed` | Event | Order state at confirmation | Notification, Loyalty, Fulfilment, analytics |
| `OrderRejected` | Event | Order identifier and reason | Notification, analytics |
| `OrderCancelled` | Event | Order identifier and the business time of the request | Notification, Loyalty, Fulfilment, analytics |
| `AuthorizePayment` | Command | Attempt identifier, amount, method token | Payment |
| `VoidAuthorization` | Command | Attempt identifier | Payment |

<a id="sec-idempotency"></a>

# Idempotency

Delivery is at least once, so every consumer is written for a second delivery [1]:

- Loyalty and Notification keep an inbox: the `eventId` is recorded in the same transaction as the effect, and a repeated identifier is ignored.
- Fulfilment keeps a version check per order, so an older event never reverts a shipment to an earlier state.
- Payment uses `paymentAttemptId` as the provider's idempotency key, so a repeated `AuthorizePayment` never charges twice.
- Each consumer's build includes the shared fixture that delivers every message twice and out of order and asserts a single effect.

[Figure 2](#fig-duplicate) shows the case every consumer is tested for: the relay publishes a confirmation, crashes before recording its position and publishes it again after restart.

<a id="fig-duplicate"></a>

![The relay publishes OrderConfirmed with event id e-81 and crashes before recording its position; after restart it publishes e-81 again. Loyalty records e-81 in its inbox with the points on the first delivery and ignores the second.](draft_files/diagram-2.svg)

Figure 2. Sequence diagram: A confirmation delivered twice

<a id="sec-errors"></a>

# Errors

<a id="tbl-event-errors"></a>**Table 4.** Failures and their handling

| Failure | Behaviour | Owner |
| :--- | :--- | :--- |
| Consumer fails to process a message | Five retries with backoff, then the subscription's dead-letter channel with an alert [1] | Consumer team |
| Message fails schema validation in the consumer | Dead-letter channel; the producer's registry check should have prevented it, so a defect is opened | Ordering team |
| Dead-lettered message | Replayed with the runbook after the fix | Consumer team |
| Broker unavailable | Events wait in the outbox; publication resumes in commit order | Ordering team |

<a id="sec-timeouts"></a>

# Timeouts and Retries

Publication is not on the customer's path: the order is acknowledged once it and its outbox row are committed. The relay retries publication indefinitely with backoff and alerts when the outbox lag exceeds thirty seconds [2]. Consumers retry five times with backoff and jitter before dead-lettering. Payment's command handling has its own provider timeout of 1.5 seconds and never retries an authorization with a new attempt identifier [3].

<a id="sec-security"></a>

# Security

- Producers and consumers authenticate to the broker with service identities; the broker grants write on `orders.order-events.v1` to the Order service only, and read per consumer group.
- No message carries card data or the customer's e-mail address; the customer reference is resolved by the consumers that are allowed to.
- Messages are encrypted in transit; the topic's 30-day retention is the longest any personal data in it is kept.

<a id="sec-nfr_sla"></a>

# Non-Functional Requirements and SLA

At the design peak, the confirmation flow produces about 500 `OrderConfirmed` events per second, each about two kilobytes; the order topic has 24 partitions, which keeps each consumer within its measured throughput with room for a doubling of load [1].

<a id="tbl-sla"></a>**Table 5.** Service levels

| Requirement | Target | Measured by |
| :--- | :--- | :--- |
| Publication delay | Outbox lag under 30 seconds | Outbox lag alert |
| Notification lag | Oldest unprocessed confirmation under 2 minutes; customers expect the e-mail within five | Consumer-group lag alert [1] |
| Retention | 30 days, so a defect found within a month can be repaired by replay | Topic configuration |
| Throughput | About 500 confirmations per second at peak | Producer metrics |

<a id="sec-versioning"></a>

# Versioning and Deprecation

Schemas are registered with full compatibility: a new version must be readable by old consumers and must read old messages [1]. Adding an optional field, such as `paymentMethods` in 1.1.0, is compatible. Removing or renaming a field, or changing its meaning, requires a new channel version (`orders.order-events.v2`), published in parallel until every consumer has moved.

<a id="sec-conformance"></a>

# Conformance

| Test | Pass condition |
| :--- | :--- |
| Registry compatibility check in the producer build | Every schema change is fully compatible |
| Shared duplicate fixture in every consumer build | Each message delivered twice and out of order has one effect |
| Duplicate and reordered injection in the test environment | No loyalty points double-counted; no shipment reverted to an older state |
| Replay of one day into a new analytics consumer | Same totals as the finance report |
| Kill consumers mid-processing | No message lost; no duplicate effect |

The replay mode of every consumer suppresses external side effects, so a replay never sends an e-mail twice [1].

<a id="sec-change_log"></a>

# Change Log

| Version | Date | Change |
| :--- | :--- | :--- |
| 1.0.0 | 2026-11-21 | Four order events and two payment commands |
| 1.1.0 | 2026-12-08 | Optional `paymentMethods` on `OrderConfirmed` for gift cards; lag objectives and replay rules |

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 14.7: Event design for order confirmation*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch14-messaging-events.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 15.7: Making order placement resilient*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch15-distributed-workflows-resilience.qmd
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.7: Reference figures and case index*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/appendices/appendix-a-worked-cases.qmd
