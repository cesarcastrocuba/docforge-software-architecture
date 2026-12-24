---
title: "Low-Level Design: The Order Aggregate"
subtitle: "Detailed design of the Ordering module's aggregate, use cases and saga hooks"
doc_type: lld
system: "Order service"
component: "Ordering module: Order aggregate"
version: "1.2.0"
status: "approved"
owner: "Ordering team"
requirements: "data/requirements.csv"
language: en
date: "2025-01-20"
diagram_style: outline
document_control:
  version: "1.2.0"
  status: "Approved"
  owner: "Ordering team"
  reviewers:
    - "Ordering team's software architect"
    - "Domain expert, order operations"
    - "Payment module owner"
  approvers:
    - "Ordering team's software architect"
  history:
    - version: "1.0.0"
      date: "2024-06-26"
      author: "Ordering team"
      changes: "First version after the design-level event-storming session"
    - version: "1.1.0"
      date: "2024-07-09"
      author: "Ordering team"
      changes: "Concurrency handling and aggregate size from the load test before release; cancellation while a payment is in progress; order number; alternatives on record"
    - version: "1.2.0"
      date: "2025-01-20"
      author: "Ordering team"
      changes: "After the first six months: business time for cancellation; provider codes that had reached the order logic moved behind the anti-corruption layer"
---

# Introduction {#sec-introduction}

This document designs the `Order` aggregate at the heart of the Ordering module: its parts, its rules, its states, how it is loaded and saved, and how the saga drives it. It is written for the developers who change the aggregate and for the reviewers of those changes. The SAD keeps the module's place in the core and the saga's coordination; this document keeps what happens inside one order.

<!-- standards -->

## Purpose {#sec-purpose}

In the year before the rebuild, eleven incidents were caused by the old system updating order status from several code paths, each with its own idea of a valid transition; in the first six months of this design no invariant violation reached production [@order-handbook-9-7]. The design gives every rule one home. It decides which objects form the aggregate, which invariants it enforces in one transaction, which rules are eventual, how concurrent commands are resolved, and how each rule is tested without infrastructure.

## Scope {#sec-scope}

The design covers the `Order` aggregate root and the objects inside it, the use cases of the Ordering module that change it (`PlaceOrder`, `ConfirmPayment`, `RejectOrder`, `CancelOrder`, `RecordShipment`), the `OrderRepository` port and its SQL adapter, and the domain events the aggregate records. It does not cover the HTTP adapter, the saga orchestrator's coordination (decision record 0002, kept with the SAD) or the Payment module's provider adapter, beyond the results that adapter returns.

## References {#sec-references}

- Order Service Architecture Document, version 1.2.0: building block view level 2, order states, consistency and idempotency concepts.
- The decision records on the modular monolith (0001) and the orchestrated saga (0002), kept with the SAD.
- Handbook Section 9.7, the worked example this design is derived from [@order-handbook-9-7], and Section 15.7 for the saga steps [@order-handbook-15-7].

# Design Stakeholders and Concerns {#sec-stakeholders}

| Stakeholder | Concern | View that answers it |
| :--- | :--- | :--- |
| Ordering developers | Where a rule goes; how to add a transition without breaking another | @sec-logical_structure, @sec-state_dynamics |
| Domain expert, order operations | That the rules in code are the business's rules, in the business's words | @sec-algorithms, @sec-traceability |
| Payment module owner | Which payment results Ordering understands; idempotency per attempt | @sec-interfaces, @sec-error_handling |
| Operations engineer | What happens when two commands race on one order | @sec-interaction, @sec-resources |
| Reviewers | That every invariant has a test that runs without a database | @sec-test_approach |

# Context {#sec-context}

The aggregate is called only by the Ordering module's use cases. The use cases are called by the HTTP adapter (place, cancel, read), by the message adapter through the inbox (saga replies) and by the reconciliation job (resolved payment outcomes). The aggregate does not know any of them, the database, the broker or the provider; it receives commands as method calls and returns domain events.

| Neighbour | Input to the component | Output from the component | Protocol |
| :--- | :--- | :--- | :--- |
| HTTP adapter | `PlaceOrder`, `CancelOrder` commands with the caller's identity | Order resource and status | In-process call to the use case |
| Message adapter (inbox) | `StockReserved`, `StockUnavailable`, `PaymentAuthorized`, `PaymentFailed`, `ShipmentDispatched` | None; the use case's result is a saved order | In-process call after inbox de-duplication |
| Cart and Pricing | Final quote through `Cart.checkout()` | None | Published module interface |
| `OrderRepository` | Stored order with its version | Order to save, events to write to the outbox | Port |
| Saga orchestrator | Reads the order's state to choose its next step | Commands to Inventory and Payment | In-process, same module |

# Composition {#sec-composition}

@fig-lld-composition opens the Ordering module around the aggregate. The application layer holds the use cases; the domain layer holds the aggregate, its value objects and the repository port; adapters implement the port.

```diagram
type: c4-component
id: fig-lld-composition
title: "Ordering module around the Order aggregate"
orientation: landscape
legend: auto
alt: "Use cases in the application layer load an Order through the repository port, call one behaviour and save it. The Order aggregate holds order lines and payment attempts and records domain events. The SQL repository adapter implements the port and writes the order, its version and outbox rows in one transaction. The saga orchestrator reads the order's state and sends commands."
boundaries:
  - {id: ordering, label: "Ordering module", kind: container, contains: [usecases, saga, order, attempts, port, adapter]}
elements:
  - {id: usecases, kind: component, label: "Use cases", technology: "Application layer", description: "One command, one order, one transaction", at: [0, 0]}
  - {id: saga, kind: component, label: "Saga orchestrator", technology: "Application layer", description: "Chooses the next step", at: [1, 0]}
  - {id: order, kind: component, label: "Order", technology: "Aggregate root", description: "State machine and five invariants", at: [0, 1]}
  - {id: attempts, kind: component, label: "PaymentAttempt, OrderLine", technology: "Entity, value objects", description: "Parts of the order", at: [1, 1]}
  - {id: port, kind: component, label: "OrderRepository", technology: "Port", description: "Load and save whole orders", at: [0, 2]}
  - {id: adapter, kind: component, label: "SQL repository", technology: "Driven adapter", description: "Version check and outbox", at: [1, 2]}
  - {id: db, kind: database, external: true, label: "ordering schema", technology: "Relational", description: "Orders, outbox, saga state", at: [1, 3]}
relations:
  - {from: usecases, to: order, label: "Invokes behaviour"}
  - {from: saga, to: usecases, label: "Issues commands"}
  - {from: order, to: attempts, label: "Contains"}
  - {from: usecases, to: port, label: "Load, save"}
  - {from: adapter, to: port, label: "Implements"}
  - {from: adapter, to: db, label: "One transaction", technology: "SQL"}
```

# Logical Structure {#sec-logical_structure}

The tactical model was found in a design-level event-storming session and reviewed with the domain expert for names and rules [@order-handbook-9-7].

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

# Interfaces {#sec-interfaces}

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

The aggregate knows four reasons for a failed attempt and no provider code. The provider returns more than forty decline codes; some had begun to appear in the order logic in the first months, and were moved behind the anti-corruption layer of the Payment context [@order-handbook-9-6-4]. Each reason carries a rule for what may follow [@order-assumptions]:

| Reason | What the aggregate allows next | What the customer reads |
| :--- | :--- | :--- |
| Insufficient funds | `reject(PAYMENT_DECLINED)` | The bank did not approve the payment; place the order again with another method |
| Card problem | `reject(PAYMENT_DECLINED)` | The card could not be used; check its details or choose another |
| Suspected fraud | `reject(PAYMENT_DECLINED)` | The same wording as insufficient funds, so that a tester of stolen cards learns nothing |
| Technical failure, including an attempt the provider never received | One new attempt by the saga; then ten minutes for a retry by the customer; then `reject(PAYMENT_NOT_COMPLETED)` | We could not reach your bank; try again |

# Information {#sec-information}

| Entity | Attributes | Relations | Persistence |
| :--- | :--- | :--- | :--- |
| Order | `order_id` (opaque, time-ordered), `order_number` (customer-facing, unique), `customer_ref`, `market`, `state`, `total` (`Money`), `accepted_at`, `cancellation_requested_at`, `shipped_at`, `tracking_number`, `version` | Has 1..n lines and 0..n payment attempts | `ordering.orders`, one row per order |
| OrderLine | `sku`, `quantity`, `unit_price` (`Money`), `line_total` | Part of one order; immutable after acceptance | `ordering.order_lines` |
| PaymentAttempt | `payment_attempt_id`, `amount`, `outcome`, `started_at`, `resolved_at` | Part of one order | `ordering.payment_attempts` |
| Outbox row | `event_id`, `aggregate_id`, `type`, `payload`, `occurred_at` | Written with the order's change | `ordering.outbox` |
| Sellable count | `sku`, `units` | Not part of the aggregate; lowered by a conditional update in the placement transaction | `ordering.sellable_stock` |
| Order-number counter | `month`, `last_number` | Not part of the aggregate; one row per month, raised in the placement transaction | `ordering.order_number_counter` |
| Saga state | `order_id`, `step`, `deadline`, `attempts` | One per order | `ordering.saga_state` |

An order has two identifiers with different readers. `order_id` is generated by the application before the insert and goes into links, the API, events and partner systems. `order_number`, such as `HL-2501-0941207`, is what the customer reads in an e-mail and quotes to the contact centre. It comes from the counter, because finance's reports expect a series without gaps [@order-assumptions]. The repository assigns it while saving a new order; the aggregate never changes it.

The customer's e-mail address is not part of the order; the order holds a customer reference, and the events carry the reference too [@order-handbook-3-8]. Amounts are integers in minor units with an ISO 4217 currency, so no rounding happens inside the aggregate.

# Interaction {#sec-interaction}

@fig-lld-interaction shows `ConfirmPayment` racing a customer cancellation, the case the load test exposed. Both use cases load version 7, in which the order is `PAYMENT_PENDING`. The version check makes the second save fail; that use case reloads the order and re-runs its command, and the rules decide on the new state [@order-handbook-9-7].

```diagram
type: sequence
id: fig-lld-interaction
title: "ConfirmPayment racing a cancellation"
alt: "The confirm use case and the cancel use case both load version 7 of the order, which is PAYMENT_PENDING. Confirm saves first and the order becomes CONFIRMED at version 8. Cancel tries to save its cancellation request on version 7 and gets a version conflict. It reloads version 8 and re-runs; because the order is confirmed and not shipped, it saves CANCELLED as version 9 and the saga requests a void."
participants:
  - {id: confirm, kind: container, label: "ConfirmPayment"}
  - {id: cancel, kind: container, label: "CancelOrder"}
  - {id: repo, kind: container, label: "OrderRepository"}
messages:
  - {from: confirm, to: repo, label: "get: PAYMENT_PENDING, version 7"}
  - {from: cancel, to: repo, label: "get: PAYMENT_PENDING, version 7"}
  - {from: confirm, to: repo, label: "save CONFIRMED (version 8)"}
  - {from: cancel, to: repo, label: "save request, expects version 7"}
  - {from: repo, to: cancel, label: "VersionConflict: no row updated", kind: reply}
  - {from: cancel, to: repo, label: "get: CONFIRMED, version 8"}
  - {from: cancel, to: repo, label: "save CANCELLED (version 9)"}
```

If the cancellation saves first, version 8 is still `PAYMENT_PENDING` with a request recorded. `ConfirmPayment` then fails its save, reloads, records the authorization and finds the request, so it saves `CANCELLED` as version 9. The customer gets the same result in both orders: a cancelled order and one void. Before this rule existed, a cancellation that arrived a moment too early was refused and the same cancellation a moment later was accepted, which customer service could not explain to anyone [@order-assumptions].

In the load test, the conflict rate stayed below one in ten thousand commands, which the team recorded as evidence that the aggregate is small enough [@order-handbook-9-7]. The use case retries a conflict once; a second conflict is returned to the caller as a retryable error.

# State Dynamics {#sec-state_dynamics}

The state machine was written before the code, because every consumer and every screen depends on it [@order-handbook-9-7]. Each transition is a method that checks the invariants. Five transitions record a domain event: acceptance, confirmation, rejection, cancellation and the request to cancel. The first four are published, once per order at most for each. The start of a payment and the recording of its outcome change the order and are saved with the saga's state, but they record no event, because only the saga acts on them.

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

A cancellation requested after shipment is refused; the customer uses the returns process of Customer Care, outside this aggregate [@order-handbook-9-7]. When a request made before shipment is processed after it, the order is cancelled and refunded, and Customer Care receives the parcel back as a return [@order-assumptions].

# Algorithms {#sec-algorithms}

**Five invariants, checked in one transaction** [@order-handbook-9-7]:

1. An order's lines cannot change after acceptance.
2. Only one payment attempt may be in progress.
3. The sum of successful authorizations equals the order total before confirmation.
4. A confirmed order may be cancelled only before shipment.
5. A rejected order cannot be confirmed.

**Three eventual rules, run after commit through the outbox:** loyalty points, stock reservation release and customer notification. They are handlers of domain events and may run seconds later; none of them can make an order invalid.

**Idempotent outcome.** `recordPaymentOutcome` compares the incoming outcome with the one recorded on the attempt. The same outcome again is a no-operation that records no event; a different final outcome for a resolved attempt is a `ConflictingOutcome` error and an alert, because it means the provider and the platform disagree.

**Business time for cancellation.** A delayed cancellation exposed a rule written against processing time. The rule now compares the time the customer asked, carried by `OrderCancellationRequested` as `requestedAt`, with the shipment time, so a request made before dispatch is honoured even when it is processed after [@order-handbook-9-7]. The HTTP adapter sets `requestedAt` when the request arrives; a client cannot choose it.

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

# Resources {#sec-resources}

The aggregate was measured under the load test at campaign level to confirm the boundary [@order-handbook-9-7].

| Resource | Limit | Capacity | Concurrency |
| :--- | :--- | :--- | :--- |
| Order size | No hard limit on lines | Typical order: three lines, one attempt; largest observed: 140 lines; load and save under 5 ms in both cases | One version per order |
| Changes per order | Four or five over its life, mostly by its own saga | 500 placements per second at peak | Optimistic locking; conflicts below 1 in 10,000 commands |
| Payment attempts per order | Boundary revisited above about fifty | One attempt typical | One attempt in progress at a time (invariant 2) |
| Use case transaction | One order, its outbox rows and saga state | Short: no remote call inside it | Database transaction |
| Order-number counter | One row, held from the number's assignment to the commit | The load test before release passed at 500 placements per second [@order-handbook-9-7] | Placements take turns. The number is assigned last, after the stock rows, so the row is held as briefly as possible. The sale of January 2025 slowed down at this same rate; its cause is still being looked for |

# Error Handling {#sec-error_handling}

| Failure | Detection | Response | Log |
| :--- | :--- | :--- | :--- |
| Command breaks an invariant | Method guard in the aggregate | Domain error returned; nothing saved | Warning with order identifier and rule name |
| Illegal transition | State machine guard | `IllegalTransition`; message acknowledged as handled | Warning; counter per transition |
| Duplicate payment outcome | Recorded outcome equals incoming | No-operation; no event | Debug |
| Conflicting payment outcome | Recorded final outcome differs | `ConflictingOutcome`; message to dead letter; alert | Error with both outcomes and attempt identifier |
| Version conflict | `save` updates zero rows | Reload once and re-run; then retryable error | Info; conflict counter |
| Unknown order or attempt | Repository or aggregate lookup | `NotFound` or `UnknownAttempt`; message to dead letter | Error |

# Configuration {#sec-configuration}

| Parameter | Default | Environments | Effect |
| :--- | :--- | :--- | :--- |
| `ordering.conflict.retries` | 1 | All | How many times a use case reloads and re-runs after a version conflict |
| `ordering.attempts.review_threshold` | 50 | All | Number of attempts on one order that raises a review alert (boundary revisit trigger) |
| `ordering.quote.max_age` | 15 minutes | All; shorter in tests | How old a cart's quote may be at checkout before `QuoteExpired` [@order-assumptions] |
| `ordering.payment.retry_window` | 10 minutes | All; shorter in tests | How long an order without a payment in progress waits for the customer to try again; below the fifteen-minute saga alert [@order-assumptions] |
| `ordering.inbox.retention` | 14 days | All | Inbox retention, twice the broker's redelivery window [@order-assumptions] |

Each value lives in named configuration that links to this document, so a change is reviewed against the rule it serves [@order-handbook-3-8].

# Test Approach {#sec-test_approach}

| Level | What it covers | Tool | Exit criterion |
| :--- | :--- | :--- | :--- |
| Unit | The five invariants, every transition of the state table, idempotent outcomes | Unit test framework with a controllable clock; no database | Every row of @sec-state_dynamics has a test; suite under one second [@order-handbook-9-7] |
| Property | Random sequences of commands never produce an invalid order | Property-based testing on the aggregate | 10,000 generated sequences per build without a failure |
| Integration | Order, lines, attempts and outbox rows saved in one transaction; version conflict | Real database in a container | After a crash between commit and publication, or between publication and the relay's stored position, the event has been published at least once, always with the same `event_id`, and a consumer with an inbox shows one effect |
| Contract | Payment's results and four failure reasons; the repository adapter against its in-memory fake | Contract suite run against both | Same results from fake and real adapter |
| Load | Conflict rate and save latency under campaign load | Load test of the core | Conflicts below 1 in 10,000; save under 5 ms at p99 |

The state diagram in the developer documentation is generated from the code's transition table, so the description and the code cannot drift apart without a failing test [@order-handbook-9-7].

# Alternatives Considered {#sec-alternatives}

The aggregate boundary was the main decision, and two alternatives were recorded with it [@order-handbook-9-7].

| Alternative | Why it was attractive | Why it was rejected |
| :--- | :--- | :--- |
| A larger aggregate with the customer's open orders | A limit on unpaid orders could be enforced atomically | The limit is a soft rule that a query can check and correct afterwards; every order of a busy customer would contend for the same version |
| `PaymentAttempt` as an aggregate of its own | Payment could update attempts without loading the order | The invariant that authorizations sum to the order total binds attempts to the order and must be checked in one transaction |

The boundary is revisited if orders with more than about fifty payment attempts become common.

# Traceability {#sec-traceability}

Each requirement below is a rule of the aggregate, the design element that enforces it and the test that pins it.

<!-- lld-traceability -->
