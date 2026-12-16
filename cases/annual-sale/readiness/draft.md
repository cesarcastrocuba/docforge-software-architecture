# Production Readiness Review: Checkout for the Annual Sale

*Sale review at three times last year's peak, against the performance and observability design*

2026-12-15
<a id="sec-summary_and_decision"></a>

# Summary and Decision

The panel recommends **go with conditions**. Last year's sale took checkout from under a second to eight seconds within ten minutes of opening, with errors reaching twelve percent, and diagnosis took three hours [1]. This year the stress test reached three times last year's peak, about 1,500 placements per second, with a placement p99 of 640 milliseconds against an objective of 800; shedding of order history started at the designed threshold; and an eight-hour soak showed no memory growth [1]. A game day detected and diagnosed three unannounced faults in under twenty minutes each [2]. The statuses of the remaining items are illustrative [3].

Three high-risk conditions must close before the sale: the named approver for the history limits switch (OE-04), the shard plan for the final list of campaign items (RE-05) and the instance counts set a day before (PE-05). The panel meets again on 2027-01-06 to check their evidence; if one is still open, the head of engineering decides whether to cap the sale's traffic at the gateway or to move its start.

This document follows [AWS Well-Architected Framework](https://aws.amazon.com/architecture/well-architected/) and [Google SRE production readiness review](https://sre.google/sre-book/evolving-sre-engagement-model/). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-go_no_go"></a>

# Go/No-Go Rule

The rule was agreed before the review, so the result cannot bend it:

- **No-go** if any item with risk `high` is `not-met` or `partial` on the sale's eve without evidence attached.
- **Go with conditions** if every `high` item is `met` or has a dated condition that closes before the sale, and no `medium` item is `not-met` without an owner and a date.
- **Go** if every `high` and `medium` item is `met`.

`low` items never block the sale; they are tracked with owners and dates. The head of engineering signs the decision; security engineering can veto on any security item rated `high`.

<a id="sec-scope_and_service"></a>

# Scope and Service Description

The review covers order placement end to end as the sale exercises it: the storefront's backend for frontend, the Order service core with its Cart and Pricing, Ordering and Customer modules, the Payments service, the broker, the ordering database and the catalogue cache. The payment provider is out of scope except through the fault-injection results, because its capacity is covered by its contract.

The sale's targets come from the business plan: three times last year's peak of about 500 placements per second, so about 1,500, with a placement p99 of 800 milliseconds [1]. The objective is divided into budgets along the request path, each owned by the team that owns the component:

**Table 1.** Latency budgets for order placement at the sale target

| Component | Budget (ms) | Owner |
| :--- | ---: | :--- |
| Backend for frontend | 100 | Storefront team |
| API adapter and validation | 50 | Ordering team |
| Final price quote | 150 | Pricing team |
| Order transaction with its outbox row | 250 | Ordering team |
| Margin for network and queueing | 250 | Platform team |
| **Placement p99 objective** | **800** | Ordering team's software architect |

The budgets come from the handbook's worked example [1]; each is checked by a component-level test on every merge.

<a id="sec-review_method"></a>

# Review Method

The checklist combines three sources of evidence. The performance tests follow the handbook's kinds of test: per-merge budget checks, a nightly peak mix, a stress test at three times peak and an eight-hour soak [4]. The observability design is checked by a game day that injected faults without telling the on-call engineer which [2]. The resilience design is checked by the fault-injection suite of order placement [5]. Items are grouped by the six Well-Architected pillars, and each item needs evidence the panel can open: a test report, a dashboard, a runbook or a signed record.

| Pillar | What the panel examined |
| :--- | :--- |
| Operational excellence | The sale dashboard, symptom alerts and runbooks, degradation switches, the sale-day rota and the freeze |
| Security | Access to the diagnostic interface, redaction in telemetry, rate limits and bot protection |
| Reliability | Provider slowdown, history shedding, saga timeouts, database restore, hot stock rows |
| Performance efficiency | Stress and soak tests, budgets per component, the capacity model and pre-set instance counts |
| Cost optimization | Telemetry cost at three times peak; scale-down after the sale |
| Sustainability | Load-test environments switched off when idle |

Statuses are `met`, `partial`, `not-met` or `n/a`; risks are `high`, `medium` or `low`.

<a id="sec-capacity"></a>

## Capacity

Pool sizes and instance counts come from a capacity model built from measured service times and Little's law [6]. Order placement needs about 25 milliseconds of database time per request; at 1,500 placements per second that is about 38 busy connections on average. With twelve instances, each pool is set to six connections, which keeps the database's limit of 150 well clear of other users. The stress test confirmed the model within ten percent [6].

Instance counts are set to the model's figure for the expected peak a day before the sale rather than left to autoscaling alone, because scaling up takes minutes and the first minutes of the sale are the busiest [1].

<a id="sec-results_by_pillar"></a>

# Results by Pillar

<a id="tbl-readiness-summary"></a>**Table 3.** Results by pillar

| Pillar | Items | Met | Partial | Not met | % met |
| :--- | ---: | ---: | ---: | ---: | ---: |
| Operational excellence | 6 | 4 | 2 | 0 | 66.7% |
| Security | 3 | 2 | 1 | 0 | 66.7% |
| Reliability | 5 | 4 | 1 | 0 | 80.0% |
| Performance efficiency | 5 | 4 | 1 | 0 | 80.0% |
| Cost optimization | 2 | 1 | 1 | 0 | 50.0% |
| Sustainability | 1 | 1 | 0 | 0 | 100.0% |
| **Total** | **22** | **16** | **6** | **0** | **72.7%** |

Performance efficiency is the strongest pillar: the stress test, the soak test and the budget tests all pass, and the capacity model matched the measurement. Reliability is strong but has one open item that depends on merchandising: the hot-row sharding protects only the items it knows about. Operational excellence depends on people more than on code: every switch must have a named person who may use it, and the rota must be complete.

<a id="sec-open_items"></a>

# Open Items and Conditions

<a id="tbl-readiness-open-items"></a>**Table 4.** Open items and conditions

| ID | Pillar | Question | Status | Risk | Owner | Due |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| OE-04 | Operational excellence | Is each degradation switch rehearsed, with the person who may use it named in the runbook? | Partial | High | Storefront team | 2026-12-22 |
| RE-05 | Reliability | Are sharded stock rows rebalanced for the sale's best-selling items? | Partial | High | Catalogue team | 2026-12-22 |
| PE-05 | Performance efficiency | Are instance counts and scaling limits set to the capacity model's figure a day before the sale? | Partial | High | Platform team | 2027-01-07 |
| OE-05 | Operational excellence | Is the sale-day rota staffed with an incident commander and a person per team? | Partial | Medium | Head of engineering | 2026-12-29 |
| SE-03 | Security | Are rate limits and bot protection set for the sale's expected traffic? | Partial | Medium | Storefront team | 2026-12-29 |
| CO-02 | Cost optimization | Are the extra instances scaled back within a day after the sale? | Partial | Low | Platform team | 2027-01-11 |

The high-risk open items are conditions of the sale; the medium and low ones close on their dates with their owners.

<a id="sec-rollback"></a>

# Rollback and Launch Plan

The sale is not a release: the code is frozen from two days before. Its "rollback" is a set of switches, each rehearsed in the stress test and each with a named person who may use it [1].

| Step | When | Switch or action | Who may use it |
| :--- | :--- | :--- | :--- |
| Scale to the model's figure | Day before, 14:00 | Instance counts and scaling limits raised | Platform team on call |
| Sale opens | 2027-01-08, 08:00 | Watch placement rate and p99 per component on the sale dashboard | Incident commander |
| Placement p99 above 800 ms for 5 minutes | Any time | Turn off recommendations | Storefront team on call |
| Still above objective | Any time | Lower the history page's limits; history shedding already runs automatically | Ordering team on call |
| Errors above 1% for 5 minutes | Any time | Cap traffic at the gateway to the stress-tested rate; queue page for the excess | Incident commander |
| Stand-down | Day after, 10:00 | Scale back; lift the freeze | Platform team |

The gateway cap is the last switch because it turns customers away; it is used only when placement itself is at risk.

<a id="sec-sign_off"></a>

# Sign-off

The panel signs the decision once each high-risk condition has evidence attached. The review is repeated before every planned peak whose target exceeds the last stress-tested load.

| Role | Decision |
| :--- | :--- |
| Head of engineering | Go with conditions |
| Ordering team's software architect | Go with conditions; PE-05 tracked |
| Storefront team lead | Go with conditions; OE-04 owned |
| Platform team lead | Go with conditions; PE-05 owned |
| Security engineering | Go; SE-03 owned by the storefront team |

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 19.6: Preparing checkout for the annual sale*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch19-performance-concurrency.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 20.6: Making order placement observable*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch20-observability-operability.qmd
3. DocForge software architecture examples (2026). *Annual sale case: illustrative assumptions (cases/annual-sale/assumptions.yaml)*.
4. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 16.7: Performance testing*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch16-testable-architecture.qmd
5. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 15.7: Making order placement resilient*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch15-distributed-workflows-resilience.qmd
6. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 19.1.5: Capacity models*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch19-performance-concurrency.qmd
