# Low-Level Design: The Order Aggregate

*Detailed design of the Ordering module's aggregate, use cases and saga hooks*

2025-01-20
<a id="sec-introduction"></a>

# Introduction

This document designs the `Order` aggregate at the heart of the Ordering module: its parts, its rules, its states, how it is loaded and saved, and how the saga drives it. It is written for the developers who change the aggregate and for the reviewers of those changes. The SAD keeps the module's place in the core and the saga's coordination; this document keeps what happens inside one order.

This document follows IEEE Std 1016-2009. It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-purpose"></a>

## Purpose

In the year before the rebuild, eleven incidents were caused by the old system updating order status from several code paths, each with its own idea of a valid transition; in the first six months of this design no invariant violation reached production [1]. The design gives every rule one home. It decides which objects form the aggregate, which invariants it enforces in one transaction, which rules are eventual, how concurrent commands are resolved, and how each rule is tested without infrastructure.

<a id="sec-scope"></a>

## Scope

The design covers the `Order` aggregate root and the objects inside it, the use cases of the Ordering module that change it (`PlaceOrder`, `ConfirmPayment`, `RejectOrder`, `CancelOrder`, `RecordShipment`), the `OrderRepository` port and its SQL adapter, and the domain events the aggregate records. It does not cover the HTTP adapter, the saga orchestrator's coordination (decision record 0002, kept with the SAD) or the Payment module's provider adapter, beyond the results that adapter returns.

<a id="sec-references"></a>

## References

- Order Service Architecture Document, version 1.2.0: building block view level 2, order states, consistency and idempotency concepts.
- The decision records on the modular monolith (0001) and the orchestrated saga (0002), kept with the SAD.
- Handbook Section 9.7, the worked example this design is derived from [1], and Section 15.7 for the saga steps [2].

<a id="sec-stakeholders"></a>

# Design Stakeholders and Concerns

| Stakeholder | Concern | View that answers it |
| :--- | :--- | :--- |
| Ordering developers | Where a rule goes; how to add a transition without breaking another | [Logical Structure](#sec-logical_structure), [State Dynamics](#sec-state_dynamics) |
| Domain expert, order operations | That the rules in code are the business's rules, in the business's words | [Algorithms](#sec-algorithms), [Traceability](#sec-traceability) |
| Payment module owner | Which payment results Ordering understands; idempotency per attempt | [Interfaces](#sec-interfaces), [Error Handling](#sec-error_handling) |
| Operations engineer | What happens when two commands race on one order | [Interaction](#sec-interaction), [Resources](#sec-resources) |
| Reviewers | That every invariant has a test that runs without a database | [Test Approach](#sec-test_approach) |

<a id="sec-context"></a>

# Context

The aggregate is called only by the Ordering module's use cases. The use cases are called by the HTTP adapter (place, cancel, read), by the message adapter through the inbox (saga replies) and by the reconciliation job (resolved payment outcomes). The aggregate does not know any of them, the database, the broker or the provider; it receives commands as method calls and returns domain events.

| Neighbour | Input to the component | Output from the component | Protocol |
| :--- | :--- | :--- | :--- |
| HTTP adapter | `PlaceOrder`, `CancelOrder` commands with the caller's identity | Order resource and status | In-process call to the use case |
| Message adapter (inbox) | `StockReserved`, `StockUnavailable`, `PaymentAuthorized`, `PaymentFailed`, `ShipmentDispatched` | None; the use case's result is a saved order | In-process call after inbox de-duplication |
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
| `PaymentAttempt` (entity inside `Order`) | Attempt identifier used as idempotency key; amount; recorded result | `Money` |
| `OrderLine`, `Money`, `Quantity`, `DeliveryAddress` (value objects) | Validity and arithmetic; immutable | Nothing |
| `Cart.checkout()` (factory method in Cart and Pricing) | Creates a valid `Order` in `ACCEPTED` from a priced cart | `PricingService` |
| `PricingService` (domain service in Cart and Pricing) | Prices a cart with stacked promotions and the market's tax plug-in | Price list, tax plug-ins |
| `OrderRepository` (port) | Loads and saves whole orders with a version check | `Order` |
| `OrderAccepted`, `OrderConfirmed`, `OrderRejected`, `OrderCancelled` (domain events) | Business facts that trigger the eventual rules; each is also published as an integration event | Nothing |
| `OrderCancellationRequested` (domain event, internal) | Tells the saga that a cancellation waits; not published, because no subscriber can act on it | Nothing |
| Use cases (`PlaceOrder`, `ConfirmPayment`, `RejectOrder`, `CancelOrder`, `RecordShipment`) | Authorize the caller, load one order, call one behaviour, save it | `OrderRepository`, `Order` |

Business rules live in the aggregate and the value objects, never in the use cases. A use case that contains an `if` about order state is a review finding.

<a id="sec-interfaces"></a>

# Interfaces

Unless another owner is named, the operations are methods of `Order`.

| Operation | Input | Output | Errors |
| :--- | :--- | :--- | :--- |
| `Cart.checkout` | A priced cart, the customer reference and a delivery address | New `Order` in `ACCEPTED` with `OrderAccepted` | `CartEmpty`, `QuoteExpired` |
| `startPaymentAttempt` | Amount to authorize, clock | `PaymentAttempt` with a new `payment_attempt_id`; state `PAYMENT_PENDING` | `AttemptInProgress`, `IllegalTransition` |
| `recordPaymentOutcome` | Attempt identifier; `AUTHORIZED`, `UNKNOWN`, or `FAILED` with one of four reasons | Updated attempt; no change if the same outcome is already recorded | `UnknownAttempt`, `ConflictingOutcome` |
| `confirmPayment` | None | State `CONFIRMED` with `OrderConfirmed`; or, if a cancellation was requested, `CANCELLED` with `OrderCancelled` | `AuthorizationShort`, `IllegalTransition` |
| `reject` | Reason: `OUT_OF_STOCK` (before the payment, or after it when the reservation was lost), `PAYMENT_DECLINED` or `PAYMENT_NOT_COMPLETED` | State `REJECTED` with `OrderRejected` | `IllegalTransition` |
| `cancelIfRequested` | None; called after a technical failure | State `CANCELLED` with `OrderCancelled` if a cancellation was requested; no change otherwise | `AttemptInProgress` |
| `cancel` | `requestedAt`, the business time at which the customer asked | State `CANCELLED` with `OrderCancelled`; while an attempt is in progress, the state stays and `OrderCancellationRequested` is recorded | `AlreadyShipped`, `IllegalTransition` |
| `recordShipment` | `shippedAt`, the business time of dispatch, and the tracking number | Both recorded; no event, because Fulfilment has already published the dispatch | `IllegalTransition` |
| `get` / `save` on `OrderRepository` | Identifier / order with its loaded version | Order / new version | `NotFound`, `VersionConflict` |

The aggregate knows four reasons for a failed attempt and no provider code. The provider returns more than forty decline codes; some had begun to appear in the order logic in the first months, and were moved behind the anti-corruption layer of the Payment context [3]. Each reason carries a rule for what may follow [4]:

| Reason | What the aggregate allows next | What the customer reads |
| :--- | :--- | :--- |
| Insufficient funds | `reject(PAYMENT_DECLINED)` | The bank did not approve the payment; place the order again with another method |
| Card problem | `reject(PAYMENT_DECLINED)` | The card could not be used; check its details or choose another |
| Suspected fraud | `reject(PAYMENT_DECLINED)` | The same wording as insufficient funds, so that a tester of stolen cards learns nothing |
| Technical failure, including an attempt the provider never received | One new attempt by the saga; then ten minutes for a retry by the customer; then `reject(PAYMENT_NOT_COMPLETED)` | We could not reach your bank; try again |

<a id="sec-information"></a>

# Information

| Entity | Attributes | Relations | Persistence |
| :--- | :--- | :--- | :--- |
| Order | `order_id` (opaque, time-ordered), `order_number` (customer-facing, unique), `customer_ref`, `market`, `state`, `total` (`Money`), `accepted_at`, `cancellation_requested_at`, `shipped_at`, `tracking_number`, `version` | Has 1..n lines and 0..n payment attempts | `ordering.orders`, one row per order |
| OrderLine | `sku`, `quantity`, `unit_price` (`Money`), `line_total` | Part of one order; immutable after acceptance | `ordering.order_lines` |
| PaymentAttempt | `payment_attempt_id`, `amount`, `outcome`, `started_at`, `resolved_at` | Part of one order | `ordering.payment_attempts` |
| Outbox row | `event_id`, `aggregate_id`, `type`, `payload`, `occurred_at` | Written with the order's change | `ordering.outbox` |
| Sellable count | `sku`, `units` | Not part of the aggregate; lowered by a conditional update in the placement transaction | `ordering.sellable_stock` |
| Order-number counter | `month`, `last_number` | Not part of the aggregate; one row per month, raised in the placement transaction | `ordering.order_number_counter` |
| Saga state | `order_id`, `step`, `deadline`, `attempts` | One per order | `ordering.saga_state` |

An order has two identifiers with different readers. `order_id` is generated by the application before the insert and goes into links, the API, events and partner systems. `order_number`, such as `HL-2501-0941207`, is what the customer reads in an e-mail and quotes to the contact centre. It comes from the counter, because finance's reports expect a series without gaps [4]. The repository assigns it while saving a new order; the aggregate never changes it.

The customer's e-mail address is not part of the order; the order holds a customer reference, and the events carry the reference too [5]. Amounts are integers in minor units with an ISO 4217 currency, so no rounding happens inside the aggregate.

<a id="sec-interaction"></a>

# Interaction

[Figure 2](#fig-lld-interaction) shows `ConfirmPayment` racing a customer cancellation, the case the load test exposed. Both use cases load version 7, in which the order is `PAYMENT_PENDING`. The version check makes the second save fail; that use case reloads the order and re-runs its command, and the rules decide on the new state [1].

<a id="fig-lld-interaction"></a>

![The confirm use case and the cancel use case both load version 7 of the order, which is PAYMENT_PENDING. Confirm saves first and the order becomes CONFIRMED at version 8. Cancel tries to save its cancellation request on version 7 and gets a version conflict. It reloads version 8 and re-runs; because the order is confirmed and not shipped, it saves CANCELLED as version 9 and the saga requests a void.](draft_files/diagram-2.svg)

Figure 2. Sequence diagram: ConfirmPayment racing a cancellation

If the cancellation saves first, version 8 is still `PAYMENT_PENDING` with a request recorded. `ConfirmPayment` then fails its save, reloads, records the authorization and finds the request, so it saves `CANCELLED` as version 9. The customer gets the same result in both orders: a cancelled order and one void. Before this rule existed, a cancellation that arrived a moment too early was refused and the same cancellation a moment later was accepted, which customer service could not explain to anyone [4].

In the load test, the conflict rate stayed below one in ten thousand commands, which the team recorded as evidence that the aggregate is small enough [1]. The use case retries a conflict once; a second conflict is returned to the caller as a retryable error.

<a id="sec-state_dynamics"></a>

# State Dynamics

The state machine was written before the code, because every consumer and every screen depends on it [1]. Each transition is a method that checks the invariants. Five transitions record a domain event: acceptance, confirmation, rejection, cancellation and the request to cancel. The first four are published, once per order at most for each. The start of a payment and the recording of its outcome change the order and are saved with the saga's state, but they record no event, because only the saga acts on them.

| State | Event | Guard | Action | Next state |
| :--- | :--- | :--- | :--- | :--- |
| (none) | `Cart.checkout()` | Cart priced; quote valid | Create order and lines; record `OrderAccepted` | `ACCEPTED` |
| `ACCEPTED` | Stock reserved | No attempt in progress | `startPaymentAttempt` | `PAYMENT_PENDING` |
| `ACCEPTED` | Stock unavailable | None | Record `OrderRejected` (`OUT_OF_STOCK`) | `REJECTED` |
| `ACCEPTED` | `CancelOrder` | None | Record `OrderCancelled`; saga releases any reservation that still arrives | `CANCELLED` |
| `PAYMENT_PENDING` | `CancelOrder` | An attempt is in progress | Record `OrderCancellationRequested` with `requestedAt` | `PAYMENT_PENDING` |
| `PAYMENT_PENDING` | `CancelOrder` | No attempt in progress | Record `OrderCancelled`; saga releases stock | `CANCELLED` |
| `PAYMENT_PENDING` | Outcome `UNKNOWN` | Attempt is the current one | Keep the attempt open for reconciliation | `PAYMENT_PENDING` |
| `PAYMENT_PENDING` | Outcome `AUTHORIZED` | Authorized sum equals total; no cancellation requested; reservation held | `confirmPayment`; record `OrderConfirmed` (pivot) | `CONFIRMED` |
| `PAYMENT_PENDING` | Outcome `AUTHORIZED` | The saga has recorded that the reservation was lost | Record `OrderRejected` (`OUT_OF_STOCK`); saga voids | `REJECTED` |
| `PAYMENT_PENDING` | Outcome `AUTHORIZED` | Cancellation requested | Record `OrderCancelled`; saga voids and releases stock | `CANCELLED` |
| `PAYMENT_PENDING` | Outcome `FAILED`, declined by the bank | None | Record `OrderRejected` (`PAYMENT_DECLINED`); saga releases stock | `REJECTED` |
| `PAYMENT_PENDING` | Outcome `FAILED`, technical | No cancellation requested | Close the attempt; a new one may start | `PAYMENT_PENDING` |
| `PAYMENT_PENDING` | Outcome `FAILED`, technical | Cancellation requested | Close the attempt; `cancelIfRequested` records `OrderCancelled`; saga releases stock | `CANCELLED` |
| `PAYMENT_PENDING` | Retry time expired | No attempt in progress | Record `OrderRejected` (`PAYMENT_NOT_COMPLETED`); saga releases stock | `REJECTED` |
| `CONFIRMED` | `CancelOrder` | `requestedAt` before `shippedAt`, or not shipped | Record `OrderCancelled`; saga voids or refunds | `CANCELLED` |
| `CONFIRMED` | Shipment dispatched | None | Record `shippedAt` and the tracking number | `CONFIRMED` |
| `REJECTED`, `CANCELLED` | Any | None | Refuse with `IllegalTransition` | (terminal) |

A cancellation requested after shipment is refused; the customer uses the returns process of Customer Care, outside this aggregate [1]. When a request made before shipment is processed after it, the order is cancelled and refunded, and Customer Care receives the parcel back as a return [4].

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

**Business time for cancellation.** A delayed cancellation exposed a rule written against processing time. The rule now compares the time the customer asked, carried by `OrderCancellationRequested` as `requestedAt`, with the shipment time, so a request made before dispatch is honoured even when it is processed after [1]. The HTTP adapter sets `requestedAt` when the request arrives; a client cannot choose it.

**Pseudocode of `ConfirmPayment`:**

```text
use case ConfirmPayment(orderId, attemptId, outcome):
  order := repository.get(orderId)
  isNew := order.recordPaymentOutcome(attemptId, outcome)
  if not isNew: return Done                        # a repeated callback stops here
  if outcome = AUTHORIZED and order is fully authorized:
    if saga.reservationLost(orderId): order.reject(OUT_OF_STOCK)
    else: order.confirmPayment()                   # CANCELLED if requested
  if outcome = FAILED(TECHNICAL):
    order.cancelIfRequested()                      # else stays PAYMENT_PENDING
  if outcome = FAILED(any other reason):
    order.reject(PAYMENT_DECLINED)                 # also if cancellation requested
  repository.save(order)                           # version check; events to outbox
  on VersionConflict: reload once and re-run; then return Retryable
```

An `UNKNOWN` outcome is saved with the attempt and changes nothing else; reconciliation calls the use case again when the outcome is known. After a technical failure without a cancellation, the saga reads the order and decides whether to start the second attempt. `RejectOrder` handles the two rejections that no payment outcome causes: stock unavailable before the payment, and a retry time that has expired.

<a id="sec-resources"></a>

# Resources

The aggregate was measured under the load test at campaign level to confirm the boundary [1].

| Resource | Limit | Capacity | Concurrency |
| :--- | :--- | :--- | :--- |
| Order size | No hard limit on lines | Typical order: three lines, one attempt; largest observed: 140 lines; load and save under 5 ms in both cases | One version per order |
| Changes per order | Four or five over its life, mostly by its own saga | 500 placements per second at peak | Optimistic locking; conflicts below 1 in 10,000 commands |
| Payment attempts per order | Boundary revisited above about fifty | One attempt typical | One attempt in progress at a time (invariant 2) |
| Use case transaction | One order, its outbox rows and saga state | Short: no remote call inside it | Database transaction |
| Order-number counter | One row, held from the number's assignment to the commit | The load test before release passed at 500 placements per second [1] | Placements take turns. The number is assigned last, after the stock rows, so the row is held as briefly as possible. The sale of January 2025 slowed down at this same rate; its cause is still being looked for |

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
| `ordering.quote.max_age` | 15 minutes | All; shorter in tests | How old a cart's quote may be at checkout before `QuoteExpired` [4] |
| `ordering.payment.retry_window` | 10 minutes | All; shorter in tests | How long an order without a payment in progress waits for the customer to try again; below the fifteen-minute saga alert [4] |
| `ordering.inbox.retention` | 14 days | All | Inbox retention, twice the broker's redelivery window [4] |

Each value lives in named configuration that links to this document, so a change is reviewed against the rule it serves [5].

<a id="sec-test_approach"></a>

# Test Approach

| Level | What it covers | Tool | Exit criterion |
| :--- | :--- | :--- | :--- |
| Unit | The five invariants, every transition of the state table, idempotent outcomes | Unit test framework with a controllable clock; no database | Every row of [State Dynamics](#sec-state_dynamics) has a test; suite under one second [1] |
| Property | Random sequences of commands never produce an invalid order | Property-based testing on the aggregate | 10,000 generated sequences per build without a failure |
| Integration | Order, lines, attempts and outbox rows saved in one transaction; version conflict | Real database in a container | After a crash between commit and publication, or between publication and the relay's stored position, the event has been published at least once, always with the same `event_id`, and a consumer with an inbox shows one effect |
| Contract | Payment's results and four failure reasons; the repository adapter against its in-memory fake | Contract suite run against both | Same results from fake and real adapter |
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

<a id="tbl-lld-traceability"></a>**Table 13.** Requirements traceability matrix

| ID | Requirement | Design element | Test |
| :--- | :--- | :--- | :--- |
| R-01 | An order's lines cannot change after acceptance. | Order.lines is read-only after ACCEPTED; no method adds or removes lines | UT-ORD-01: changing lines of an accepted order fails with LinesLocked |
| R-02 | Only one payment attempt may be in progress at a time. | Order.startPaymentAttempt checks that no attempt is PENDING | UT-ORD-02: second attempt while one is pending fails with AttemptInProgress |
| R-03 | The sum of successful authorizations equals the order total before confirmation. | Order.confirmPayment compares the authorized sum with the total | UT-ORD-03: confirmation with a partial authorization fails; with the full sum succeeds |
| R-04 | A confirmed order may be cancelled only before shipment. | Order.cancel compares requestedAt with shippedAt, both business times | UT-ORD-04: a cancellation requested after shipment fails; one requested before shipment and processed later succeeds |
| R-05 | A rejected order cannot be confirmed. | State machine: REJECTED is terminal | UT-ORD-05: confirmPayment on a rejected order fails with IllegalTransition |
| R-06 | A repeated callback for the same payment_attempt_id changes nothing. | PaymentAttempt keeps its recorded outcome; recordPaymentOutcome is idempotent | UT-ORD-06: second identical outcome is a no-operation and records no event |
| R-07 | Concurrent commands on one order lose no update: each is decided on the version it saves. | Version column checked on save; the use case reloads and re-runs once | IT-ORD-07: callback and cancellation in both orders of arrival; the order ends CANCELLED with exactly one void |
| R-08 | Acceptance, confirmation, rejection and cancellation each write exactly one integration event, which is published at least once. | Domain events collected by the aggregate and written to the outbox in the same transaction; the relay may repeat a publication with the same event_id | IT-ORD-08: relay stopped after the commit and after the publication; at least one publication, one event_id, one effect in a consumer with an inbox |
| R-09 | Provider decline codes never reach the Order aggregate. | Payment's anti-corruption layer maps provider codes to four failure reasons | CT-PAY-09: every provider code in the fixture maps to one of the four reasons; an unlisted code leaves the attempt UNKNOWN and raises an alert |

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 9.7: Modeling the Order aggregate*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch09-tactical-domain-modeling.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 15.7: Making order placement resilient*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch15-distributed-workflows-resilience.qmd
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 9.6.4: The anti-corruption layer and provider codes*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch09-tactical-domain-modeling.qmd
4. DocForge software architecture examples (2026). *Order service case: illustrative assumptions (cases/order-service/assumptions.yaml)*.
5. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 3.8: Meeting the Order service's scenarios with tactics*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch03-quality-attribute-tactics.qmd
