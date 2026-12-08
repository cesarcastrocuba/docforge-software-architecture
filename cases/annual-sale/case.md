---
title: The annual sale
summary: Get checkout through an annual sale at three times last year's peak, after last year's sale slowed it eightfold and took three hours to diagnose, by removing the measured contention and proving readiness before the day.
source:
  title: Software Architecture Handbook (release v1.0.0)
  url: https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch19-performance-concurrency.qmd
  section: "19.6"
---
# The annual sale

This is the brief the head of engineering hands to the ordering team's software
architect in October, three months before the annual sale. Requirements marked
*(handbook)* come from the source sections named in the provenance; figures
marked *(assumed)* are illustrative and listed in `assumptions.yaml`.

The Order service case designed the core for a peak of 500 orders per second.
This case is the first time the business asks for three times that.

## 1. Client and background

Harbourline Outfitters runs its checkout on the Order service core and its
storefront path *(assumed)*. Its biggest trading day is the annual sale, which
opens on 8 January 2027 *(assumed)*.

During last year's sale, checkout latency rose from under a second to eight
seconds within ten minutes of opening, and errors reached twelve percent.
Diagnosis took three hours because logs were unstructured, traces stopped at
the message broker and nobody could see pool usage *(handbook)*.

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
| Order numbers | One global sequence in the ordering database |
| Stock | One row per item, decremented in the order transaction |
| Objectives | p99 within 2 seconds at 500 per second; no budgets per component *(handbook)* |
| Capacity | Pool sizes and instance counts left at defaults or autoscaling |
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
- Capacity settings, degradation switches and the sale-day plan.

**Out of scope**

- The payment provider's capacity, covered by its contract.
- Catalogue browsing, already a separate service with its own scaling.

## 7. Stakeholders

| Role | Interest | Decision rights |
| --- | --- | --- |
| Head of engineering (sponsor) | A sale without last year's incident | Approves the evaluation and the go decision (A) |
| Ordering team's software architect | Evidence before the day | Writes the evaluation and the review (R) |
| Catalogue team | Stock shards and their rebalancing | Consulted; builds the shards (C) |
| Platform team | Capacity, scaling and telemetry cost | Consulted; runs the day (C) |
| Merchandising lead | The list of campaign items | Consulted (C) |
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

1. **Measure first.** The evaluation scores the options against last year's
   profile, which showed lock waits, not CPU, as the limit.
2. **Remove the limit where it arises.** Per-partition order numbers and
   sharded stock rows, kept inside the order transaction.
3. **Budgets with owners.** The 800-millisecond objective split by component,
   each checked on every merge.
4. **Readiness by evidence.** A review with a rule agreed beforehand, stress
   and soak tests, a game day and switches with named people.

## Trade-offs accepted

- Order numbers no longer increase in time across partitions.
- A shard can run out while another has stock; a rebalancing job and a retry
  on the next shard handle it.
- Instance counts set by hand the day before, rather than left to autoscaling.

## Views

| View | Diagram or table | Where |
| --- | --- | --- |
| Scoring | Weighted matrix and sensitivity | Technology evaluation |
| Budgets | Latency budget per component | Readiness review |
| Readiness | Results by pillar and open items | Readiness review |

## Tech stack of the design

| Concern | Choice in the illustration | Decided in |
| --- | --- | --- |
| Contention | Per-partition order numbers; sharded stock rows *(handbook)* | Technology evaluation |
| Concurrency | Lightweight threads in Ordering; asynchronous fan-out with deadlines in the BFF *(handbook)* | Readiness review |
| Telemetry | Open-standard instrumentation; traces sampled at 5%, keeping slow and failed requests *(handbook)* | Readiness review |

## Provenance

Derived from Sections 19.6, 19.1.5, 20.6, 15.7 and 16.7 of the *Software
Architecture Handbook* by Franz César Castro Cuba, release v1.0.0, under
CC BY-SA 4.0. Harbourline Outfitters, its people and every figure marked
*(assumed)* are fictitious.
