---
title: "An Order service that stays correct at peak and safe to change"
subtitle: "From a prototype with a one-slide description to a reference design"
author: "Ordering team"
doc_type: "presentation"
language: "en"
template: "modern"
date: "2024-07-01"
topic: "The Order service of the checkout"
variants: [full, condensed]
---

<!-- layout: title -->
Kicker: Design review · ordering
# An Order service that stays correct at peak and safe to change
Structure, decisions and the tests that keep them, two weeks before release

Note:
Three parts: why the prototype cannot go live as it is, how the service is structured and the two decisions behind it, and how we will know the structure holds after release.

---

<!-- layout: cards -->
Kicker: Why now
# The old checkout failed exactly where the business earns its margin

## Under stress
- Provider slowed down; threads filled
- Storefront unavailable for forty minutes
- 212 orders charged but not recorded [@order-handbook-15-7]

## Every day
- Order status set from several code paths
- Eleven incidents in a year from invalid changes

## What must change
- The provider leaves the customer's wait
- Every order rule gets one owner
- The build fails when a rule is broken

Source: [@order-handbook-15-7]

Note:
The outage figures come from the old checkout, as the handbook describes it in its resilience chapter; the eleven incidents from its tactical modelling chapter. The prototype we inherited repeats both failure modes: a synchronous provider call and order status changed in five places.

---

<!-- layout: section -->
# What the service must guarantee
Four ranked characteristics, each with a measure

---

<!-- layout: cards -->
Kicker: Characteristics
# Integrity first, then availability, performance and change

## Integrity
- One charge per `payment_attempt_id`
- No invariant violation in production

## Availability
- Payment silent for fifteen minutes
- Orders still acknowledged, held as pending

## Performance
- 500 submissions per second at peak [@order-handbook-3-8]
- p99 acknowledgment within 2 seconds [@order-handbook-3-8]

## Modifiability
- A new provider changes one adapter
- Nothing in domain or application code

Source: [@order-handbook-3-8]

Note:
The ranking settles conflicts. A price cache would have helped latency but could price an order with a stale promotion; integrity ranks first, so the cache was rejected and the price list is precomputed at each promotion change. Testability (core suite under one minute) and deployability (daily, rollback under ten minutes) make the four sustainable.

---

<!-- layout: section -->
# How the service is built
One deployable core, enforced modules, acknowledge then pay

---

<!-- layout: content -->
Kicker: Structure
# Four modules in one core, each with its own schema and ports

```diagram
type: c4-component
id: deck-modules
min_text: 8
title: "The core"
alt: "The HTTP adapter and the message adapter call Ordering, which asks Cart and Pricing for a quote and Payment for authorizations; Customer keeps the order-history read model; Ordering's repository adapter writes orders and outbox rows to its schema."
elements:
  - {id: http, kind: component, label: "HTTP adapter", technology: "Driving adapter", description: "Maps requests", at: [0, 0]}
  - {id: messages, kind: component, label: "Message adapter", technology: "Inbox", description: "Saga replies", at: [1, 0]}
  - {id: cart, kind: component, label: "Cart and Pricing", technology: "Module", description: "Quotes, tax plug-ins", at: [0, 1]}
  - {id: ordering, kind: component, label: "Ordering", technology: "Module", description: "Order, saga", at: [1, 1]}
  - {id: payment, kind: component, label: "Payment", technology: "Module", description: "Attempts, outcomes", at: [0, 2]}
  - {id: customer, kind: component, label: "Customer", technology: "Module", description: "History read model", at: [1, 2]}
relations:
  - {from: http, to: ordering, label: "PlaceOrder"}
  - {from: messages, to: ordering, label: "Replies"}
  - {from: ordering, to: cart, label: "Quote"}
  - {from: ordering, to: payment, label: "Authorize"}
  - {from: ordering, to: customer, label: "Events"}
```

Source: [@order-handbook-a1]

Note:
Each module is a hexagon: the domain declares the ports it needs, adapters implement them, and a configurator wires real adapters in production and fakes in tests. Architecture tests fail the build on a cross-module reference to internals or a query across schemas. The prototype's code broke these rules 117 times when we moved it into modules last week; those cases are on a list that can only shrink, and the last shared tables will be separated about three months after release. Catalogue is a separate service, because browsing load must not force scaling the order path.

---

<!-- layout: section -->
# Two decisions
Why one deployable core, and why payment waits

---

<!-- layout: comparison -->
Kicker: Style decision
# A modular monolith keeps transactions local and operations small

| Criterion | Modular monolith + Catalogue | Service-based, shared database | Eight microservices |
| :--- | :--- | :--- | :--- |
| Order consistency | Local transactions | Local, but coupled schemas | Sagas from day one |
| Deployments to run | Three | Five | Eight, plus a mesh |
| Relative running cost | Baseline | Higher | About 2.5 times [@order-handbook-4-8] |
| Verdict {.highlight} | Chosen | Rejected | Rejected |

Source: [@order-handbook-4-8]

Note:
ADR-0001. Two teams of four cannot operate eight services with their pipelines, stores and on-call duties. The record names four revisit triggers: a third team owning one module, a module with its own release cadence for two quarters, a regulatory need for separate controls, and core load above 1,500 orders per second [@order-handbook-4-8].

---

<!-- layout: comparison -->
Kicker: Workflow decision
# An orchestrated saga takes the provider out of the customer's wait

| Criterion | Payment in the request | Choreography | Orchestrated saga |
| :--- | :--- | :--- | :--- |
| Acknowledgment when the provider degrades | Misses 2 s [@order-handbook-15-7] | Holds | Holds |
| Where compensations live | One request | Three components | One orchestrator |
| "Where is this order?" | Logs | Assembled from events | One row per order |
| Verdict {.highlight} | Rejected | Rejected | Chosen |

Source: [@order-handbook-15-7]

Note:
ADR-0002. A timeout is not a decline: the order waits in PAYMENT_PENDING and a status query by payment_attempt_id resolves it every five minutes. The design creates three operated processes, each with an owner: reconciliation, dead-letter review and the alert on saga instances older than fifteen minutes.

---

<!-- layout: section -->
# How we will know it holds
Tests in the build, at night and before each season

---

<!-- layout: cards -->
Kicker: Verification
# Every rule has a test that fails the build or the night

## Every build
- Module matrix and schema grants
- Five invariants, no database, under a second
- Contract tests per port and event

## Every night
- Payment errors for fifteen minutes
- Relay killed between publish and position
- Load at 500 placements per second [@order-handbook-a1]

## Before each season
- Load test at three times peak
- Restore rehearsal of the order database

Source: [@order-handbook-a1]

Note:
Two of these are not in place today. The payment adapter's connection pool has no limit yet; a load test will prove the bounded one. The call that reserves stock has no timeout; a fault-injection test will prove it. Both have an owner and both are due before the release on 15 July.

---

<!-- layout: cards -->
Kicker: Decision
# We ask you to endorse three things before release

## The pending state
- Customers may see "We are confirming your payment"
- Product owns the wording

## Operated processes
- Owners for reconciliation and dead letters
- Each runbook tried by someone other than its author

## Deferred store choice
- Order store behind its port
- Decided before the first partner goes live

Source: [@order-handbook-1-6]

Note:
These belong to the head of engineering and the product owner, not to the team alone. The store decision is deferred on purpose: the load test will tell us what we need, and the port keeps the change local. The deadline is the first partner's go-live, which is due within six months of release.

---

<!-- layout: closing -->
# Release on 15 July if the two open risks are closed
Next: bounded payment pool and inventory timeout, both tested by 8 July
