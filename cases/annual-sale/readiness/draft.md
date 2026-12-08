---
title: "Production Readiness Review: Checkout for the Annual Sale"
subtitle: "Sale review at three times last year's peak, against the performance and observability design"
doc_type: "readiness"
service: "Checkout: Order service core and storefront path"
review_date: "2026-12-15"
launch_date: "2027-01-08"
decision: "go-with-conditions"
reviewers:
  - "Ordering team's software architect"
  - "Platform team lead"
  - "Storefront team lead"
  - "Security engineering"
language: "en"
date: "2026-12-15"
data:
  checklist: "data/checklist.csv"
document_control:
  version: "1.1.0"
  status: "Reviewed"
  owner: "Ordering team's software architect"
  reviewers:
    - "Platform team lead"
    - "Security engineering"
  approvers:
    - "Head of engineering"
  history:
    - version: "1.0.0"
      date: "2026-12-11"
      author: "Ordering team's software architect"
      changes: "Sale review after the stress test and the game day"
    - version: "1.1.0"
      date: "2026-12-15"
      author: "Ordering team's software architect"
      changes: "Go/no-go rule, capacity figures, degradation switches with named approvers, sale-day plan and stand-down"
---

# Summary and Decision {#sec-summary_and_decision}

The panel recommends **go with conditions**. Last year's sale took checkout from under a second to eight seconds within ten minutes of opening, with errors reaching twelve percent, and diagnosis took three hours [@sale-handbook-19-6]. This year the stress test reached three times last year's peak, about 1,500 placements per second, with a placement p99 of 640 milliseconds against an objective of 800; shedding of order history started at the designed threshold; and an eight-hour soak showed no memory growth [@sale-handbook-19-6]. A game day detected and diagnosed three unannounced faults in under twenty minutes each [@sale-handbook-20-6]. The statuses of the remaining items are illustrative [@sale-assumptions].

Three high-risk conditions must close before the sale: the named approver for the history limits switch (OE-04), the shard plan for the final list of campaign items (RE-05) and the instance counts set a day before (PE-05). The panel meets again on 2027-01-06 to check their evidence; if one is still open, the head of engineering decides whether to cap the sale's traffic at the gateway or to move its start.

<!-- standards -->

# Go/No-Go Rule {#sec-go_no_go}

The rule was agreed before the review, so the result cannot bend it:

- **No-go** if any item with risk `high` is `not-met` or `partial` on the sale's eve without evidence attached.
- **Go with conditions** if every `high` item is `met` or has a dated condition that closes before the sale, and no `medium` item is `not-met` without an owner and a date.
- **Go** if every `high` and `medium` item is `met`.

`low` items never block the sale; they are tracked with owners and dates. The head of engineering signs the decision; security engineering can veto on any security item rated `high`.

# Scope and Service Description {#sec-scope_and_service}

The review covers order placement end to end as the sale exercises it: the storefront's backend for frontend, the Order service core with its Cart and Pricing, Ordering and Customer modules, the Payments service, the broker, the ordering database and the catalogue cache. The payment provider is out of scope except through the fault-injection results, because its capacity is covered by its contract.

The sale's targets come from the business plan: three times last year's peak of about 500 placements per second, so about 1,500, with a placement p99 of 800 milliseconds [@sale-handbook-19-6]. The objective is divided into budgets along the request path, each owned by the team that owns the component:

| Component | Budget (ms) | Owner |
| :--- | ---: | :--- |
| Backend for frontend | 100 | Storefront team |
| API adapter and validation | 50 | Ordering team |
| Final price quote | 150 | Pricing team |
| Order transaction with its outbox row | 250 | Ordering team |
| Margin for network and queueing | 250 | Platform team |
| **Placement p99 objective** | **800** | Ordering team's software architect |

: Latency budgets for order placement at the sale target

The budgets come from the handbook's worked example [@sale-handbook-19-6]; each is checked by a component-level test on every merge.

# Review Method {#sec-review_method}

The checklist combines three sources of evidence. The performance tests follow the handbook's kinds of test: per-merge budget checks, a nightly peak mix, a stress test at three times peak and an eight-hour soak [@sale-handbook-16-7]. The observability design is checked by a game day that injected faults without telling the on-call engineer which [@sale-handbook-20-6]. The resilience design is checked by the fault-injection suite of order placement [@sale-handbook-15-7]. Items are grouped by the six Well-Architected pillars, and each item needs evidence the panel can open: a test report, a dashboard, a runbook or a signed record.

| Pillar | What the panel examined |
| :--- | :--- |
| Operational excellence | The sale dashboard, symptom alerts and runbooks, degradation switches, the sale-day rota and the freeze |
| Security | Access to the diagnostic interface, redaction in telemetry, rate limits and bot protection |
| Reliability | Provider slowdown, history shedding, saga timeouts, database restore, hot stock rows |
| Performance efficiency | Stress and soak tests, budgets per component, the capacity model and pre-set instance counts |
| Cost optimization | Telemetry cost at three times peak; scale-down after the sale |
| Sustainability | Load-test environments switched off when idle |

Statuses are `met`, `partial`, `not-met` or `n/a`; risks are `high`, `medium` or `low`.

## Capacity {#sec-capacity}

Pool sizes and instance counts come from a capacity model built from measured service times and Little's law [@sale-handbook-19-1-5]. Order placement needs about 25 milliseconds of database time per request; at 1,500 placements per second that is about 38 busy connections on average. With twelve instances, each pool is set to six connections, which keeps the database's limit of 150 well clear of other users. The stress test confirmed the model within ten percent [@sale-handbook-19-1-5].

Instance counts are set to the model's figure for the expected peak a day before the sale rather than left to autoscaling alone, because scaling up takes minutes and the first minutes of the sale are the busiest [@sale-handbook-19-6].

# Results by Pillar {#sec-results_by_pillar}

<!-- readiness-summary -->

Performance efficiency is the strongest pillar: the stress test, the soak test and the budget tests all pass, and the capacity model matched the measurement. Reliability is strong but has one open item that depends on merchandising: the hot-row sharding protects only the items it knows about. Operational excellence depends on people more than on code: every switch must have a named person who may use it, and the rota must be complete.

# Open Items and Conditions {#sec-open_items}

<!-- readiness-open-items -->

The high-risk open items are conditions of the sale; the medium and low ones close on their dates with their owners.

# Rollback and Launch Plan {#sec-rollback}

The sale is not a release: the code is frozen from two days before. Its "rollback" is a set of switches, each rehearsed in the stress test and each with a named person who may use it [@sale-handbook-19-6].

| Step | When | Switch or action | Who may use it |
| :--- | :--- | :--- | :--- |
| Scale to the model's figure | Day before, 14:00 | Instance counts and scaling limits raised | Platform team on call |
| Sale opens | 2027-01-08, 08:00 | Watch placement rate and p99 per component on the sale dashboard | Incident commander |
| Placement p99 above 800 ms for 5 minutes | Any time | Turn off recommendations | Storefront team on call |
| Still above objective | Any time | Lower the history page's limits; history shedding already runs automatically | Ordering team on call |
| Errors above 1% for 5 minutes | Any time | Cap traffic at the gateway to the stress-tested rate; queue page for the excess | Incident commander |
| Stand-down | Day after, 10:00 | Scale back; lift the freeze | Platform team |

The gateway cap is the last switch because it turns customers away; it is used only when placement itself is at risk.

# Sign-off {#sec-sign_off}

The panel signs the decision once each high-risk condition has evidence attached. The review is repeated before every planned peak whose target exceeds the last stress-tested load.

| Role | Decision |
| :--- | :--- |
| Head of engineering | Go with conditions |
| Ordering team's software architect | Go with conditions; PE-05 tracked |
| Storefront team lead | Go with conditions; OE-04 owned |
| Platform team lead | Go with conditions; PE-05 owned |
| Security engineering | Go; SE-03 owned by the storefront team |
