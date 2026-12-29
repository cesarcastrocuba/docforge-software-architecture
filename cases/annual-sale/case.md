---
title: The annual sale
summary: Get checkout through an annual sale at three times last year's peak, after last year's sale slowed it eightfold and took three hours to diagnose, by removing the measured contention and proving readiness before the day.
source:
  title: Software Architecture Handbook (release v1.11.0)
  url: https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch19-performance-concurrency.qmd
  section: "19.6"
---
# The annual sale

This is the brief the head of engineering hands to the ordering team's software
architect in October 2025, three months before the annual sale. Requirements marked
*(handbook)* come from the source sections named in the provenance; figures
marked *(assumed)* are illustrative and listed in `assumptions.yaml`.

The Order service case designed the core for a peak of 500 orders per second.
It went live in July 2024, and its first annual sale, in January 2025, reached
that peak and went badly. This case prepares the second one, for three times
the load. Payment is still a module of the core at this point; its extraction
starts the week after the sale.

## 1. Client and background

Harbourline Outfitters runs its checkout on the Order service core and its
storefront path *(assumed)*. Its biggest trading day is the annual sale, which
opens on 8 January 2026 *(assumed)*.

During last year's sale, checkout latency rose from under a second to eight
seconds within ten minutes of opening, and errors reached twelve percent.
Diagnosis took three hours because logs were unstructured, traces stopped at
the message broker and nobody could see pool usage *(handbook)*. The nightly
test at 500 orders per second had passed until the day before. It spread the
orders evenly over the catalogue; customers did not *(assumed)*.

## 2. Business context and drivers

- **A larger sale.** The business plans for three times last year's peak of
  about 500 placements per second, about 1,500 *(handbook)*.
- **Scarce campaign items.** Overselling an item the warehouse does not have
  is the outcome the business most wants to avoid *(handbook)*.
- **Customers expect an order number at once.** The acknowledgment objective
  of the core still applies on the busiest day *(handbook)*.

## 3. Current state

| Area | Today |
| --- | --- |
| Order numbers | One global sequence *(handbook)*, kept without gaps by a counter row that each order locks until it commits *(assumed)* |
| Stock | One row per item with the count that can still be sold, lowered in the order transaction |
| Objectives | p99 within 2 seconds at 500 per second; no budgets per component *(handbook)* |
| Capacity | Pool sizes and instance counts left at defaults or autoscaling |
| New load since last year | Saved carts for every customer since 3 November; the order assistant in all markets by 15 December *(assumed)* |
| Payment provider | Authorizes up to 600 payments per second *(handbook)*, less than half of the sale's target |
| Telemetry | Since rebuilt: wide events, traces through the broker, burn-rate alerts *(handbook)* |

## 4. The problem

Nobody knows which resource limits placement at three times last year's peak,
or whether the fixes will hold on the day. The question is which change
removes the limit, and what evidence will show the platform is ready before
the sale rather than during it.

The head of engineering's question: *what must change for checkout to place
1,500 orders per second within 800 milliseconds, and how will we know before
the sale opens?*

## 5. Objectives and success measures

| Objective | Measure | Target |
| --- | --- | --- |
| Throughput | Placements per second in the stress test | 1,500 *(handbook)* |
| Latency | Placement p99 at the sale target | Within 800 ms *(handbook)* |
| No overselling | Campaign items sold beyond stock | None *(handbook)* |
| Fast diagnosis | Time from alert to diagnosis in the game day | Under 20 minutes *(handbook)* |
| Stability | Memory growth in an eight-hour soak | None *(handbook)* |

## 6. Scope

**In scope**

- Order placement from the backend for frontend to the order transaction.
- Order-number generation and stock decrements.
- Authorizations waiting for the provider when orders arrive faster than its limit.
- Capacity settings, degradation switches and the sale-day plan.
- The load that saved carts and the order assistant put on the same core.

**Out of scope**

- How the provider scales its own systems.
- Catalogue browsing, already a separate service with its own scaling.

## 7. Stakeholders

| Role | Interest | Decision rights |
| --- | --- | --- |
| Head of engineering (sponsor) | A sale without last year's incident | Approves the evaluation and the go decision (A) |
| Ordering team's software architect | Evidence before the day | Writes the evaluation and the review (R) |
| Catalogue team | The final price quote within its budget; saved carts, which they run | Consulted (C) |
| Platform team | Capacity, scaling and telemetry cost | Consulted; runs the day (C) |
| Merchandising lead | The list of campaign items | Consulted (C) |
| Finance systems lead | The provider's contract; order numbers with gaps | Consulted; obtains the temporary limit (C) |
| Security engineering | Protected diagnostics and rate limits | Can veto on high-risk security items (C) |

## 8. Requirements

**Architecturally significant quality requirements, ranked**

| Rank | Quality | Requirement | Source |
| --- | --- | --- | --- |
| 1 | Performance | 1,500 placements per second with p99 within 800 ms | Handbook 19.6 |
| 2 | Integrity | No overselling of scarce items | Handbook 19.6 |
| 3 | Availability | Placement kept while history is shed and optional features are off | Handbook 15.7 |
| 4 | Operability | Diagnosis in minutes; every alert actionable | Handbook 20.6 |

## 9. Constraints

- The order number stays in the acknowledgment *(handbook)*.
- The provider's limit of 600 authorizations per second stands unless it agrees
  in writing to raise it *(handbook; the agreement is assumed)*.
- Code freeze from two days before the sale *(assumed)*.
- Technology neutrality: the handbook names no products *(handbook)*.

## 10. Assumptions and open questions

Every assumption is listed in `assumptions.yaml`. Open questions:

1. Should stock sharding stay on after the sale, or only for campaigns?
2. Should the gateway cap be automatic, or always a person's decision?

## 11. What is asked of the architect

| Deliverable | Audience | Decision it supports |
| --- | --- | --- |
| Technology evaluation of the contention options | Head of engineering | Which change removes the limit |
| Production readiness review for the sale | Head of engineering, all teams | Go, go with conditions, or no-go |
| Readiness deck | Head of engineering, team leads | Endorse the decision and its conditions |

## How the documents answer the brief

1. **Measure first.** The evaluation replays last year's hour with the real mix
   of items. The replay shows lock waits, not CPU, as the limit, and explains
   why the nightly test had passed.
2. **Remove the limit where it arises.** Per-partition order numbers and
   sharded stock rows, kept inside the order transaction.
3. **Budgets with owners.** The 800-millisecond objective split by component,
   each checked on every merge.
4. **Readiness by evidence.** A review with a rule agreed beforehand, stress
   and soak tests, a game day and switches with named people.
5. **Look past the system's edge.** The stress test ran with the simulated
   provider's limit switched off, to measure placement alone. The review noticed it, calculated what the real limit would
   do to customers, and made it a condition of the sale that the provider raises
   the limit or that a signed fallback is ready.

## Trade-offs accepted

- Order numbers no longer increase in time across partitions, and they have gaps.
- A shard can run out while another has stock; a rebalancing job and a retry
  on the next shard handle it.
- Instance counts set by hand the day before, rather than left to autoscaling.
- If the provider does not raise its limit, customers still get their order
  number at once but wait up to a quarter of an hour for the confirmation.

## What happened

| When | Event |
| --- | --- |
| 4 December 2025 | Both changes are live and run in the nightly mix, now with last year's real distribution of items |
| 22 December | The provider confirms 1,600 authorizations per second for the week of the sale |
| 7 January 2026, 16:00 | The panel finds evidence for the five conditions and signs the go |
| 8 January, 08:00 | The sale opens |
| 9 January | Capacity goes back to normal and the freeze ends |

Traffic peaked at 2.6 times the previous year's, about 1,300 placements per
second. The p99 of order placement stayed under 700 milliseconds and the error
rate under 0.1 percent. One alert fired, for a slow stock partition; a trace
identified it within four minutes and the procedure in the runbook resolved it
*(handbook; the dates and the provider's answer are assumed)*. The year before,
finding the cause had taken three hours.

## Views

| View | Diagram or table | Where |
| --- | --- | --- |
| Scoring | Weighted matrix and sensitivity | Technology evaluation |
| Placement with sharded stock | Sequence diagram | Technology evaluation |
| Budgets | Latency budget per component | Readiness review |
| Provider limit | Backlog with and without a temporary limit | Readiness review |
| Readiness | Results by pillar and open items | Readiness review |

## Tech stack of the design

| Concern | Choice in the illustration | Decided in |
| --- | --- | --- |
| Contention | Per-partition order numbers; sharded stock rows *(handbook)* | Technology evaluation |
| Concurrency | Lightweight threads in Ordering; asynchronous fan-out with deadlines in the BFF *(handbook)* | Readiness review |
| Telemetry | Open-standard instrumentation; traces sampled at 5%, keeping slow and failed requests *(handbook)* | Readiness review |

## Provenance

Derived from Sections 19.6, 19.1.5, 20.6, 15.7, 16.7 and 1.6 of the *Software
Architecture Handbook* by Franz César Castro Cuba, release v1.11.0, under
CC BY-SA 4.0. Harbourline Outfitters, its people and every figure marked
*(assumed)* are fictitious.

## Related cases in the library

These cases of other handbooks take up a related subject.

- *AI systems architecture cases*: [Every target was met](https://cesarcastrocuba.github.io/docforge-ai-systems-architecture/site/speed-cost-continuity/index.html)
- *Solutions architecture cases*: [Resilient checkout with external payment](https://cesarcastrocuba.github.io/docforge-solutions-architecture/site/checkout/index.html)
- *Data architecture cases*: [Four stores and two regions for the order platform](https://cesarcastrocuba.github.io/docforge-data-architecture/site/order-platform-stores/index.html)
