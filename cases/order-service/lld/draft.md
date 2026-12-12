# Low-Level Design: The Order Aggregate

*Detailed design of the Ordering module's aggregate, use cases and saga hooks*

2026-12-08
<a id="sec-introduction"></a>

# Introduction

This document designs the `Order` aggregate at the heart of the Ordering module: its parts, its rules, its states, how it is loaded and saved, and how the saga drives it. It is written for the developers who change the aggregate and for the reviewers of those changes. The SAD keeps the module's place in the core and the saga's coordination; this document keeps what happens inside one order.

This document follows IEEE Std 1016-2009. It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-purpose"></a>

## Purpose

In the previous year, eleven incidents were caused by the old system updating order status from several code paths, each with its own idea of a valid transition [1]. This design gives every rule one home. It decides which objects form the aggregate, which invariants it enforces in one transaction, which rules are eventual, how concurrent commands are resolved, and how each rule is tested without infrastructure.

<a id="sec-scope"></a>

## Scope

The design covers the `Order` aggregate root and the objects inside it, the use cases of the Ordering module that change it (`PlaceOrder`, `ConfirmPayment`, `RejectOrder`, `CancelOrder`, `RecordShipment`), the `OrderRepository` port and its SQL adapter, and the domain events the aggregate records. It does not cover the HTTP adapter, the saga orchestrator's coordination (decision record 0002, kept with the SAD) or the Payment module's provider adapter, beyond the four outcomes that adapter returns.

<a id="sec-references"></a>

## References

- Order Service Architecture Document, version 1.1.0: building block view level 2, order states, consistency and idempotency concepts.
- The decision records on the modular monolith (0001) and the orchestrated saga (0002), kept with the SAD.
- Handbook Section 9.7, the worked example this design is derived from [1], and Section 15.7 for the saga steps [2].

<a id="sec-stakeholders"></a>

# Design Stakeholders and Concerns

| Stakeholder | Concern | View that answers it |
| :--- | :--- | :--- |
| Ordering developers | Where a rule goes; how to add a transition without breaking another | [Logical Structure](#sec-logical_structure), [State Dynamics](#sec-state_dynamics) |
| Domain expert, order operations | That the rules in code are the business's rules, in the business's words | [Algorithms](#sec-algorithms), [Traceability](#sec-traceability) |
| Payments team | Which payment outcomes Ordering understands; idempotency per attempt | [Interfaces](#sec-interfaces), [Error Handling](#sec-error_handling) |
| Operations engineer | What happens when two commands race on one order | [Interaction](#sec-interaction), [Resources](#sec-resources) |
| Reviewers | That every invariant has a test that runs without a database | [Test Approach](#sec-test_approach) |

<a id="sec-context"></a>

# Context

The aggregate is called only by the Ordering module's use cases. The use cases are called by the HTTP adapter (place, cancel, read), by the message adapter through the inbox (saga replies) and by the reconciliation job (resolved payment outcomes). The aggregate does not know any of them, the database, the broker or the provider; it receives commands as method calls and returns domain events.

| Neighbour | Input to the component | Output from the component | Protocol |
| :--- | :--- | :--- | :--- |
| HTTP adapter | `PlaceOrder`, `CancelOrder` commands with the caller's identity | Order resource and status | In-process call to the use case |
| Message adapter (inbox) | `StockReserved`, `StockUnavailable`, payment outcomes, `ShipmentDispatched` | None; the use case's result is a saved order | In-process call after inbox de-duplication |
| Cart and Pricing | Final quote through `Cart.checkout()` | None | Published module interface |
| `OrderRepository` | Stored order with its version | Order to save, events to write to the outbox | Port |
| Saga orchestrator | Reads the order's state to choose its next step | Commands to Inventory and Payment | In-process, same module |

<a id="sec-composition"></a>

# Composition

[Figure 1](#fig-lld-composition) opens the Ordering module around the aggregate. The application layer holds the use cases; the domain layer holds the aggregate, its value objects and the repository port; adapters implement the port.

<a id="fig-lld-composition"></a>

![Use cases in the application layer load an Order through the repository port, call one behaviour and save it. The Order aggregate holds order lines and payment attempts and records domain events. The SQL repository adapter implements the port and writes the order, its version and outbox rows in one transaction. The saga orchestrator reads the order's state and sends commands.](draft_files/diagram-1.svg)

Figure 1. Component diagram: Ordering module around the Order aggregate

<a id="sec-logical_structure"></a>

# Logical Structure

The tactical model was found in a design-level event-storming session and reviewed with the domain expert for names and rules [1].

| Module or class | Responsibility | Depends on |
| :--- | :--- | :--- |
| `Order` (aggregate root) | The state machine; lines; payment attempts; the five invariants; records domain events | `OrderLine`, `PaymentAttempt`, `Money`, `Clock` |
| `PaymentAttempt` (entity inside `Order`) | Attempt identifier used as idempotency key; amount; recorded outcome | `Money` |
| `OrderLine`, `Money`, `Quantity`, `DeliveryAddress` (value objects) | Validity and arithmetic; immutable | Nothing |
| `Cart.checkout()` (factory method in Cart and Pricing) | Creates a valid `Order` in `ACCEPTED` from a priced cart | `PricingService` |
| `PricingService` (domain service in Cart and Pricing) | Prices a cart with stacked promotions and the market's tax plug-in | Price list, tax plug-ins |
| `OrderRepository` (port) | Loads and saves whole orders with a version check | `Order` |
| `OrderAccepted`, `OrderConfirmed`, `OrderRejected`, `OrderCancelled`, `OrderCancellationRequested` (domain events) | Business facts that trigger eventual rules and integration events | Nothing |
| Use cases (`PlaceOrder`, `ConfirmPayment`, `RejectOrder`, `CancelOrder`, `RecordShipment`) | Authorize the caller, load one order, call one behaviour, save it | `OrderRepository`, `Order` |

Business rules live in the aggregate and the value objects, never in the use cases. A use case that contains an `if` about order state is a review finding.

<a id="sec-interfaces"></a>

# Interfaces

| Operation | Input | Output | Errors |
| :--- | :--- | :--- | :--- |
| `Cart.checkout(cart, customer, address)` | A priced cart, the customer reference and a delivery address | New `Order` in `ACCEPTED` with `OrderAccepted` | `CartEmpty`, `QuoteExpired` |
| `Order.startPaymentAttempt(amount, clock)` | Amount to authorize | `PaymentAttempt` with a new `payment_attempt_id`; state `PAYMENT_PENDING` | `AttemptInProgress`, `IllegalTransition` |
| `Order.recordPaymentOutcome(attemptId, outcome)` | One of `AUTHORIZED`, `DECLINED`, `UNKNOWN`, `NOT_RECEIVED` | Updated attempt; no change if the same outcome is already recorded | `UnknownAttempt`, `ConflictingOutcome` |
| `Order.confirmPayment()` | None | State `CONFIRMED` with `OrderConfirmed` | `AuthorizationShort`, `IllegalTransition` |
| `Order.reject(reason)` | `OUT_OF_STOCK` or `PAYMENT_DECLINED` | State `REJECTED` with `OrderRejected` | `IllegalTransition` |
| `Order.cancel(requestedAt)` | Business time at which the customer asked | State `CANCELLED` with `OrderCancelled` | `AlreadyShipped`, `IllegalTransition` |
| `Order.recordShipment(shippedAt)` | Business time of dispatch | Shipment time recorded | `IllegalTransition` |
| `OrderRepository.get(orderId)` / `save(order)` | Identifier / order with its loaded version | Order / new version | `NotFound`, `VersionConflict` |

The four payment outcomes are the only payment vocabulary the aggregate knows. The provider's decline codes, which had begun to appear in the order logic, were moved behind the anti-corruption layer of the Payment context [1].

<a id="sec-information"></a>

# Information

| Entity | Attributes | Relations | Persistence |
| :--- | :--- | :--- | :--- |
| Order | `order_id` (opaque, time-ordered), `customer_ref`, `market`, `state`, `total` (`Money`), `accepted_at`, `shipped_at`, `version` | Has 1..n lines and 0..n payment attempts | `ordering.orders`, one row per order |
| OrderLine | `sku`, `quantity`, `unit_price` (`Money`), `line_total` | Part of one order; immutable after acceptance | `ordering.order_lines` |
| PaymentAttempt | `payment_attempt_id`, `amount`, `outcome`, `started_at`, `resolved_at` | Part of one order | `ordering.payment_attempts` |
| Outbox row | `event_id`, `aggregate_id`, `type`, `payload`, `occurred_at` | Written with the order's change | `ordering.outbox` |
| Saga state | `order_id`, `step`, `deadline`, `attempts` | One per order | `ordering.saga_state` |

The customer's e-mail address is not part of the order; the order holds a customer reference, and the events carry the reference too [3]. Amounts are integers in minor units with an ISO 4217 currency, so no rounding happens inside the aggregate.

<a id="sec-interaction"></a>

# Interaction

[Figure 2](#fig-lld-interaction) shows `ConfirmPayment` racing a customer cancellation, the case the campaign load test exposed. The version check makes one of them fail; the use case reloads the order and re-runs the command, and the rules decide [1].

<a id="fig-lld-interaction"></a>

![The confirm use case and the cancel use case both load version 7 of the order. Confirm saves first and the order becomes CONFIRMED at version 8. Cancel's save fails with a version conflict; it reloads version 8 and re-runs; because the order is confirmed and not shipped, the cancellation is accepted and a void is requested.](draft_files/diagram-2.svg)

Figure 2. Sequence diagram: ConfirmPayment racing a cancellation

In the load test, the conflict rate stayed below one in ten thousand commands, which the team recorded as evidence that the aggregate is small enough [1]. The use case retries a conflict once; a second conflict is returned to the caller as a retryable error.

<a id="sec-state_dynamics"></a>

# State Dynamics

The state machine was written before the code, because every consumer and every screen depends on it [1]. Each transition is a method that checks the invariants and records one domain event.

| State | Event | Guard | Action | Next state |
| :--- | :--- | :--- | :--- | :--- |
| (none) | `Cart.checkout()` | Cart priced; quote valid | Create order and lines; record `OrderAccepted` | `ACCEPTED` |
| `ACCEPTED` | Stock reserved | No attempt in progress | `startPaymentAttempt` | `PAYMENT_PENDING` |
| `ACCEPTED` | Stock unavailable | None | Record `OrderRejected` (`OUT_OF_STOCK`) | `REJECTED` |
| `PAYMENT_PENDING` | Outcome `UNKNOWN` | Attempt is the current one | Keep the attempt open for reconciliation | `PAYMENT_PENDING` |
| `PAYMENT_PENDING` | Outcome `AUTHORIZED` | Authorized sum equals total | `confirmPayment`; record `OrderConfirmed` (pivot) | `CONFIRMED` |
| `PAYMENT_PENDING` | Outcome `DECLINED` | None | Record `OrderRejected` (`PAYMENT_DECLINED`); saga releases stock | `REJECTED` |
| `PAYMENT_PENDING` | Outcome `NOT_RECEIVED` | Provider confirms it never saw the attempt | Close attempt; saga may start a new one | `PAYMENT_PENDING` |
| `CONFIRMED` | `CancelOrder` | Not shipped at `requestedAt` | Record `OrderCancelled`; saga voids or refunds | `CANCELLED` |
| `CONFIRMED` | Shipment dispatched | None | Record `shippedAt`; cancellation refused from now on | `CONFIRMED` |
| `REJECTED`, `CANCELLED` | Any | None | Refuse with `IllegalTransition` | (terminal) |

A shipped order changes only through the returns process of Customer Care, outside this aggregate [1].

<a id="sec-algorithms"></a>

# Algorithms

**Five invariants, checked in one transaction** [1]:

1. An order's lines cannot change after acceptance.
2. Only one payment attempt may be in progress.
3. The sum of successful authorizations equals the order total before confirmation.
4. A confirmed order may be cancelled only before shipment.
5. A rejected order cannot be confirmed.

**Three eventual rules, run after commit through the outbox:** loyalty points, stock reservation release and customer notification. They are handlers of domain events and may run seconds later; none of them can make an order invalid.

**Idempotent outcome.** `recordPaymentOutcome` compares the incoming outcome with the one recorded on the attempt. The same outcome again is a no-operation that records no event; a different final outcome for a resolved attempt is a `ConflictingOutcome` error and an alert, because it means the provider and the platform disagree.

**Business time for cancellation.** A delayed cancellation exposed a rule written against processing time. The rule now compares the time the customer asked, carried by `OrderCancellationRequested` as `requestedAt`, with the shipment time, so a request made before dispatch is honoured even when it is processed after [1].

**Pseudocode of `ConfirmPayment`:**

```text
use case ConfirmPayment(orderId, attemptId, outcome):
  order := repository.get(orderId)
  order.recordPaymentOutcome(attemptId, outcome)   # no-op if already recorded
  if outcome = AUTHORIZED: order.confirmPayment()  # checks invariant 3 and the state
  repository.save(order)                           # version check; events to outbox
  on VersionConflict: reload once and re-run; then return Retryable
```

<a id="sec-resources"></a>

# Resources

The aggregate was measured under the campaign load test to confirm the boundary [1].

| Resource | Limit | Capacity | Concurrency |
| :--- | :--- | :--- | :--- |
| Order size | No hard limit on lines | Typical order: three lines, one attempt; largest observed: 140 lines; load and save under 5 ms in both cases | One version per order |
| Changes per order | Four or five over its life, mostly by its own saga | 500 placements per second at peak | Optimistic locking; conflicts below 1 in 10,000 commands |
| Payment attempts per order | Boundary revisited above about fifty | One attempt typical; gift cards add one per method | One attempt in progress at a time (invariant 2) |
| Use case transaction | One order, its outbox rows and saga state | Short: no remote call inside it | Database transaction |

<a id="sec-error_handling"></a>

# Error Handling

| Failure | Detection | Response | Log |
| :--- | :--- | :--- | :--- |
| Command breaks an invariant | Method guard in the aggregate | Domain error returned; nothing saved | Warning with order identifier and rule name |
| Illegal transition | State machine guard | `IllegalTransition`; message acknowledged as handled | Warning; counter per transition |
| Duplicate payment outcome | Recorded outcome equals incoming | No-operation; no event | Debug |
| Conflicting payment outcome | Recorded final outcome differs | `ConflictingOutcome`; message to dead letter; alert | Error with both outcomes and attempt identifier |
| Version conflict | `save` updates zero rows | Reload once and re-run; then retryable error | Info; conflict counter |
| Unknown order or attempt | Repository or aggregate lookup | `NotFound` or `UnknownAttempt`; message to dead letter | Error |

<a id="sec-configuration"></a>

# Configuration

| Parameter | Default | Environments | Effect |
| :--- | :--- | :--- | :--- |
| `ordering.conflict.retries` | 1 | All | How many times a use case reloads and re-runs after a version conflict |
| `ordering.attempts.review_threshold` | 50 | All | Number of attempts on one order that raises a review alert (boundary revisit trigger) |
| `ordering.quote.max_age` | 15 minutes | All; shorter in tests | How old a cart's quote may be at checkout before `QuoteExpired` (assumed value) |
| `ordering.inbox.retention` | 14 days | All | Inbox retention, twice the broker's redelivery window [4] |

Each value lives in named configuration that links to this document, so a change is reviewed against the rule it serves [3].

<a id="sec-test_approach"></a>

# Test Approach

| Level | What it covers | Tool | Exit criterion |
| :--- | :--- | :--- | :--- |
| Unit | The five invariants, every transition of the state table, idempotent outcomes | Unit test framework with a controllable clock; no database | Every row of [State Dynamics](#sec-state_dynamics) has a test; suite under one second [1] |
| Property | Random sequences of commands never produce an invalid order | Property-based testing on the aggregate | 10,000 generated sequences per build without a failure |
| Integration | Order, lines, attempts and outbox rows saved in one transaction; version conflict | Real database in a container | Crash after commit publishes the event exactly once |
| Contract | Payment's four outcomes; the repository adapter against its in-memory fake | Contract suite run against both | Same results from fake and real adapter |
| Load | Conflict rate and save latency under campaign load | Load test of the core | Conflicts below 1 in 10,000; save under 5 ms at p99 |

The state diagram in the developer documentation is generated from the code's transition table, so the description and the code cannot drift apart without a failing test [1].

<a id="sec-alternatives"></a>

# Alternatives Considered

The aggregate boundary was the main decision, and two alternatives were recorded with it [1].

| Alternative | Why it was attractive | Why it was rejected |
| :--- | :--- | :--- |
| A larger aggregate with the customer's open orders | A limit on unpaid orders could be enforced atomically | The limit is a soft rule that a query can check and correct afterwards; every order of a busy customer would contend for the same version |
| `PaymentAttempt` as an aggregate of its own | Payment could update attempts without loading the order | The invariant that authorizations sum to the order total binds attempts to the order and must be checked in one transaction |

The boundary is revisited if orders with more than about fifty payment attempts become common.

<a id="sec-traceability"></a>

# Traceability

Each requirement below is a rule of the aggregate, the design element that enforces it and the test that pins it.

<a id="tbl-lld-traceability"></a>**Table 12.** Requirements traceability matrix

| ID | Requirement | Design element | Test |
| :--- | :--- | :--- | :--- |
| R-01 | An order's lines cannot change after acceptance. | Order.lines is read-only after ACCEPTED; no method adds or removes lines | UT-ORD-01: changing lines of an accepted order fails with LinesLocked |
| R-02 | Only one payment attempt may be in progress at a time. | Order.startPaymentAttempt checks that no attempt is PENDING | UT-ORD-02: second attempt while one is pending fails with AttemptInProgress |
| R-03 | The sum of successful authorizations equals the order total before confirmation. | Order.confirmPayment compares the authorized sum with the total | UT-ORD-03: confirmation with a partial authorization fails; with the full sum succeeds |
| R-04 | A confirmed order may be cancelled only before shipment. | Order.cancel checks shippedAt is empty; compares business times | UT-ORD-04: cancellation after shipment fails; a delayed cancellation requested before shipment succeeds |
| R-05 | A rejected order cannot be confirmed. | State machine: REJECTED is terminal | UT-ORD-05: confirmPayment on a rejected order fails with IllegalTransition |
| R-06 | A repeated callback for the same payment_attempt_id changes nothing. | PaymentAttempt keeps its recorded outcome; recordOutcome is idempotent | UT-ORD-06: second identical outcome is a no-operation and records no event |
| R-07 | Concurrent commands on one order never both succeed. | Version column checked on save; the use case reloads and re-runs once | IT-ORD-07: concurrent callback and cancellation; exactly one wins |
| R-08 | Every state change publishes exactly one integration event. | Domain events collected by the aggregate and written to the outbox in the same transaction | IT-ORD-08: crash after commit; the event is published once after restart |
| R-09 | Provider decline codes never reach the Order aggregate. | Payment's anti-corruption layer maps provider codes to four domain outcomes | CT-PAY-09: every provider code in the fixture maps to one of the four outcomes |

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 9.7: Modeling the Order aggregate*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch09-tactical-domain-modeling.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 15.7: Making order placement resilient*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch15-distributed-workflows-resilience.qmd
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 3.8: Meeting the Order service's scenarios with tactics*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch03-quality-attribute-tactics.qmd
4. DocForge software architecture examples (2026). *Order service case: illustrative assumptions (cases/order-service/assumptions.yaml)*.
