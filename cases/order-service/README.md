# The Order service, from prototype to reference design

This is the brief the head of engineering hands to the software architect of the
ordering team. Requirements marked *(handbook)* come from the source sections
named in the provenance; figures marked *(assumed)* are illustrative and listed
in `assumptions.yaml`.

The case zooms into one deployable unit of the checkout that the
[solutions architecture examples](https://github.com/cesarcastrocuba/docforge-solutions-architecture)
describe as a platform. There, the Order service is one box among seven; here,
it is the whole system, and the questions are about its inside: modules,
aggregate, transactions, ports, tests and the decisions that hold them together.

## 1. Client and background

Harbourline Outfitters sells outdoor clothing and equipment online in six
European markets and is adding three more *(assumed)*. Its checkout is being
rebuilt in-house to replace a hosted commerce suite whose contract is ending
*(assumed)*. The rebuild has two teams of four developers *(handbook)*. The
ordering team owns the Ordering, Payment and Customer code; the catalogue team
owns Catalogue and the Cart and Pricing code. Each has a product owner, and
they share an operations engineer with another service.

The ordering team inherits a working prototype of the Order service, a backlog
that includes a partner order channel for three logistics partners, and an
architecture description that consists of one slide *(handbook)*. It takes over on Monday
17 June 2024, and the first release is four weeks away, on 15 July. Two
campaigns a year produce most of the margin, and the first one after release,
in November, will put the service at 500 orders a second in its busiest minutes,
five times the busiest minute of an ordinary day *(handbook; the dates are
assumed)*.

## 2. Business context and drivers

- **The old checkout lost orders under stress.** It ran a distributed
  transaction across the order and stock databases and called the payment
  provider synchronously with a 60-second timeout. On a busy day the provider
  slowed down, threads filled and the whole storefront was unavailable for
  forty minutes; afterwards, 212 orders had been charged but not recorded
  *(handbook)*.
- **Status updates came from everywhere.** In the previous year, eleven
  incidents were caused by order status being updated from several code paths,
  each with its own idea of what a valid transition was *(handbook)*.
- **New markets and providers are coming.** Each new market brings tax rules,
  and the business expects to add a second payment provider within two years.
  Changes like these must land in one place, not across the codebase.
- **Partners will send orders.** Three logistics partners start sending orders
  through a new channel within six months of release *(handbook)*. The service
  must accept them without a second ordering path.

## 3. Current state

| Area | Today |
| --- | --- |
| Code | A prototype in one repository: controllers call the database directly, and order status is set in five places. |
| Structure | Packages by technical layer (`controllers`, `services`, `repositories`); no rule stops a controller from reading another module's tables. |
| Data | One relational database with an `orders` table read by sales, warehouse and finance jobs. |
| Payment | A synchronous call to the provider inside the order request; no idempotency key. |
| Events | None; the warehouse polls the `orders` table every minute. |
| Tests | Mostly end-to-end through the user interface; the suite takes about forty minutes and fails intermittently *(assumed)*. |
| Documentation | One slide, last updated before the prototype changed its database. |

## 4. The problem

The prototype works on an ordinary day and fails in exactly the conditions the
business cares about. A slow provider holds a thread per customer; a retried
request charges twice; a status can move from `REJECTED` to `CONFIRMED`
because nothing forbids it; and the warehouse can miss an order because it
learns about orders by polling a table that other jobs also write.

None of this is a missing feature. It is missing structure: no boundary
between the domain and its adapters, no single owner of the order's rules, no
atomic link between a change and the event that announces it, and no fitness
function that fails a build when someone breaks a rule. The head of
engineering's question is: *what is the smallest architecture that makes the
Order service correct at peak, resilient to its dependencies and safe to
change, and how will we know it stays that way?*

## 5. Objectives and success measures

| Objective | Measure | Target |
| --- | --- | --- |
| Correct orders | Invariant violations that reach production | None *(handbook)* |
| No duplicate charge | Provider authorizations per `payment_attempt_id` | At most one *(handbook)* |
| Fast acknowledgment at peak | p99 acknowledgment at 500 order submissions per second | 2 seconds or less *(handbook)* |
| Available when dependencies degrade | Checkout available while Payments or Loyalty degrade; valid requests acknowledged over 28 days | 99.9% *(handbook)* |
| Modifiable | Files changed outside one adapter to add a payment provider | None *(handbook)* |
| Testable | Core test suite without infrastructure | Under one minute *(handbook)* |
| Deployable | Release frequency and rollback time | Daily; rollback under ten minutes *(handbook)* |

## 6. Scope

**In scope**

- The internal structure of the Order service: modules, layers, ports and
  adapters, and the rules that enforce them.
- The `Order` aggregate, its states, invariants and events.
- The order workflow (saga) from acceptance to confirmation, rejection or
  cancellation, and its failure behaviour.
- Data ownership inside the service: one schema per module, the outbox and the
  order-history read model.
- The fitness functions that keep the structure in place.

**Out of scope**

- The public Order API contract and its events in detail (the Order API case).
- The storefront and its backends for frontend (the saved-carts case).
- The payment provider and the Inventory and Notification services, beyond
  their contracts.
- The platform: cluster, broker operation, networks (the solutions architecture
  examples).

## 7. Stakeholders

| Role | Interest | Decision rights |
| --- | --- | --- |
| Head of engineering (sponsor) | A release in four weeks that survives the first campaign | Approves the architecture and the release (A) |
| Ordering team's software architect | A structure the team can build and keep | Writes the description, the records and the design (R) |
| Ordering team (four developers) | Where new code goes; tests that run fast | Builds the service (R); consulted on every record (C) |
| Product owner, ordering | The partner channel's date; what the customer sees while payment is pending | Consulted on states and wording (C) |
| Payment module owner (one of the ordering team's developers) | One idempotent contract per attempt; no provider codes in Ordering | Keeps the provider relationship; consulted on the payment port (C) |
| Operations engineer | How the service fails when Payments is slow; what to watch | Consulted on runtime and operability (C) |
| Security engineering | Where card-related data and tokens flow | Consulted on the token flow (C) |
| Catalogue team | The interface through which Ordering asks Pricing for a quote | Builds Cart and Pricing inside the same unit; consulted on module rules (C) |

## 8. Requirements

**Key functional requirements**

1. A customer or a partner places an order and receives an order identifier and
   its status.
2. Stock is reserved and payment authorized for every accepted order, in that
   order, and the order is confirmed, rejected or held as pending.
3. A customer may cancel an order until it is shipped. If the payment is still
   being authorized, the request is recorded and takes effect when the outcome
   is known; money that was held or taken is given back.
4. Subscribers learn about every accepted, confirmed, rejected and cancelled
   order.
5. A customer sees their order history, including orders placed seconds ago.

**Architecturally significant quality requirements, ranked**

| Rank | Characteristic | Scenario | Source |
| --- | --- | --- | --- |
| 1 | Integrity | A duplicate authorization request does not charge twice; no invariant of an order is broken | Handbook 3.8, 9.7 |
| 2 | Availability | Payments does not respond for up to fifteen minutes at peak; orders are still acknowledged and held as `PAYMENT_PENDING` | Handbook 3.8 |
| 3 | Performance | 500 order submissions per second, five times the busiest minute of an ordinary day, with p99 acknowledgment within 2 seconds | Handbook 1.6, 3.8 |
| 4 | Modifiability | A new payment provider changes one adapter and its contract fixtures, and nothing in the domain or application packages | Handbook 3.8 |

## 9. Constraints

- **Teams:** two teams of four developers; no dedicated platform engineers
  inside the rebuild *(handbook)*.
- **Skills and platform:** an existing relational database skill set and a
  container platform operated by a platform team *(handbook)*.
- **Provider:** the payment provider allows 600 authorization calls per second
  per merchant *(handbook)* and is reached only through the Payment module. At
  peak that leaves 100 a second to work off orders that waited during an outage.
- **No distributed transactions:** the provider cannot take part in one, and
  the old design's distributed transaction caused the forty-minute outage
  *(handbook)*.
- **Technology neutrality:** the handbook names no products. Where a view
  needs one, this case names it as an illustration *(assumed)*.

## 10. Assumptions and open questions

Every assumption is listed with its status in `assumptions.yaml`. Three shape
the design most:

- The order store's technology stays behind a port until the load test, with a
  decision deadline before the first partner goes live *(handbook)*.
- The capacity of the inventory reservation call is unknown and will be
  measured, with an owner and a date *(handbook)*.
- The product accepts that a customer can see "We are confirming your payment"
  for a while after ordering.

Open questions for the design review:

1. Should Payment become a separate deployable unit when a third team is formed
   to own it? (Recorded as a revisit trigger in ADR-0001.)
2. How many payment attempts can an order hold before the aggregate boundary
   must be reopened? (Recorded in the low-level design.)
3. Which order identifier format will partners, e-mails and analytics share?

## 11. What is asked of the architect

| Deliverable | Audience | Decision it supports |
| --- | --- | --- |
| Software architecture document (arc42) | Ordering team, reviewers, operations | Approve the structure for the first release |
| ADR-0001: a modular monolith with a separate catalogue | Both teams, head of engineering | The style and deployment topology |
| ADR-0002: an orchestrated saga for order placement | Ordering team, head of engineering | How the workflow is coordinated and compensated |
| Low-level design of the `Order` aggregate | Ordering team | How the rules are written in code and tested |
| Domain model | Both teams, finance systems, fulfilment | Where each context starts and which word means what |
| Quality scenarios | Ordering team, operations | Which figure each test must check before a campaign |
| Stakeholder deck | Head of engineering, product | Endorse the approach before release |

Review gates: the SAD and both ADRs at the design review on 1 July 2024, two
weeks before release, which walks the four scenarios through the runtime view;
the low-level design before the aggregate's code is merged; the quality
scenarios again before the first campaign.

## How the documents answer the brief

1. **One deployable core, many enforced modules.** Cart and Pricing, Ordering,
   Payment and Customer are domain modules in one deployable unit, each with its
   own schema; Catalogue is a separate quantum. Architecture tests fail the
   build on any cross-module reference to internals or cross-schema query
   (ADR-0001).
2. **Ports and adapters inside each module.** The domain declares the ports it
   needs (repository, payment authorization, inventory reservation); adapters
   implement them. A new provider is a new adapter (SAD, building block view).
3. **One aggregate owns the order's rules.** `Order` enforces five invariants
   and is the only way to change an order; acceptance, confirmation, rejection
   and cancellation are each published as an event (low-level design).
4. **Acknowledge, then pay.** The order is acknowledged when it is durable; an
   orchestrated saga reserves stock and authorizes payment, with
   `PAYMENT_PENDING` for unknown outcomes and compensation for failures
   (ADR-0002). A count of sellable units kept in the core turns away an order
   for an item that is already sold out before it is acknowledged.
5. **Commit state and event together.** The order and its event are written in
   one transaction through an outbox; every consumer keeps an inbox.
6. **Boundaries from evidence.** The domain model classifies the subdomains,
   maps nine bounded contexts with their relationship patterns and resolves the
   three meanings of "order" (domain model).
7. **Qualities a test can check.** Nine six-part scenarios carry ratings,
   tactics and a fitness function each (quality scenarios).

## Trade-offs accepted

- One release for Cart, Ordering and Payment, and one database server for the
  core: local transactions at the price of a shared failure domain (ADR-0001).
- A customer can wait in `PAYMENT_PENDING`, and reconciliation becomes an
  operated process with an owner and a backlog alert (ADR-0002).
- The sellable count can be wrong for a moment, so an acknowledged order can
  still be rejected for lack of stock; the customer is told and nothing is
  charged (SAD, runtime view).
- An orchestrator to build and run, with durable saga state and age alerts,
  instead of a choreography nobody can follow (ADR-0002).
- Orders that waited during a provider outage are all final within an hour only
  if the campaign's peak has passed by then. A longer peak needs a higher quota
  from the provider (SAD, runtime view).
- Order numbers form a series without gaps, as finance asked, so every
  placement locks one counter row. The load test before release passed with it;
  the annual sale case shows what it cost later.
- Mapping code and fakes to maintain for every port.

## What happened

| Date | Event | Document |
| --- | --- | --- |
| May 2024 | Legacy analysis and event storming give the first context boundaries | Domain model 0.9.0 |
| 17 June 2024 | The ordering team takes over the prototype; the two decision records and the first architecture description follow in the same week | ADR-0001, ADR-0002, SAD 1.0.0 |
| 1 July 2024 | Design review: three points confirmed, two risks (an unbounded payment pool, no timeout on the inventory call), two trade-off points. A classification of the fields finds the customer's e-mail address in the draft order event; a customer reference replaces it before the contract is published on 5 July | SAD 1.1.0, deck |
| 15 July 2024 | First release | |
| October 2024 | Quality review before the campaign: the fault-injection test finds a reconciliation retry that could have charged twice, and the load test a connection pool sized for the old peak | SAD 1.2.0, quality scenarios 1.1.0 |
| November 2024 | First campaign: Payment is partly unavailable for twelve minutes; 3,100 orders wait in `PAYMENT_PENDING` and are completed within forty minutes, with no duplicate charge | Quality scenarios 1.2.0 |
| January 2025 | The first annual sale reaches 500 orders a second again, and this time checkout slows to eight seconds. The annual sale case finds out why | |
| January 2025 | A delayed cancellation exposes a rule written against processing time; the rule now compares business times | Low-level design 1.2.0 |
| July 2025 | First-year review: no invariant violation reached production in the first six months, against eleven incidents the year before; a new promotion type takes one to two weeks | Domain model 1.1.0 |

The findings and results are the handbook's; the dates are assumed. One result
cost more than planned: the prototype's module boundaries. The team moved the
code into module folders in one week and found 117 violations, which it worked
off over the first three months at about a tenth of each iteration *(handbook)*.

The other cases continue this timeline: the Order API and its events (from
June 2024), saved carts (September 2025), the order-support assistant (October
2025), the annual sale of January 2026, the extraction of Payment (January and
February 2026) and the platform two years on (November 2026).

## Views

| View | Diagram | Where |
| --- | --- | --- |
| C4 level 1: system context | The Order service, its clients and its dependencies | SAD, section 3 |
| C4 level 2: containers | The core, Catalogue, consumers, database and broker | SAD, section 5 |
| C4 level 3: components | Modules and ports inside the core | SAD, section 5 |
| Swimlane | One order through the layers of the design | SAD, section 6 |
| Runtime | Order placement; provider timeout and reconciliation | SAD, section 6 |
| Deployment | Kubernetes workloads of the core (illustration) | SAD, section 7 |
| C4 level 3: components | Inside the Ordering module, around the aggregate | Low-level design |
| Runtime | `ConfirmPayment` racing a cancellation | Low-level design |
| Context map, class and state diagrams | Nine contexts; the `Order` model and its states | Domain model |

## Tech stack of the design

The handbook names no products. The stack below is one illustration and each
choice sits behind a port or a platform boundary *(assumed)*.

| Concern | Choice in the illustration | Decided in |
| --- | --- | --- |
| Deployable units | Containers on Kubernetes, operated by the platform team | SAD, section 7 |
| Order data | One relational database server, one schema per module (PostgreSQL in the illustration) | ADR-0001, SAD section 7 |
| Events | A broker with at-least-once delivery; outbox relayed by change data capture | SAD, section 8 |
| Workflow | Saga orchestrator inside Ordering, state in the `ordering` schema | ADR-0002 |
| Architecture tests | Rules on packages and schemas run in every build | SAD, section 8 |

## Provenance

Derived from Appendix A.1 and A.2 and the worked examples in Sections 1.6, 3.8,
4.8, 6.6, 8.7, 9.7 and 15.7 of the *Software Architecture Handbook* by Franz César Castro
Cuba, release v1.11.0, under CC BY-SA 4.0. Harbourline Outfitters, its people and
every figure marked *(assumed)* are fictitious.

## Related cases in the library

These cases of other handbooks take up a related subject.

- *Solutions architecture cases*: [Resilient checkout with external payment](https://cesarcastrocuba.github.io/docforge-solutions-architecture/site/checkout/index.html)

## Documents

- [An Order service that stays correct at peak and safe to change](deck/draft.md)
- [Domain Model: The Checkout](domain-model/draft.md)
- [Low-Level Design: The Order Aggregate](lld/draft.md)
- [Quality Scenarios: The Order Service](quality-scenarios/draft.md)
- [Build the core as a modular monolith, with Catalogue as a separate service](sad/adr/0001-modular-monolith-first/draft.md)
- [Coordinate order placement with an orchestrated saga](sad/adr/0002-orchestrated-saga/draft.md)
- [Order Service Architecture Document](sad/draft.md)

Source: [Software Architecture Handbook (release v1.11.0)](https://cesarcastrocuba.github.io/handbook-software-architecture/manuscript/appendices/appendix-a-worked-cases.html), section A.1.
