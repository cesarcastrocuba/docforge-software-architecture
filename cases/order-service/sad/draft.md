# Order Service Architecture Document

*From prototype to reference design*

2024-10-18
<a id="sec-introduction_and_goals"></a>

# Introduction and Goals

The Order service owns the life of an order from checkout to the hand-off to fulfilment [1]. It is the core deployable unit of Harbourline Outfitters' rebuilt checkout: the Cart and Pricing, Ordering, Payment and Customer modules run in it, each with its own schema, while Catalogue is a separate service [2]. Harbourline and its figures beyond the handbook's are illustrative [3].

This document is for the ordering team, which builds and runs the service, for the teams that depend on it, and for the reviewers who approved its first release on 15 July 2024 and will clear it for the November campaign. It answers the questions the stakeholders asked when the team took over a working prototype with a one-slide description [4]: where new code belongs, how the service fails when its dependencies are slow, where card-related data and tokens flow, and how the team will know that the structure stays as designed. It does not specify the public Order API in detail, which is the interface specification of the Order API case, nor the platform the service runs on, which the solutions architecture examples describe.

The first version held four pages, because a full document four weeks before release would have been speculative, and decision records alone would not have answered the operations engineer's question about failure behaviour [4]. It has grown with what the team learned. A section is added when a named stakeholder asks a question the document cannot answer, and it links to the record or design that holds the detail.

This document follows [arc42 9.1](https://arc42.org), [C4 model](https://c4model.com) and ISO/IEC/IEEE 42010:2022 (viewpoints annex). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-requirements_overview"></a>

## Requirements Overview

The service has five functional requirements. What makes them hard is not the steps but the conditions they must hold under: a payment provider that slows down or does not answer, a broker that delivers twice, clients and partners that retry, and five times the ordinary load during campaigns.

| ID | Requirement | Source |
| :--- | :--- | :--- |
| F-1 | A customer, through a backend for frontend, or a logistics partner places an order and receives its identifier and status. | [5] |
| F-2 | For every accepted order, stock is reserved and then payment is authorized; the order becomes `CONFIRMED`, `REJECTED` or stays `PAYMENT_PENDING` until the outcome is known. | [1] |
| F-3 | A customer may cancel an order until it is shipped; the authorization is voided or the payment refunded. A request made while payment is in progress is recorded and applied when the outcome is known. | [6] [3] |
| F-4 | Subscribers receive `OrderAccepted`, `OrderConfirmed`, `OrderRejected` and `OrderCancelled` for every order. | [1] |
| F-5 | A customer sees their order history, including an order placed seconds ago. | [1] |

<a id="sec-quality_goals"></a>

## Quality Goals

The four characteristics below were ranked by the team with the product owner and the operations engineer, and each has a measure [7]. The ranking settles conflicts: when a cache for product prices promised better latency but could price an order with a stale promotion, integrity won and the cache was rejected [7].

| Rank | Quality goal | Scenario | Measure |
| :--- | :--- | :--- | :--- |
| 1 | Integrity | A duplicate authorization request arrives; a command would break an order rule | No duplicate charge per `payment_attempt_id`; no invariant violation reaches production |
| 2 | Availability | Payments does not respond for up to fifteen minutes at peak | Orders acknowledged and held in `PAYMENT_PENDING`; every pending order final within one hour of recovery, while no more than 300 new orders a second arrive ([How long the recovery takes](#sec-runtime_recovery)) |
| 3 | Performance | 500 order submissions per second, five times the busiest minute of an ordinary day | p99 acknowledgment within 2 seconds |
| 4 | Modifiability | A second payment provider is added | One adapter and its contract fixtures change; nothing in the domain or application packages |

The two rates are short peaks. An ordinary day brings about 82,000 orders, one a second on average, and reaches 100 a second only in the minute in which the daily offer opens. Campaigns add several such minutes at up to 500 a second [3]. The peaks size the acceptance path and the pools; the daily total sizes the storage.

Two further goals shape the design without competing with these. The core test suite runs without infrastructure in under one minute, and the service deploys daily with a rollback under ten minutes [1]. They set how fast a developer learns that a rule is broken and how fast a correction reaches customers during a campaign.

The characteristics are scoped. Integrity and availability apply to the order path; the order-history query tolerates a second of staleness, which is what justifies a separate read model ([Data ownership and read models](#sec-concept_data)) [4].

<a id="sec-stakeholders"></a>

## Stakeholders

| Role | Concern | Where this document answers it |
| :--- | :--- | :--- |
| Ordering team developers | Where a new feature, such as the partner channel, belongs; which rules the build enforces | [Building Block View](#sec-building_block_view), [Modules and dependency rules](#sec-concept_modules) |
| Product owner, ordering | What the customer sees while payment is pending; the partner channel's date | [Runtime View](#sec-runtime_view), [Architecture Decisions](#sec-architecture_decisions) |
| Operations engineer | How the service fails when Payments is slow; what to watch and what to do | [Failure behaviour](#sec-runtime_failures), [Observability](#sec-concept_observability) |
| Security engineering | Where tokens and card-related data flow; who authorizes access to an order | [Security](#sec-concept_security) |
| Payment module owner | One idempotent request per attempt; no provider codes in Ordering | [Idempotency](#sec-concept_idempotency), [Level 2: The core](#sec-building_blocks_level_2) |
| Catalogue team | What Ordering may ask of Cart and Pricing; what the core reads from Catalogue and how often | [Level 2: The core](#sec-building_blocks_level_2), [Technical Context](#sec-technical_context) |
| Head of engineering | A structure two teams of four can build in four weeks and keep | [Solution Strategy](#sec-solution_strategy), [Risks and Technical Debts](#sec-risks_and_technical_debt) |

<a id="sec-architecture_constraints"></a>

# Architecture Constraints

The constraints below were given, not chosen. Each one removes options, and the last column says which.

<a id="sec-constraints_technical"></a>

## Technical constraints

| Constraint | Background | Consequence for the design |
| :--- | :--- | :--- |
| Relational database skills | The teams know relational databases; the platform team runs them [2]. | One relational database server for the core, with a schema per module; no new store technology before the load test. |
| Container platform | A platform team operates the container platform [2]. | The service is packaged as containers; the platform's broker and observability stack are used as they are. |
| No distributed transactions | The provider cannot take part in one, and the old checkout's distributed transaction caused a forty-minute outage [8]. | Consistency across modules and services comes from a saga with compensations. |
| Provider limit | The provider allows 600 authorization calls per second per merchant [4]. | Peak authorizations of 500 per second leave 100 per second for retries and for working off a backlog; payment retries are budgeted and never blind. |
| At-least-once broker | The broker may deliver a message twice or late. | Every consumer keeps an inbox; nothing relies on the order of arrival across keys. |

<a id="sec-constraints_organisational"></a>

## Organisational constraints

| Constraint | Background | Consequence for the design |
| :--- | :--- | :--- |
| Two teams of four | The rebuild has an ordering team and a catalogue team [9]. | No more deployable units than the teams can run on call: the core is one unit, not eight services. |
| First release in four weeks | The team took over a prototype four weeks before release [4]. | A walking skeleton in week one; decisions that need data, such as the order store, wait behind a port with a deadline. |
| Partners within six months | Three logistics partners will send orders through a new channel [4]. | The partner channel is a driving adapter of the same use cases, not a second ordering path. |
| Payment owns provider contact | The provider's codes and contract belong to the Payment module. | Ordering sees an authorization or one of four failure reasons; the anti-corruption layer is in Payment [6]. |

<a id="sec-constraints_conventions"></a>

## Conventions

- Packages follow the hexagon: `domain`, `application`, `adapters` and `bootstrap` per module; the domain depends on nothing outside itself.
- Amounts are `Money` value objects with an integer amount in minor units and an ISO 4217 currency; no primitive amount crosses a port.
- Commands are imperatives (`PlaceOrder`, `AuthorizePayment`); events are past-tense business facts (`OrderAccepted`, `PaymentAuthorized`).
- Every request and message carries a correlation identifier and the trace context from the backend for frontend onwards [5].
- Each tactic parameter, such as a timeout or a breaker threshold, lives in named configuration that links to the record behind it [7].

<a id="sec-context_and_scope"></a>

# Context and Scope

The Order service is one system between the clients that place orders, the services it depends on and the subscribers that react to its events. Everything inside the boundary in [Figure 1](#fig-context) is in scope.

<a id="sec-business_context"></a>

## Business Context

[Figure 1](#fig-context) shows the Order service with its partners. Payment is a module inside the service at this stage, so the payment provider is a direct partner, reached through an ambassador [5].

<a id="fig-context"></a>

![Customers use the web and mobile storefronts, whose backends for frontend call the Order service; logistics partners place orders directly. The Order service reads prices from Catalogue, reserves stock in Inventory, authorizes payments with the payment provider and publishes events to Notification, Loyalty, Fulfilment and analytics.](draft_files/diagram-1.svg)

Figure 1. System Context diagram: Order service

| Partner | Inputs to the service | Outputs from the service | Owner of the relationship |
| :--- | :--- | :--- | :--- |
| Storefront backends | Place-order requests with an idempotency key and the customer's token; history queries | `202 Accepted` with the order resource; order status and history | Storefront team |
| Logistics partners | Place-order requests through the partner channel | The same responses as the storefront, with partner identifiers | Ordering team |
| Catalogue | Price-list changes as events | None | Catalogue team |
| Inventory service | `StockReserved`, `StockUnavailable`, `StockReleased`; `StockLevelChanged` for the sellable count | `ReserveStock`, `ReleaseStock` | Ordering team |
| Payment provider | Authorization outcomes; status answers by idempotency key | Authorizations, status queries, captures, voids and refunds | Payment module (ordering team) |
| Event subscribers | None | `OrderAccepted`, `OrderConfirmed`, `OrderRejected`, `OrderCancelled` | Ordering team |

The warehouse system's minute-by-minute poll of the prototype's `orders` table was retired with the first release; Fulfilment subscribes to `OrderConfirmed` instead. Finance no longer reads the table either: its monthly export runs from the reporting store, which the order events feed [10].

<a id="sec-technical_context"></a>

## Technical Context

| Channel | Protocol | Carries | Authentication | Specified in |
| :--- | :--- | :--- | :--- | :--- |
| Order API v1 | HTTPS, JSON, problem details for errors | Place, read, cancel orders; order history | Customer token added server-side by the backend for frontend; partner client credentials | Order API interface specification |
| Order events | Broker topic keyed by order identifier | Integration events with event-carried state | Service identity on the broker | Order API interface specification |
| Inventory commands | Broker queues | `ReserveStock`, `ReleaseStock` and their replies | Service identity on the broker | Inventory contract |
| Payment commands | Broker queues, inside the core | `AuthorizePayment`, `CapturePayment`, `VoidAuthorization`, `RefundPayment` | Service identity on the broker | Payment module contract |
| Saved payment methods, from their launch in October 2024 | HTTPS, JSON | Add, list and remove a customer's methods; lookup by support | Service identity of the backends for frontend and the support screen | Payment module contract; threat model of the Order API case |
| Provider callbacks | HTTPS, one dedicated endpoint | Late authorization outcomes; verification of saved methods | Signature, timestamp and a five-minute replay window | Provider contract |
| Price lists | Broker topic | Precomputed price lists at each promotion change | Service identity on the broker | Catalogue contract |
| Provider API | HTTPS through the payment ambassador | Authorize, query status, capture, void, refund | Client certificate held by the ambassador | Provider contract |

Pricing does not call Catalogue on the order path. It keeps the price list it received at the last promotion change, because a per-order call would have put Catalogue's availability on the acknowledgment path and a cache with a time-to-live could price an order with a stale promotion [7].

<a id="sec-solution_strategy"></a>

# Solution Strategy

The strategy follows from two observations about the old checkout and the prototype. Their failures under stress came from the slowest dependency sitting inside the customer's request, and their incorrect orders came from rules that had no single owner. Every approach below takes a dependency off the acknowledgment path or gives a rule one home, and a test protects each one.

| Quality goal | Approach | Decision | Where |
| :--- | :--- | :--- | :--- |
| Integrity | One `Order` aggregate enforces five invariants; one transaction changes one aggregate; `payment_attempt_id` is the provider's idempotency key; consumers keep inboxes | Low-level design; ADR-0002 | [Consistency and transactions](#sec-concept_consistency) |
| Availability | The order is acknowledged when durable; payment runs in an orchestrated saga with `PAYMENT_PENDING`, timeouts, a breaker and reconciliation | ADR-0002 | [Scenario 2: Provider timeout and reconciliation](#sec-runtime_timeout) |
| Performance | Stateless acceptance with short transactions; bounded pools sized from the capacity model; recommendations off the order path | ADR-0001 | [Scenario 1: Placing an order](#sec-runtime_order) |
| Modifiability | Ports owned by the domain, adapters per technology or provider, contract tests per port | ADR-0001 | [Level 2: The core](#sec-building_blocks_level_2) |

Four further choices shape the service:

- **A modular monolith first, with Catalogue apart.** Cart and Pricing, Ordering, Payment and Customer share one deployable unit and one database server, which keeps local transactions and lets two teams operate the system; Catalogue scales on its own because browsing load would otherwise force scaling the whole system (ADR-0001) [2].
- **Orchestration over choreography.** The workflow has compensations: a decline releases the stock, and a reservation lost after authorization voids the authorization. An orchestrator in Ordering keeps that logic in one place and answers "where is this order?" (ADR-0002).
- **Outbox and inbox everywhere.** A state change and its event commit in one transaction; a relay publishes them; every consumer records the message it processed in the same transaction as its effect [8].
- **Decisions deferred behind ports.** The order store's technology is hidden behind the repository port. The load test before release met the objective on the relational database; the team confirms or changes the store before the first partner goes live [4].

<a id="sec-building_block_view"></a>

# Building Block View

Level 1 shows the deployable units and stores and who owns each; level 2 opens the core, where the modules and their ports live. The aggregate inside Ordering is opened in the low-level design.

<a id="sec-building_blocks_level_1"></a>

## Whitebox Overall System (Level 1)

[Figure 2](#fig-containers) shows the containers. The API and the consumers are built from the same code but deployed separately, so that a backlog of messages cannot starve the API of threads or connections [8].

<a id="fig-containers"></a>

![The backends for frontend and partners call the Order API. The Order API and the order consumers are deployments of the core, which stores orders, outbox and saga state in the core database. A change data capture relay publishes the outbox to the broker; the consumers read replies and events from the broker. The payment ambassador carries provider calls. Catalogue is a separate service that publishes price lists.](draft_files/diagram-2.svg)

Figure 2. Container diagram: Order service

| Building block | Responsibility | Interfaces | Owner |
| :--- | :--- | :--- | :--- |
| Order API | Validates requests, authenticates the caller, runs `PlaceOrder`, `CancelOrder` and queries; returns `202 Accepted` with the order resource | Order API v1 in; SQL out | Ordering team |
| Order consumers | Run saga steps on replies and events through the inbox; update the order-history read model and the sellable count; apply price-list changes | Broker in; SQL and payment ambassador out | Ordering team; the price-list handler belongs to the catalogue team |
| Scheduled jobs | Reconciliation of pending payments every five minutes; clean-up of published outbox rows and expired inbox entries | SQL; payment ambassador | Ordering team |
| Core database | System of record for every module, each in its own schema; outbox, inbox and saga state beside the data they belong to | SQL | Ordering team; server run by the platform team |
| Outbox relay | Reads committed outbox rows from the database log and publishes them; records its position after publishing | Database log in; broker out | Ordering team |
| Event broker | Delivers events on topics and commands on queues, at least once; dead-letter channel per subscription | The platform's broker clients | Platform team |
| Payment ambassador | The only path to the provider: per-call timeout, one retry layer for idempotent calls, circuit breaker, client certificate | HTTP in; provider API out | Ordering team (Payment module) |
| Catalogue | Products, search and price lists; scaled separately | Its own API; price-list events | Catalogue team |

The scheduled jobs run as single instances with leader election and fencing tokens, so that two reconciliation runs never query the same pending order at once and a paused leader cannot write after it has been replaced [8].

<a id="sec-building_blocks_level_2"></a>

## Level 2: The core

[Figure 3](#fig-components) opens the core. Each module is a hexagon: driving adapters call use cases in its `application` package; use cases load and save aggregates through ports declared in its `domain` package; driven adapters implement those ports. Modules call each other only through their published interfaces, and Ordering's orchestrator is the only part of another module that addresses Payment. It does so with commands on the broker's queues although both modules run in one unit, because the payment steps must be ordered, visible and able to survive a restart; Payment could later move out without a change to the flow [10].

<a id="fig-components"></a>

![The HTTP adapter and the message adapter with its inbox call Ordering's use cases. Ordering holds the Order aggregate and the saga orchestrator; it asks Cart and Pricing for a final quote and Payment for authorizations through their interfaces. Ordering's repository adapter writes orders and outbox rows to the ordering schema. The message adapter also hands order events to the Customer module, whose own store adapter keeps the order history in the customer schema. Payment's provider adapter translates provider codes and calls the payment ambassador.](draft_files/diagram-3.svg)

Figure 3. Component diagram: The core: modules, ports and adapters

The figure leaves out the store adapters of Cart and Pricing and of Payment. Each has its own, with a database user that can read only its own schema. Customer never reads Ordering's tables: it builds the history from the order events.

| Module | Owns | Published interface | Schema | Team |
| :--- | :--- | :--- | :--- | :--- |
| Cart and Pricing | Carts, quotes, promotions, the tax rules of each market as plug-ins | `QuoteCart`, `CheckoutCart` (the factory that creates a valid `Order`) | `cart` | Catalogue |
| Ordering | The `Order` aggregate, its use cases, the order number, the sellable count and the saga orchestrator | `PlaceOrder`, `CancelOrder`, order queries | `ordering` | Ordering |
| Payment | The provider side of each attempt: references, codes, captures and refunds; the provider adapter; reconciliation; saved payment methods and their audit log | `AuthorizePayment`, `CapturePayment`, `VoidAuthorization`, `RefundPayment`, `QueryAttempt`; HTTP endpoints for saved methods and provider callbacks; events `PaymentAuthorized`, `PaymentFailed` | `payment` | Ordering |
| Customer | Profiles, addresses, consents and the order-history read model | `CustomerProfile`, `OrderHistory` | `customer` | Ordering |

A payment attempt appears in two modules on purpose. Ordering keeps its identifier, amount and result, because the rule that authorizations add up to the order total is checked there; Payment keeps everything that concerns the provider.

| Port | Declared by | Implemented by | Fake for tests |
| :--- | :--- | :--- | :--- |
| `OrderRepository` | Ordering | SQL adapter, version check, outbox row in the same transaction | In-memory repository verified by the same contract tests |
| `PaymentProvider` | Payment | Provider adapter behind the ambassador | Scripted provider with timeouts and declines on demand |
| `InventoryReservation` | Ordering | Command adapter on the broker | In-memory reservations |
| `PriceList` | Cart and Pricing | Store of the last price list received | Fixed price lists per test |
| `Clock` | Every module | System clock | Controllable clock |

The configurator in `bootstrap` is the only place that knows which adapter implements which port. It wires real adapters in production and fakes in the core test suite, which is why the suite needs no database, broker or provider and runs in under a minute [1].

Tax rules use a microkernel inside Pricing: the core computes a quote and calls the tax plug-in of the order's market through one interface.

<a id="sec-runtime_view"></a>

# Runtime View

Five scenarios matter most: the order that is paid, the payment whose outcome is unknown, the reservation lost after authorization, the broker that is down and the message that cannot be processed. Each has a test that pins its behaviour [1].

<a id="sec-runtime_order"></a>

## Scenario 1: Placing an order

[Figure 4](#fig-swimlane) follows one order through the layers of the design; the numbers match the handbook's end-to-end path, where every step names the decision that governs it [5].

<a id="fig-swimlane"></a>

![The client submits the order; the backend for frontend adds the token and an idempotency key; the use case creates the order and saves it with its outbox row within a 3-second deadline; the client receives 202 Accepted. The saga reserves stock and authorizes payment. When the outcome is known the order is confirmed; when it is not, a status query for the same attempt is repeated until it is.](draft_files/diagram-4.svg)

Figure 4. Swimlane diagram: One order through the layers

1. The customer presses *Place order*; the client's state machine moves to `submitting` and disables the button.
2. The web backend for frontend adds the customer's token server-side and calls `POST /v1/orders` with a fresh `Idempotency-Key`.
3. The HTTP adapter validates the request's shape and the token, maps it to a `PlaceOrder` command and sets a 3-second deadline that every downstream call inherits [5].
4. `PlaceOrder` checks that the caller may order for this customer, asks Cart and Pricing for a final quote and creates the `Order` in `ACCEPTED` through `Cart.checkout()`.
5. In one transaction the repository takes the ordered units from the sellable count, takes the next order number, saves the order and writes an `OrderAccepted` row to the outbox. If the count is too low, nothing is saved and the API answers `409` with the affected lines. A repeated idempotency key returns the stored response instead.
6. The API returns `202 Accepted` with the order resource in `ACCEPTED`; the client shows "We are confirming your payment". This is the acknowledgment; its latency is the API, one quote from memory and one short transaction.
7. The relay publishes `OrderAccepted`; the orchestrator sends `ReserveStock` and, on `StockReserved`, moves the order to `PAYMENT_PENDING` and asks Payment to authorize with a new `payment_attempt_id`.
8. Payment calls the provider through the ambassador with a 1.5-second timeout [7]. A known outcome is recorded with the attempt; an unknown one is queried (scenario 2).
9. On `PaymentAuthorized`, the inbox discards duplicates and `ConfirmPayment` moves the order to `CONFIRMED`, the pivot of the saga; `OrderConfirmed` is published and Notification, Loyalty and Fulfilment react on their own [5]. The saga then sends `CapturePayment`. When authorizations are waiting, Payment sends them to the provider first and captures with what is left of the provider's limit; an authorization stays valid for days, so a late capture harms nobody [3].

[Figure 5](#fig-sequence) shows who waits for whom: the backend for frontend waits only for the first reply and then polls, while the provider call happens between the consumers and the provider. The stock reservation, which comes before the authorization, is left out of the figure.

<a id="fig-sequence"></a>

![The backend for frontend sends POST orders to the Order API, which commits the order with its outbox row and replies 202 Accepted. The relay publishes OrderAccepted; after the stock reservation, which the figure leaves out, the consumers authorize with the provider through the payment ambassador; on AUTHORIZED the order is confirmed. The backend for frontend polls the order resource and reads CONFIRMED.](draft_files/diagram-5.svg)

Figure 5. Sequence diagram: Order placement and payment

<a id="sec-runtime_timeout"></a>

## Scenario 2: Provider timeout and reconciliation

A timeout is not a decline. When the provider does not answer within 1.5 seconds, the attempt's outcome is unknown and the order stays in `PAYMENT_PENDING` [8]. Nothing retries the authorization with a new identifier while the outcome is unknown. The reconciliation job asks the provider, every five minutes, for the status of each unknown attempt by its `payment_attempt_id`, and a nightly comparison with the settlement file catches anything the status query missed [9].

<a id="fig-timeout"></a>

![The consumers ask the ambassador to authorize; the provider does not answer within the timeout; the attempt is recorded as unknown and the order stays PAYMENT_PENDING. Later the reconciliation job asks the provider for the status of the same attempt, receives AUTHORIZED and confirms the order without a second charge.](draft_files/diagram-6.svg)

Figure 6. Sequence diagram: Provider timeout and reconciliation

The first run of the nightly fault-injection test, before the November campaign, failed here: a retry inside the reconciliation job generated a new attempt identifier instead of reusing the stored one, which could have charged twice. The defect was fixed and the test kept as a regression guard [7].

<a id="sec-runtime_recovery"></a>

### How long the recovery takes

While the breaker is open, authorizations wait in Payment's queue. They were never sent, so they do not count as failed attempts and the ten-minute retry time described below does not start for them. When the provider answers again, the queue is worked off at whatever its limit of 600 calls per second leaves after new orders. Captures wait until the backlog is gone. The worst case is fifteen silent minutes at the campaign peak, which leaves 500 × 900 = 450,000 orders waiting.

<a id="tbl-recovery"></a>**Table 12.** Working off 450,000 orders within the provider's limit

| New orders per second after recovery | Calls left for the backlog | Time until the last waiting order is final |
| :--- | ---: | ---: |
| 500, the peak goes on | 100 per second | 75 minutes: the target is missed |
| 475 | 125 per second | 60 minutes, with no room for a retry |
| 300, the rate planned for after the opening minutes [3] | 300 per second | 25 minutes; 31 if one call in ten has to be repeated |

The one-hour target therefore holds only when the peak has passed, and the scenario says so. If a campaign is planned to stay above 300 orders a second for longer, a higher quota from the provider becomes a condition of the campaign (risk R-1). A customer whose order waits can still cancel it.

<a id="sec-runtime_known_failure"></a>

### After a known failure

What follows a known failure depends on its reason. Insufficient funds, a card problem and suspected fraud end the order: it becomes `REJECTED`, the stock is released, and a customer who wants to try another card places a new order. A technical failure, which includes an attempt the provider says it never received, says nothing about the customer's card. The saga then starts one new attempt with a new identifier. If that fails in the same way, the order stays in `PAYMENT_PENDING` for ten minutes, in which the customer can try again with the same or another method, and is rejected after that [3].

<a id="sec-runtime_inventory"></a>

## Scenario 3: Inventory fails after authorization

Stock is checked twice, for different reasons. The sellable count in the `ordering` schema refuses an order for an item that is known to be sold out, before the customer gets an acknowledgment. It is a copy fed by Inventory's `StockLevelChanged` events, so it can be out of date for a moment. The reservation in Inventory is the authority: if it fails, the order is rejected although it had been acknowledged, and nothing is charged [3]. A rejected or cancelled order gives its units back to the count.

A reservation can also expire or be withdrawn while payment is being authorized. When Inventory reports that the stock is no longer held after the payment was authorized, the saga does not confirm the order. It sends `VoidAuthorization`, moves the order to `REJECTED` with the reason "out of stock" and publishes `OrderRejected`; Notification tells the customer why [8]. The void is a new business action recorded on the attempt, not a rollback, and it is idempotent by the same `payment_attempt_id`.

<a id="sec-runtime_broker"></a>

## Scenario 4: Broker outage

The broker is unavailable for an hour during the day. Orders are still accepted and acknowledged, because the order and its event commit together and the acknowledgment does not touch the broker [1]. The relay cannot publish; the outbox lag rises and its alert fires at thirty seconds [8]. Saga instances wait in their current state, which is durable in the `ordering` schema; the alert on saga instances older than fifteen minutes fires and the on-call engineer follows the broker runbook. When the broker returns, the relay drains the outbox in commit order. A relay that crashed after publishing a row and before recording its position publishes that row again, and every consumer's inbox discards the duplicate.

<a id="sec-runtime_poison"></a>

## Scenario 5: A message that cannot be processed

A consumer fails on a message, for instance an event with a field it cannot parse. The broker redelivers it with backoff; after five attempts it reaches the dead-letter channel of that subscription and the on-call engineer is alerted with the runbook for inspection and replay [1]. Other messages keep flowing, because one message's failure does not block its subscription. Dead-letter review is owned by the ordering team, with a target of handling each message within one working day [8].

<a id="sec-runtime_failures"></a>

## Failure behaviour

| Failure | Behaviour | Detected by | Test |
| :--- | :--- | :--- | :--- |
| Provider slow or silent | Calls time out at 1.5 s; the breaker opens when half of at least twenty calls in ten seconds fail and probes again after thirty seconds; orders wait in `PAYMENT_PENDING` [7] and are worked off within the provider's limit ([Table 12](#tbl-recovery)) | Breaker state; pending count | Nightly fault injection: Payments errors for fifteen minutes |
| Provider charged, answer lost | Status query finds the authorization; order confirmed; no second charge | Reconciliation result log | Fault injection: drop the response after the charge |
| Inventory fails after authorization | Authorization voided; order rejected; customer told why | Compensation counter | Saga fault-injection suite |
| Broker unavailable | Orders acknowledged; outbox grows and drains on return | Outbox lag alert at 30 s | Outbox drain test: broker stopped until 360,000 rows wait, an hour at the rate of an ordinary day's busiest minute (QS-4) |
| Item sold out between the count and the reservation | Order rejected with `OUT_OF_STOCK` before any charge; customer told | Rejections after acceptance, by reason | Count set above the real stock in the saga suite |
| Relay crash after publish | Row published again; inboxes discard it | Duplicate-suppression counter | Kill the relay between publish and position |
| Message delivered twice or out of order | Inbox makes the second a no-operation; the aggregate rejects an impossible transition | Inbox hit counter | Shared fixture delivers every message twice |
| Poison message | Dead-letter channel after five attempts; alert with runbook | Dead-letter alert | Malformed message injected per subscription |
| Version conflict on an order | One command fails, the use case reloads and re-runs it; the rules decide | Conflict rate, below 1 in 10,000 commands [6] | Concurrent callback and cancellation in the load test |
| Loyalty or Recommendations down | Optional calls fall back; checkout unaffected | Breaker state | Dependency disabled during the load test |

<a id="sec-deployment_view"></a>

# Deployment View

The handbook names no products. This section places the design on Kubernetes as one illustration [3]; another container platform would keep the same units and rules.

<a id="sec-infrastructure_level_1"></a>

## Infrastructure Level 1

[Figure 7](#fig-deployment) shows the workloads of the core in their namespace. The API, the consumers and the jobs are separate workloads built from one image, so each can be scaled, limited and restarted on its own.

<a id="fig-deployment"></a>

![An ingress routes HTTPS to the Order API deployment, scaled by a horizontal pod autoscaler. The order consumers deployment, with the payment ambassador beside it, and the reconciliation cron job run in the same namespace and read credentials from secrets. All of them use the core database; the relay reads the database log and publishes to the broker, which delivers to the consumers; the consumers call the payment provider.](draft_files/diagram-7.svg)

Figure 7. Deployment diagram: Order service on Kubernetes (illustration)

| Building block | Runs as | Scaling and limits |
| :--- | :--- | :--- |
| Order API | Deployment spread across zones; 4 to 12 replicas [3] | Horizontal on requests per second; database pool of 5 connections per replica [3] |
| Order consumers | Deployment with the payment ambassador as a sidecar | Horizontal on queue age; 4 to 12 replicas with a pool of 3 connections each, separate from the API's [3] |
| Reconciliation and clean-up | Scheduled jobs with leader election and fencing | One active instance |
| Outbox relay | Change data capture connector run by the platform team | One active reader of the log |
| Core database | Managed relational database with a synchronous standby in another zone | Vertical; read model and transactional data in separate schemas and pools |

<a id="sec-infrastructure_level_2"></a>

## Infrastructure Level 2

The database pools are set from the capacity model. A placement needs about 25 milliseconds of database time [11], so 500 placements per second keep about 12.5 connections busy on average. Four API replicas with five connections each provide 20. With both deployments at their maximum of 12 replicas, the pools use 60 and 36 connections, which leaves 54 of the server's limit of 150 for the relay, the jobs and maintenance [3]. The load test at five times normal load had exposed a pool sized for the old peak; since then the pool size is part of the deployment review [7]. The API's and the consumers' pools are split, so that a message backlog cannot take the connections that order acceptance needs [8].

The ordering database has a recovery point of 5 minutes and a recovery time of 1 hour, and the restore is rehearsed every quarter [9]. A zone failure is handled by the standby; a region failure is outside this document.

| Environment | Purpose | Differences from production |
| :--- | :--- | :--- |
| Developer machine | Core suite with fakes; module rules | No infrastructure at all |
| Integration | Adapter tests against a real database and broker in containers | Single instance of each |
| Pre-production | Contract, fault-injection and load tests | Production sizing; provider simulator with configurable latency, errors, lost answers and call limit |
| Production | Live traffic | Real provider; zone-redundant database |

<a id="sec-cross_cutting_concepts"></a>

# Cross-cutting Concepts

The concepts below apply to every module. Each entry names the mechanism and the test that keeps it.

<a id="sec-concept_modules"></a>

## Modules and dependency rules

Each module has a published interface package; everything else is internal. The rules below are architecture tests that fail the build [2]:

| Rule | Checked by | Since |
| :--- | :--- | :--- |
| `domain` depends on nothing outside its module's `domain` | Package dependency test | First release |
| A module references another module only through its published interface | Module matrix test | First release |
| No query joins tables from two schemas; each module's database user can read only its own schema | Schema grant test in the integration build | First release for new code; October 2024 for all code |
| Among the modules, only Ordering's orchestrator calls Payment | Module matrix test | First release |
| Every published event matches its registered schema | Contract test | First release |

The prototype did not meet these rules. When the team moved its code into module folders, the tests found 117 violations; they went on an allow-list that could only shrink, and about a tenth of each iteration was spent on it. The `orders` and `payments` tables moved into separate schemas in the third month, once the last join between them had been replaced by a query through Ordering's interface [10].

The build also flags pull requests that add a dependency, a schema migration or a change to the API specification, and routes them to a second reviewer [4].

<a id="sec-concept_order_states"></a>

## Order states

| State | Meaning | Next states |
| :--- | :--- | :--- |
| `ACCEPTED` | Durable and acknowledged; stock not yet reserved | `PAYMENT_PENDING`, `REJECTED`, `CANCELLED` |
| `PAYMENT_PENDING` | Stock reserved; authorization requested, its outcome unknown or a new attempt possible | `CONFIRMED`, `REJECTED`, `CANCELLED` (at once when no attempt is in progress; otherwise when the attempt is authorized or fails for a technical reason) |
| `CONFIRMED` | Payment authorized; the pivot of the saga | `CANCELLED` (requested before shipment) |
| `REJECTED` | Stock unavailable or payment failed; the customer pays nothing | (terminal) |
| `CANCELLED` | Cancelled before shipment; any authorization voided or payment refunded | (terminal) |

The states are the handbook's reference set [9]. Each transition is a method on the aggregate that checks the invariants. Acceptance, confirmation, rejection and cancellation are published as events; the start of a payment is not, because no subscriber acts on it. The low-level design gives the full table.

<a id="sec-concept_consistency"></a>

## Consistency and transactions

One transaction changes one aggregate. A use case loads one `Order`, invokes one behaviour and saves it with a version check; other aggregates are referenced by identity and changed by their own use cases after the event arrives. Placement makes one documented exception: it also lowers the sellable count of each line with a single conditional statement that succeeds only if enough units remain. Checking first and updating later would let two customers buy the last unit. The transaction also takes the next order number from a counter row in the `ordering` schema and holds that row until it commits, so that a placement that fails leaves no gap in the series. The number is taken after the stock, as the last lock of the transaction. The outbox row is written in the same transaction as the change, so an order exists if and only if its event will be published [8]. Saga state is a row per order in the `ordering` schema, written in the same transaction as the step it records, so a restarted consumer resumes every saga where it stopped.

<a id="sec-concept_idempotency"></a>

## Idempotency

Three mechanisms make every repetition harmless:

- **Requests.** Every `POST` requires an `Idempotency-Key`. A repeated key with the same body returns the stored response; a repeated key with a different body is rejected as a conflict.
- **Payment attempts.** `payment_attempt_id` is created once per attempt, stored on the attempt and sent to the provider as its idempotency key. A retried callback with the same identifier finds the attempt completed and changes nothing [6].
- **Messages.** Every consumer records the message identifier in its inbox in the same transaction as its effect, and keeps entries for 14 days, twice the broker's redelivery window [3].

<a id="sec-concept_errors"></a>

## Timeouts, retries and breakers

| Mechanism | Value | Why this value |
| :--- | :--- | :--- |
| Request deadline | 3 seconds, propagated to every call | The acknowledgment objective with margin [9] |
| Provider call timeout | 1.5 seconds | Above the provider's measured p99 of 0.9 seconds, well inside the deadline [7] |
| Circuit breaker | Opens when half of at least twenty calls in ten seconds fail; probes after thirty seconds | Stops queueing calls to a provider that is already failing [7] |
| Retries | One layer only, in the ambassador, for idempotent calls with the same `payment_attempt_id`; jittered backoff and a retry budget | Retries at several layers multiply load at the worst moment [8] |
| Redelivery | Five attempts, then the dead-letter channel | Bounded work on a poison message |

Retrying the authorization inside the request was rejected: at peak it multiplies load on a provider that is already struggling, and the retry budget could not be met within the deadline [7].

<a id="sec-concept_security"></a>

## Security

- Tokens stay out of the browser: the backend for frontend holds the customer's session and adds the token server-side [5].
- Authorization happens in the component that owns the resource: `PlaceOrder` and every order query check that the caller may act for this customer, so an order identifier alone never grants access.
- Card numbers are entered in the provider's hosted fields and never reach the service; Payment handles tokens and references only.
- Events carry a customer reference, not the customer's e-mail address. A field-level classification found the address in the draft of the order event, although several consumers did not need it. It was replaced by the reference before version 1.0.0 of the event contract was published [7].
- The provider's client certificate is held by the ambassador and mounted from a secret; the application code never sees it.

<a id="sec-concept_observability"></a>

## Observability

One correlation identifier travels from the backend for frontend to the last subscriber, so one order's path can be followed in production as in the swimlane of [Figure 4](#fig-swimlane) [5].

| Signal | Alert | Owner |
| :--- | :--- | :--- |
| p99 acknowledgment and error rate of `POST /v1/orders` | Objective burn rate | Ordering on-call |
| Saga instances by state and age | Any instance older than fifteen minutes | Ordering on-call [8] |
| Outbox lag | Above thirty seconds | Ordering on-call [8] |
| Orders in `PAYMENT_PENDING` older than one hour | More than one hundred | Payment module owner [8] |
| Orders rejected for stock after acceptance | Above 0.1% of accepted orders in an hour [3] | Ordering team |
| Dead-letter messages per subscription | Any message | Ordering on-call |
| Version conflicts per thousand commands | Trend only | Ordering team |

<a id="sec-concept_testing"></a>

## Testing and fitness functions

| Level | What it pins | Runs |
| :--- | :--- | :--- |
| Unit, with fakes | The five invariants of `Order`; saga decisions; pricing rules | Every build, under one minute [1] |
| Architecture | Dependency rule, module matrix, schema grants | Every build |
| Integration | Order and outbox in one transaction against a real database | Every build |
| Contract | Each port against its fake and its real adapter; each consumer of the API and events | Every build |
| Fault injection | Every saga step; Payments errors for fifteen minutes; relay crashes | Nightly |
| Load | 500 placements per second, and three times peak before each sales season | Nightly at target; seasonal at three times |

The nightly fault-injection test checks three things: acceptance stays within its latency objective, every order reaches a final state after Payments recovers, and no `payment_attempt_id` produces more than one authorization [7]. For the second, the simulator applies the provider's limit of 600 calls per second and the load falls to 300 orders per second when the outage ends.

<a id="sec-concept_data"></a>

## Data ownership and read models

Ordering owns the `ordering` schema as the system of record; no other module or service reads it, and the database grants enforce that [1]. The customer's order history is a read model in the `customer` schema built from order events; it is eventually consistent within one second and offers read-your-writes for thirty seconds after the customer's own change [9]. Order history requests are shed before order placement when the service is overloaded [8].

<a id="sec-architecture_decisions"></a>

# Architecture Decisions

The records below are kept beside this document and indexed automatically.

| ID | Title | Status | Date |
| :--- | :--- | :--- | :--- |
| ADR-0001 | [Build the core as a modular monolith, with Catalogue as a separate service](adr/0001-modular-monolith-first/draft.md) | accepted | 2024-06-19 |
| ADR-0002 | [Coordinate order placement with an orchestrated saga](adr/0002-orchestrated-saga/draft.md) | accepted | 2024-06-21 |

The significance test applied to the backlog produced five further decisions that needed a record; framework, logging library and test runner choices were left to the developers [4].

| Decision | Kind | Status in October 2024 |
| :--- | :--- | :--- |
| Order identifier format | Data | Decided before release: opaque and time-ordered, because it appears in links, partner APIs, events and analytics |
| Order number | Data | Decided before release: a series per month, as in `HL-2410-0941207`, for e-mails and the contact centre. The old suite numbered orders without gaps and finance's reports relied on it, so the series has none, at the price of one counter row that every placement locks. A number derived from the identifier would need no lock and would hide the volume; it was rejected because of the gaps. The series shows how many orders a month brings, and it can be guessed, so no operation accepts a number without the ownership check |
| Idempotency per `payment_attempt_id` | Interface and data | Decided before release; contract tests between Ordering and Payment |
| `OrderConfirmed` event schema | Interface | Decided before release; schema compatibility check (Order API case) |
| Storefront status updates | Structural | Decided with a trade-off table: polling with backoff first |
| Order store technology | Technology and data | Open behind the repository port; to be confirmed before the first partner goes live |

<a id="sec-quality_requirements"></a>

# Quality Requirements

The quality goals of section 1, refined into a quality tree and into scenarios in the six parts that a test can check [7].

<a id="sec-quality_requirements_overview"></a>

## Quality Requirements Overview

| Quality | Scenarios | Decision tested |
| :--- | :--- | :--- |
| Integrity | QS-1 duplicate authorization; QS-2 concurrent commands on one order | Low-level design; ADR-0002 |
| Availability | QS-3 Payments unavailable at peak; QS-4 broker outage | ADR-0002 |
| Performance | QS-5 peak load; QS-6 optional dependency down at peak | ADR-0001 |
| Modifiability | QS-7 new payment provider; QS-8 new market | ADR-0001 |
| Testability | QS-9 core suite | Ports and fakes |

<a id="sec-quality_scenarios"></a>

## Quality Scenarios

| ID | Source | Stimulus | Environment | Artifact | Response | Response measure |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| QS-1 | Provider or client | The same authorization request arrives twice | Normal operation | Payment module | The second request finds the attempt and changes nothing | One authorization per `payment_attempt_id`, checked against the provider's records |
| QS-2 | Payment callback and customer | A callback and a cancellation arrive within milliseconds | Campaign load | `Order` aggregate | The first save wins; the other command is re-run on the new version | The order ends `CANCELLED` with one void, whichever came first; conflicts below 1 in 10,000 commands [6] |
| QS-3 | Payment provider | No response for up to fifteen minutes | Campaign peak, 500 submissions per second; at most 300 after recovery | Order-acceptance path | Orders accepted and held in `PAYMENT_PENDING` | p99 acknowledgment within 2 s; every pending order final within one hour of recovery [7] [3] |
| QS-4 | Infrastructure | The broker is unavailable for an hour | Normal operation | Order API, relay | Orders acknowledged; outbox drains on return | Zero acknowledged orders without their event |
| QS-5 | Customers | 500 order submissions per second | Campaign peak | Order API | Orders acknowledged | p99 acknowledgment within 2 s [9] |
| QS-6 | Loyalty or Recommendations | Unavailable | Campaign peak | Checkout path | Optional calls fall back | Acknowledgment objective unchanged |
| QS-7 | Business | A new payment provider is added | Development | Payment module | A new adapter and its contract fixtures | No change in any `domain` or `application` package [7] |
| QS-8 | Business | A new market with its own tax rules | Development | Cart and Pricing | A tax plug-in and configuration | No change outside Pricing's plug-in folder |
| QS-9 | Developer | Runs the core suite | Developer machine | Core | Suite runs with fakes, no infrastructure | Under one minute [1] |

<a id="sec-risks_and_technical_debt"></a>

# Risks and Technical Debts

The evaluation of 1 July, two weeks before release, walked the four characteristics' scenarios through the runtime view and found three non-risks, two risks and two trade-off points [4]. The two risks, R-2 and R-3, are closed and kept in the table with their evidence; the others are open [3].

| ID | Risk | Owner | Likelihood | Impact | Response | Trigger |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| R-1 | The provider's limit of 600 calls per second leaves little headroom over 500 authorizations per second at campaign peaks [4] | Payment module owner | Medium | High | Mitigate: retry budget in the ambassador; no retry inside the request; a higher quota agreed with the provider before any campaign planned above 300 orders per second for more than its opening minutes | Any throttling response at campaign peak; a waiting backlog that will take more than an hour |
| R-2 | The reservation call to Inventory had no timeout and its capacity was unknown | Ordering architect | Medium | High | Resolved before release: a timeout on the reservation step, proved by a fault-injection test (found in the evaluation); capacity measured again in the load test before each season | Closed; reopens if reservations reach their timeout under load |
| R-3 | The payment adapter's connection pool was unbounded | Ordering team | High | Medium | Resolved before release: pool bounded and load-tested (found in the evaluation) | Closed |
| R-4 | The core database is a single point of failure for Cart, Ordering and Payment | Head of engineering | Low | High | Accept: synchronous standby in another zone; quarterly restore rehearsal; ADR-0001 names the trigger for a new capacity analysis | Core load above 1,500 orders per second [2] |
| R-5 | A partner builds logic on the form of the order identifier, although it is opaque | Product owner, ordering | Medium | Medium | Mitigate: say so in the partner guide; send identifiers of different lengths in the partner test environment | A partner asks what a part of the identifier means |
| R-6 | Customers misread "We are confirming your payment" and order again | Product owner, ordering | Medium | Low | Mitigate: wording reviewed with customer service; the order stays visible in history | Rise in duplicate orders from one customer |
| R-7 | The sellable count drifts from Inventory's stock, so good orders are refused or sold-out items accepted | Ordering team | Medium | Medium | Mitigate: nightly comparison with Inventory; alert on rejections after acceptance | Any item more than five units apart in two nightly runs |

| Trade-off point | Current value | Reason | Who approves a change |
| :--- | :--- | :--- | :--- |
| Provider call timeout | 1.5 seconds | Shorter sends slow but valid answers to reconciliation; longer holds the consumers' threads and delays every order behind them | Ordering architect with the Payment module owner |
| Order identifier format | Opaque and time-ordered; fixed before release | Must be safe to show in links and partner APIs without revealing volume | Product owner, ordering |
| Order number without gaps | One counter row, locked until the placement commits | Placements take their number one after another. The load test before release met the 500 per second with it; a higher peak needs a new measurement | Ordering architect with finance |

| Technical debt | Why it was accepted | Plan |
| :--- | :--- | :--- |
| Customer module still in layer packages | Not on the order path; no change planned before release | Restructure as a hexagon when the first Customer feature arrives |
| Order store technology not confirmed | The relational database met the release load test; partner volumes are not known yet | Decide before the first partner goes live [4] |
| Storefront polls the order resource | Simplest first step | Revisit push updates when polling load is measured at peak |

<a id="sec-glossary"></a>

# Glossary

| Term | Meaning |
| :--- | :--- |
| Adapter | Code that connects a port to a technology: HTTP, SQL, broker or provider |
| Aggregate | A cluster of objects changed together through one root that enforces its invariants |
| Ambassador | A sidecar that carries a service's outbound calls with timeouts, retries and a breaker |
| Backend for frontend | A server-side component per client type that shapes the API for that client and holds its tokens |
| Fitness function | An automated check that fails when an architecture characteristic or rule is broken |
| Sellable count | Ordering's own count of units it may still accept per item; a copy that Inventory's events keep current |
| Inbox | A record of processed message identifiers that makes a repeated delivery harmless |
| Module | A part of the core with its own published interface and schema |
| Outbox | A table written in the same transaction as a change, from which its events are published |
| `payment_attempt_id` | The identifier of one payment attempt; the provider's idempotency key |
| Pivot | The saga step after which the saga completes forward rather than compensating; here, `CONFIRMED` |
| Port | An interface declared by the domain in its own terms and implemented by an adapter |
| Quantum | An independently deployable unit with its own characteristics |
| Saga | A sequence of local transactions coordinated by an orchestrator, with compensations instead of rollback |

<a id="sec-annexes"></a>

# Annexes

The case brief, the decision records and the low-level design of the `Order` aggregate are published beside this document.

# Viewpoints and Correspondences (ISO/IEC/IEEE 42010)

Each view follows a viewpoint that states which concerns from [Stakeholders](#sec-stakeholders) it frames:

| Viewpoint | Concerns framed | Stakeholders | Model kinds | View |
| :--- | :--- | :--- | :--- | :--- |
| Context | Who places orders, which dependencies the service has, what is in scope | Product owner, catalogue team | C4 system context | [Context and Scope](#sec-context_and_scope) |
| Module | Where new code belongs; which dependencies are allowed | Ordering developers | C4 containers and components; module and port tables | [Building Block View](#sec-building_block_view) |
| Runtime | Acknowledgment, payment outcome, timeout, outage and poison message | Operations engineer, Payment module owner | Swimlane, sequence diagrams and step lists | [Runtime View](#sec-runtime_view) |
| Allocation | Where the units run, how they scale and what operations can see | Operations engineer, security engineering | Deployment diagram | [Deployment View](#sec-deployment_view) |

Correspondence rules between the views:

- Every partner in the business context appears as an interface of a level 1 building block.
- Every building block of level 1 runs as a workload or a managed service in the deployment view.
- The runtime scenarios use only building blocks of the building block view.
- Every module of level 2 has its own schema in the core database.
- Every stakeholder concern is framed by at least one view, and every cited decision has a record.

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.1: Reference design, the Order service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 4.8: Choosing the checkout's style*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch04-architectural-styles.qmd
3. DocForge software architecture examples (2026). *Order service case: illustrative assumptions (cases/order-service/assumptions.yaml)*.
4. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 1.6: Framing the architecture of the Order service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch01-software-architecture-foundations.qmd
5. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.2: Placing an order end to end*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
6. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 9.7: Modeling the Order aggregate*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch09-tactical-domain-modeling.qmd
7. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 3.8: Meeting the Order service's scenarios with tactics*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch03-quality-attribute-tactics.qmd
8. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 15.7: Making order placement resilient*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch15-distributed-workflows-resilience.qmd
9. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.7: Reference figures and case index*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
10. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 6.6: Building the checkout's modular core*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch06-modularity.qmd
11. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 19.1.5: Capacity models*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch19-performance-concurrency.qmd
