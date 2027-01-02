# The Order API and its events

This is the brief the head of engineering hands to the ordering team's software
architect for the contracts of the rebuilt Order service. Requirements marked
*(handbook)* come from the source sections named in the provenance; figures
marked *(assumed)* are illustrative and listed in `assumptions.yaml`.

The Order service case designs what is inside the service. This case designs
what crosses its edge: the requests clients send, the events it publishes and
the security of the one feature that failed a penetration test before.

## 1. Client and background

Harbourline Outfitters, the online outdoor retailer of the Order service case,
is rebuilding its checkout *(assumed)*. The Order service has five kinds of
consumer: the web storefront and the mobile app, each through its own backend
for frontend; three logistics partners that place orders for their clients and
track shipments; and four event subscribers, Notification, Loyalty, Fulfilment
and analytics *(handbook)*.

The brief is dated mid-June 2024, when the team takes over the Order service
four weeks before its first release *(assumed dates)*.

The old Order API grew endpoint by endpoint over eight years *(handbook)*.
Nobody can list every consumer of every endpoint, and some goals take six
calls. Order confirmation is a synchronous chain: Ordering calls Notification,
Loyalty and the warehouse system in turn *(handbook)*.

## 2. Business context and drivers

- **Partners are the growth channel.** Three logistics partners will send
  orders within six months, and one of them already runs a nightly loop of
  40,000 calls to update tracking *(handbook)*. Partners change their
  integrations once a year at best; the contract must hold for years.
- **Confirmation is slow and fragile.** A slow warehouse response delays every
  confirmation, and a Loyalty failure rolls back the order *(handbook)*.
- **Customers want saved cards.** Customers asked to save payment methods for
  a faster checkout. The previous attempt stored partial card data, logged
  provider responses in full and checked ownership only in the storefront; a
  penetration test found that any logged-in customer could list another
  customer's saved cards by changing an identifier *(handbook)*.
- **Support load.** Consumers open a support ticket to find out how an endpoint
  behaves, because there is no specification to read.

## 3. Current state

| Area | Today |
| --- | --- |
| Style | Endpoints added one at a time; mixed verbs and nouns; no paging standard |
| Errors | Internal codes and stack traces in some responses |
| Retries | No idempotency key; a retried order can create a second order |
| Versioning | None; changes are announced by e-mail, sometimes after release |
| Confirmation | Synchronous calls from Ordering to Notification, Loyalty and the warehouse |
| Saved cards | Withdrawn after the penetration test |
| Specification | None; behaviour is whatever the code does |

## 4. The problem

The service's edge has no contract. Consumers depend on behaviour nobody wrote
down, so every change is a risk and every retry a possible duplicate. The
confirmation path couples the order to the availability of three downstream
systems. And the one feature that handled payment data trusted the client to
say whose cards it was asking for.

The head of engineering's question: *what contracts let five kinds of consumer
build against the Order service without breaking each other, keep the order
independent of its subscribers, and make the saved-card feature safe to
relaunch?*

## 5. Objectives and success measures

| Objective | Measure | Target |
| --- | --- | --- |
| Few calls per goal | Calls needed for each of the nine consumer goals | At most two *(handbook)* |
| Safe retries | Duplicate orders from a retried request | None |
| Predictable placement | p99 placement latency at 500 per second | Within 2 seconds *(handbook)* |
| Fast reads | p99 latency of a single-order read | Within 300 milliseconds *(handbook)* |
| Independent confirmation | Orders confirmed while a subscriber is down | All *(handbook)* |
| No breaking change by surprise | Breaking changes inside a major version | None *(handbook)* |
| Saved cards safe | Access to another customer's saved method in the penetration test | None *(handbook)* |

## 6. Scope

**In scope**

- The Order API used by the backends for frontend and the partners.
- The order events and the payment commands of the saga.
- The saved-payment-method feature's security design.
- Versioning, compatibility and conformance rules for both contracts.

**Out of scope**

- The mobile app's query API for account screens, beyond the decision to
  keep it separate.
- The internal structure of the Order service (the Order service case).
- The payment provider's own API, which Payment consumes.

## 7. Stakeholders

| Role | Interest | Decision rights |
| --- | --- | --- |
| Head of engineering (sponsor) | Partners on board within six months; fewer API tickets | Approves the contracts (A) |
| Ordering team's software architect | Contracts that can evolve | Writes the specifications and the decision (R) |
| Storefront and mobile teams | Place and follow orders in at most two calls | Consulted; prototype against the mock server (C) |
| Partner integration lead | Stable resources, paging and bulk operations | Consulted (C) |
| Notification, Loyalty, Fulfilment, analytics | Events with the state they need, delivered reliably | Consulted on the event schema (C) |
| Security engineering | Saved cards that cannot leak again | Approves the threat model (A) |

## 8. Requirements

**Key functional requirements**

1. Place an order and know its outcome.
2. Show a customer's order history.
3. Cancel an order before shipment; try the payment again when a technical
   failure prevented it.
4. Retrieve shipped orders since a time, with tracking numbers.
5. Update tracking for many shipments at once.
6. Tell every subscriber about every confirmed, rejected and cancelled order.
7. Save, list, use and remove payment methods.

**Architecturally significant quality requirements, ranked**

| Rank | Quality | Requirement | Source |
| --- | --- | --- | --- |
| 1 | Security | A customer can reach only their own orders and saved methods | Handbook 18.8 |
| 2 | Correctness | A retried request or a redelivered message has one effect | Handbook 12.7, 14.7 |
| 3 | Evolvability | Compatible changes inside a version; breaking changes planned with six months' notice | Handbook 12.7 |
| 4 | Performance | Placement within 2 s at p99 at 500 per second; reads within 300 ms | Handbook 12.7 |

## 9. Constraints

- No card data in Harbourline's systems: the provider's hosted fields collect
  card numbers and return tokens *(handbook)*.
- The broker delivers at least once *(handbook)*.
- Partners authenticate as organisations, not as customers.
- Technology neutrality: the handbook names no products; examples in the
  specifications are illustrative *(assumed)*.

## 10. Assumptions and open questions

Every assumption is listed in `assumptions.yaml`. Open questions:

1. When the mobile query API grows, should it get a specification of its own?
2. Should partners receive events directly, or keep polling shipped orders?
3. How long should the event topic's retention be once analytics replays
   further back than thirty days?

## 11. What is asked of the architect

| Deliverable | Audience | Decision it supports |
| --- | --- | --- |
| ORDER-API-v1 interface specification with its OpenAPI contract | Consumer teams, partners | Build against the API |
| ORDER-EVENTS-v1 interface specification with its AsyncAPI contract | Subscribers, Payment | Consume events and commands |
| Threat model of saved payment methods | Security engineering | Relaunch the feature |
| ADR-0003: resource-oriented API, versioned in the path | Consumer teams | The style and versioning policy |
| API design guidelines, after a year of use | Every team that builds an HTTP API | Which decisions of the Order API become rules for the next one |
| Stakeholder deck | Head of engineering, partner lead | Endorse the contracts |

## How the documents answer the brief

1. **Resources for the shared contract.** Orders are resources, actions are
   action resources, placement is a long-running operation answering
   `202 Accepted` (ADR-0003, ORDER-API-v1).
2. **Every retry is safe.** `Idempotency-Key` on every `POST`, inboxes in every
   consumer, `paymentAttemptId` as the provider's key.
3. **Events carry state.** `OrderConfirmed` carries what its consumers need,
   so no consumer calls back at peak and a replay reads the order as it was
   (ORDER-EVENTS-v1).
4. **Ownership checked where the data lives.** Every saved-method use case
   checks ownership, deny by default, with generated negative tests (threat
   model). An order names a saved card by its identifier, and Payment checks
   the owner before it charges (ORDER-API-v1, ORDER-EVENTS-v1).
5. **Decisions become house rules.** The API design guidelines turn the Order
   API's decisions into numbered MUST and SHOULD rules with a registry of
   problem types, so the next API starts where this one ended.

## Trade-offs accepted

- Two API styles side by side: resources for everyone, a query API for mobile
  screens (ADR-0003).
- A customer whose card is declined must place a new order. The API retries a
  payment on the same order only after a technical failure, because the order
  model treats a decline as final (Order service case).
- A saved card that is not the customer's, or was just removed, is refused
  after the `202`, as a declined payment, because placement does not wait for
  Payment.
- Larger events, about two kilobytes each, in exchange for no callbacks at
  peak and faithful replays *(handbook)*.
- Two major versions running in parallel for six months whenever a breaking
  change is unavoidable.
- Removing a saved method calls the provider, so removal can fail and must be
  retried.

## What happened

| Date | Event | Document |
| --- | --- | --- |
| 24 June 2024 | The style and the versioning policy are decided | ADR-0003 |
| 5 July 2024 | Both contracts are published after each consumer team prototyped against the mock server; the partner team found the missing tracking numbers before any code was written | ORDER-API-v1 1.0.0, ORDER-EVENTS-v1 1.0.0 |
| 15 July 2024 | First release. Confirmation no longer waits for a subscriber; its p99 falls from 1.8 to 0.4 seconds | |
| October 2024 | The penetration test finds no way to another customer's saved methods and two low-severity points in response headers; saved cards launch | Threat model 1.2.0 |
| March 2025 | Gift cards arrive as optional fields in both contracts; an order can be paid with a gift card and a card, one command each | ORDER-API-v1 1.1.0, ORDER-EVENTS-v1 1.1.0 |
| June 2025 | Usage monitoring leads to a default date range on order lists | ORDER-API-v1 1.2.0 |
| August 2025 | After a year with eleven compatible changes and no breaking one, and two thirds fewer support tickets, the decisions become guidelines | API design guidelines 1.0.0 |

During one two-hour outage of Loyalty, orders went on being confirmed, and
Loyalty worked through its backlog in twelve minutes after recovery. The
partner whose nightly loop had made 40,000 calls now makes about eighty. The
results are the handbook's; the dates are assumed and follow the timeline of the
Order service case.

## Views

| View | Diagram | Where |
| --- | --- | --- |
| Runtime | Placing an order and polling its outcome | ORDER-API-v1 |
| Data flow | Outbox, events topic, command queue and consumers | ORDER-EVENTS-v1 |
| Runtime | A confirmation delivered twice | ORDER-EVENTS-v1 |
| Data flow with trust boundaries | Saved payment methods | Threat model |

## Tech stack of the design

| Concern | Choice in the illustration | Decided in |
| --- | --- | --- |
| API contract | OpenAPI 3.1, design-first, mock server, lint and diff in the build | ADR-0003 |
| Errors | RFC 9457 problem details | ORDER-API-v1 |
| Event contract | AsyncAPI 3.0; Avro schemas in a registry with full compatibility | ORDER-EVENTS-v1 |
| Transport | A partitioned log for events, a queue for commands *(assumed)* | ORDER-EVENTS-v1 |
| Partner identity | OAuth 2.0 client credentials with scopes *(assumed)* | ORDER-API-v1 |

## Provenance

Derived from Sections 12.7, 14.7 and 18.8 and Appendix A.3 of the *Software
Architecture Handbook* by Franz César Castro Cuba, release v1.11.0, under
CC BY-SA 4.0. Harbourline Outfitters, its people and every figure marked
*(assumed)* are fictitious.

## Related cases in the library

These cases of other handbooks take up a related subject.

- *Data engineering cases*: [The cent that came back](https://cesarcastrocuba.github.io/docforge-data-engineering/site/store-sales-pipeline/index.html)

## Documents

- [Expose orders through a resource-oriented API, versioned by major version in the path](adr/0003-resource-oriented-api/draft.md)
- [API Design Guidelines: The Checkout](api-guidelines/draft.md)
- [Contracts five kinds of consumer can build on](deck/draft.md)
- [ORDER-API-v1: Order Service API for Storefronts and Partners](order-api-spec/draft.md)
- [ORDER-EVENTS-v1: Order Events and Payment Commands](order-events-spec/draft.md)
- [Threat Model: Saved Payment Methods](threat-model/draft.md)

Source: [Software Architecture Handbook (release v1.11.0)](https://cesarcastrocuba.github.io/handbook-software-architecture/manuscript/chapters/ch12-api-design.html), section 12.7.
