# An Order service that stays correct at peak and safe to change

*From a prototype with a one-slide description to a reference design*

Ordering team · 2024-07-01
# An Order service that stays correct at peak and safe to change

<sub>DESIGN REVIEW · ORDERING</sub>

Structure, decisions and the tests that keep them, two weeks before release

<details>
<summary>Speaker notes</summary>

Three parts: why the prototype cannot go live as it is, how the service is structured and the two decisions behind it, and how we will know the structure holds after release.

</details>

<sub>WHY NOW</sub>

## The old checkout failed exactly where the business earns its margin

### Under stress

- Provider slowed down; threads filled
- Storefront unavailable for forty minutes
- 212 orders charged but not recorded

### Every day

- Order status set from several code paths
- Eleven incidents in a year from invalid changes

### What must change

- The provider leaves the customer's wait
- Every order rule gets one owner
- The build fails when a rule is broken

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 15.7: Making order placement resilient*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch15-distributed-workflows-resilience.qmd

<details>
<summary>Speaker notes</summary>

The outage figures come from the old checkout, as the handbook describes it in its resilience chapter; the eleven incidents from its tactical modelling chapter. The prototype we inherited repeats both failure modes: a synchronous provider call and order status changed in five places.

</details>

## What the service must guarantee

Four ranked characteristics, each with a measure

<sub>CHARACTERISTICS</sub>

## Integrity first, then availability, performance and change

### Integrity

- One charge per `payment_attempt_id`
- No invariant violation in production

### Availability

- Payment silent for fifteen minutes
- Orders still acknowledged, held as pending

### Performance

- 500 submissions per second at peak
- p99 acknowledgment within 2 seconds

### Modifiability

- A new provider changes one adapter
- Nothing in domain or application code

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 3.8: Meeting the Order service's scenarios with tactics*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch03-quality-attribute-tactics.qmd

<details>
<summary>Speaker notes</summary>

The ranking settles conflicts. A price cache would have helped latency but could price an order with a stale promotion; integrity ranks first, so the cache was rejected and the price list is precomputed at each promotion change. Testability (core suite under one minute) and deployability (daily, rollback under ten minutes) make the four sustainable.

</details>

## How the service is built

One deployable core, enforced modules, acknowledge then pay

<sub>STRUCTURE</sub>

## Four modules in one core, each with its own schema and ports

<a id="fig-deck-modules"></a>

![The HTTP adapter and the message adapter call Ordering, which asks Cart and Pricing for a quote and Payment for authorizations; Customer keeps the order-history read model; Ordering's repository adapter writes orders and outbox rows to its schema.](draft_files/diagram-1.svg)

Figure 1. Component diagram: The core

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.1: Reference design, the Order service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd

<details>
<summary>Speaker notes</summary>

Each module is a hexagon: the domain declares the ports it needs, adapters implement them, and a configurator wires real adapters in production and fakes in tests. Architecture tests fail the build on a cross-module reference to internals or a query across schemas. The prototype's code broke these rules 117 times when we moved it into modules last week; those cases are on a list that can only shrink, and the last shared tables will be separated about three months after release. Catalogue is a separate service, because browsing load must not force scaling the order path.

</details>

## Two decisions

Why one deployable core, and why payment waits

<sub>STYLE DECISION</sub>

## A modular monolith keeps transactions local and operations small

| Criterion | Modular monolith + Catalogue | Service-based, shared database | Eight microservices |
|:--- |:--- |:--- |:--- |
| Order consistency | Local transactions | Local, but coupled schemas | Sagas from day one |
| Deployments to run | Three | Five | Eight, plus a mesh |
| Relative running cost | Baseline | Higher | About 2.5 times |
| Verdict | Chosen | Rejected | Rejected |

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 4.8: Choosing the checkout's style*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch04-architectural-styles.qmd

<details>
<summary>Speaker notes</summary>

ADR-0001. Two teams of four cannot operate eight services with their pipelines, stores and on-call duties. The record names four revisit triggers: a third team owning one module, a module with its own release cadence for two quarters, a regulatory need for separate controls, and core load above 1,500 orders per second.

</details>

<sub>WORKFLOW DECISION</sub>

## An orchestrated saga takes the provider out of the customer's wait

| Criterion | Payment in the request | Choreography | Orchestrated saga |
|:--- |:--- |:--- |:--- |
| Acknowledgment when the provider degrades | Misses 2 s | Holds | Holds |
| Where compensations live | One request | Three components | One orchestrator |
| "Where is this order?" | Logs | Assembled from events | One row per order |
| Verdict | Rejected | Rejected | Chosen |

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 15.7: Making order placement resilient*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch15-distributed-workflows-resilience.qmd

<details>
<summary>Speaker notes</summary>

ADR-0002. A timeout is not a decline: the order waits in PAYMENT_PENDING and a status query by payment_attempt_id resolves it every five minutes. The design creates three operated processes, each with an owner: reconciliation, dead-letter review and the alert on saga instances older than fifteen minutes.

</details>

## How we will know it holds

Tests in the build, at night and before each season

<sub>VERIFICATION</sub>

## Every rule has a test that fails the build or the night

### Every build

- Module matrix and schema grants
- Five invariants, no database, under a second
- Contract tests per port and event

### Every night

- Payment errors for fifteen minutes
- Relay killed between publish and position
- Load at 500 placements per second

### Before each season

- Load test at three times peak
- Restore rehearsal of the order database

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.1: Reference design, the Order service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd

<details>
<summary>Speaker notes</summary>

Two of these are not in place today. The payment adapter's connection pool has no limit yet; a load test will prove the bounded one. The call that reserves stock has no timeout; a fault-injection test will prove it. Both have an owner and both are due before the release on 15 July.

</details>

<sub>DECISION</sub>

## We ask you to endorse three things before release

### The pending state

- Customers may see "We are confirming your payment"
- Product owns the wording

### Operated processes

- Owners for reconciliation and dead letters
- Each runbook tried by someone other than its author

### Deferred store choice

- Order store behind its port
- Decided before the first partner goes live

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 1.6: Framing the architecture of the Order service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch01-software-architecture-foundations.qmd

<details>
<summary>Speaker notes</summary>

These belong to the head of engineering and the product owner, not to the team alone. The store decision is deferred on purpose: the load test will tell us what we need, and the port keeps the change local. The deadline is the first partner's go-live, which is due within six months of release.

</details>

## Release on 15 July if the two open risks are closed

Next: bounded payment pool and inventory timeout, both tested by 8 July
