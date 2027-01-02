# Production Readiness Review: Checkout for the Annual Sale

*Sale review at three times last year's peak, against the performance and observability design*

2025-12-15
<a id="sec-summary_and_decision"></a>

# Summary and Decision

The panel recommends **go with conditions**. Last year's sale took checkout from under a second to eight seconds within ten minutes of opening, with errors reaching twelve percent, and diagnosis took three hours [1]. This year the stress test reached three times last year's peak, about 1,500 placements per second, with a placement p99 of 640 milliseconds against an objective of 800; shedding of order history started at the designed threshold; and an eight-hour soak showed no memory growth [1]. A game day detected and diagnosed three unannounced faults in under twenty minutes each [2]. The statuses of the remaining items are illustrative [3].

Five high-risk conditions must close before the sale:

- **OE-04:** the person who may use the history limits switch is named.
- **SE-03:** the rate limits, still set for 1.5 times last year's traffic, are raised to the sale target. As they are, they would turn away about half of the expected customers.
- **RE-05:** the shard plan covers merchandising's final list of campaign items.
- **RE-06:** either the payment provider confirms a temporary limit, or the fallback for its normal limit is ready and signed by the head of engineering. The stress test ran with the simulated provider's limit switched off, so that it measured placement alone. It therefore did not show that real authorizations would fall behind.
- **PE-05:** instance counts are set the day before.

The panel meets again on 7 January at 16:00, two hours after the last of them is due, to check the evidence. Evidence for all five gives a go. If it is missing for one of them, the answer is no-go: the sale does not open as planned, and the head of engineering decides what happens instead ([Go/No-Go Rule](#sec-go_no_go)).

This document follows [AWS Well-Architected Framework](https://aws.amazon.com/architecture/well-architected/) and [Google SRE production readiness review](https://sre.google/sre-book/evolving-sre-engagement-model/). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-go_no_go"></a>

# Go/No-Go Rule

The rule was agreed before the review, so the result cannot bend it:

- **Go** if every `high` and `medium` item is `met`.
- **Go with conditions** if every `high` item is `met` or has an owner and a date before the sale, and the same holds for every `medium` item. The open `high` items are the conditions; an open `medium` item that misses its date becomes one too. On the eve of the sale each condition needs evidence attached.
- **No-go** in every other case, and also when a condition has no evidence on the eve.

A condition can name two ways to close it, as RE-06 does. It must do so before the eve, and each way needs its own evidence. After a no-go the head of engineering has two choices: move the start of the sale until the evidence exists, or open it with traffic capped at the gateway to a rate for which the missing evidence is not needed. The rate and the reason are written into this review. Opening at the full target with a condition open is not one of the choices.

`low` items never block the sale; they are tracked with owners and dates. The head of engineering signs the decision; security engineering can veto on any security item rated `high`.

<a id="sec-scope_and_service"></a>

# Scope and Service Description

The review covers order placement end to end as the sale exercises it: the storefront's backend for frontend, the Order service core with its Cart and Pricing, Ordering, Payment and Customer modules, the broker, the ordering database and the catalogue cache. Two features have joined the core since last year and share its instances and database: saved carts, which every signed-in customer has had since 3 November, and the order assistant, which reaches its last market today. Their load on the sale is in scope; their own quality is reviewed in their cases. The payment provider's own systems are out of scope. What its limits and faults do to our customers is in scope.

The sale's targets come from the business plan: three times last year's peak of about 500 placements per second, so about 1,500, with a placement p99 of 800 milliseconds [1]. The objective is divided into budgets along the request path, each owned by the team that owns the component:

**Table 1.** Latency budgets for order placement at the sale target

| Component | Budget (ms) | Owner |
| :--- | ---: | :--- |
| Backend for frontend | 100 | Storefront team |
| API adapter and validation | 50 | Ordering team |
| Final price quote | 150 | Catalogue team |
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
| Reliability | Provider slowdown, provider limit, history shedding, saga timeouts, database restore, hot stock rows |
| Performance efficiency | Stress and soak tests, budgets per component, the capacity model and pre-set instance counts |
| Cost optimization | Telemetry cost at three times peak; scale-down after the sale |
| Sustainability | Load-test environments switched off when idle |

Statuses are `met`, `partial`, `not-met` or `n/a`; risks are `high`, `medium` or `low`.

<a id="sec-capacity"></a>

## Capacity

Pool sizes and instance counts come from a capacity model built from measured service times and Little's law [6]. Order placement needs about 25 milliseconds of database time per request; at 1,500 placements per second that is about 38 busy connections on average. The stress test confirmed the model within ten percent [6].

The features that are new since last year add to that. [Table 3](#tbl-connections) counts them, with assumed rates [3].

<a id="tbl-connections"></a>**Table 3.** Database connections needed by requests at the sale's peak

| Load at the peak | Rate | Database time | Busy connections |
| :--- | ---: | ---: | ---: |
| Order placement | 1,500 per second | 25 ms | 38 |
| Open cart pages, 15,000, each read every 3 seconds | 5,000 per second | 1 ms | 5 |
| Order assistant, two reads per question | 40 questions per second | 4 ms | Under 1 |
| **Total** | | | **44** |

Twelve instances with six connections each give 72 for these requests. Message consumers and jobs have a separate pool of three per instance, 36 in all. Together that is 108 of the database's 150.

The consumers do the work behind the queue: saga steps, payment records and outbox rows. In the stress test they used about 12 milliseconds of database time per order [3]. At 1,600 authorizations per second, the higher limit of RE-06, that is about 19 busy connections of the 36. The pool would become the limit only above 22 milliseconds per order, and the test that closes RE-06 checks this at the full rate.

A question to the assistant takes about three seconds, almost all of it in the model. It holds no database connection meanwhile, and at most 20 model calls run per instance, so a slow model cannot take capacity from placement. The model is not part of the stress test; a stub answered after three seconds, and the provider's quota was confirmed separately by the platform team.

Instance counts are set to the model's figure for the expected peak a day before the sale rather than left to autoscaling alone, because scaling up takes minutes and the first minutes of the sale are the busiest [1].

<a id="sec-provider_limit"></a>

## The payment provider's limit

The provider accepts at most 600 authorizations per second [7]. The sale target is 1,500 orders per second. Placement is not affected: the customer receives the order number first and the payment is authorized afterwards, from a queue. The queue is where the difference builds up. [Table 4](#tbl-provider) assumes that the opening rate lasts ten minutes and then falls to 300 orders per second [3].

<a id="tbl-provider"></a>**Table 4.** Authorizations waiting at the sale's opening

| | Limit stays at 600 | Temporary limit of 1,600 |
| :--- | ---: | ---: |
| Orders waiting for authorization after ten minutes | (1,500 − 600) × 600 s = 540,000 | None beyond normal processing |
| Wait of the last order of the peak | 540,000 ÷ 600 = 900 s, 15 minutes | Seconds |
| Time until the queue is empty again | 540,000 ÷ (600 − 300) = 1,800 s, 30 minutes | Not applicable |

With the ordinary limit, hundreds of thousands of customers would wait up to a quarter of an hour to learn whether their payment went through. Many would contact support or order again, and the alert on orders older than fifteen minutes would fire although nothing was broken. Finance has therefore asked the provider for 1,600 authorizations per second in the week of the sale.

RE-06 closes in one of two ways, and both are prepared in parallel so that it closes on 22 December whatever the provider answers.

<a id="tbl-re06"></a>**Table 5.** Evidence that closes RE-06

| Way to close RE-06 | Evidence | Who signs |
| :--- | :--- | :--- |
| Higher limit | The provider's written confirmation of 1,600 per second for the week of the sale; a test in which Payment's consumers send at that rate to the simulated provider within their 36 database connections | Finance systems lead |
| Fallback at 600 | The order page and the e-mail, ready to say that the confirmation may take up to 30 minutes; the alert on old orders set to 30 minutes for the day; a briefing that support has received | Head of engineering, who accepts the wait for the customers |

With the fallback in place, the sale can open at the full target, because placement does not depend on the provider's limit. More customers would also ask the assistant where their payment is. Its answer comes from the order's state, so above 20 calls per instance it gives the standard status message instead of a model's answer.

<a id="sec-results_by_pillar"></a>

# Results by Pillar

<a id="tbl-readiness-summary"></a>**Table 6.** Results by pillar

| Pillar | Items | Met | Partial | Not met | % met |
| :--- | ---: | ---: | ---: | ---: | ---: |
| Operational excellence | 6 | 4 | 2 | 0 | 66.7% |
| Security | 3 | 2 | 1 | 0 | 66.7% |
| Reliability | 6 | 4 | 2 | 0 | 66.7% |
| Performance efficiency | 6 | 5 | 1 | 0 | 83.3% |
| Cost optimization | 2 | 1 | 1 | 0 | 50.0% |
| Sustainability | 1 | 1 | 0 | 0 | 100.0% |
| **Total** | **24** | **17** | **7** | **0** | **70.8%** |

Performance efficiency is the strongest pillar: the stress test, the soak test and the budget tests all pass, and the capacity model matched the measurement. Reliability has two open items, and each depends on someone outside engineering. The sharding protects only the items on merchandising's list, and the higher limit needs the provider's agreement; only its fallback is in our own hands. Operational excellence depends on people more than on code: every switch must have a named person who may use it, and the rota must be complete.

<a id="sec-open_items"></a>

# Open Items and Conditions

<a id="tbl-readiness-open-items"></a>**Table 7.** Open items and conditions

| ID | Pillar | Question | Status | Risk | Owner | Due |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| OE-04 | Operational excellence | Is each degradation switch rehearsed, with the person who may use it named in the runbook? | Partial | High | Storefront team | 2025-12-22 |
| SE-03 | Security | Are rate limits and bot protection set for the sale's expected traffic? | Partial | High | Storefront team | 2025-12-29 |
| RE-05 | Reliability | Are sharded stock rows rebalanced for the sale's best-selling items? | Partial | High | Ordering team | 2025-12-22 |
| RE-06 | Reliability | Can payments be authorized at the sale's target rate, or is the fallback for a longer confirmation ready and signed? | Partial | High | Finance systems lead | 2025-12-22 |
| PE-05 | Performance efficiency | Are instance counts and scaling limits set to the capacity model's figure a day before the sale? | Partial | High | Platform team | 2026-01-07 |
| OE-05 | Operational excellence | Is the sale-day rota staffed with an incident commander and a person per team? | Partial | Medium | Head of engineering | 2025-12-29 |
| CO-02 | Cost optimization | Are the extra instances scaled back within a day after the sale? | Partial | Low | Platform team | 2026-01-09 |

The high-risk open items are the conditions of the sale. The medium one, the rota, closes on its date. The low one can only be closed after the sale.

<a id="sec-rollback"></a>

# Rollback and Launch Plan

The sale is not a release: the code is frozen from two days before. Its "rollback" is a set of switches, each rehearsed in the stress test [1]. The table names who may use each one. The history limits are the exception: their approver is still to be named, which is why OE-04 is open.

| Step | When | Switch or action | Who may use it |
| :--- | :--- | :--- | :--- |
| Scale to the model's figure | Day before, 14:00 | Instance counts and scaling limits raised | Platform team on call |
| Sale opens | 2026-01-08, 08:00 | Watch placement rate and p99 per component on the sale dashboard | Incident commander |
| Placement p99 above 800 ms for 5 minutes | Any time | Turn off recommendations | Storefront team on call |
| Still above objective | Any time | Lengthen the cart page's refresh from 3 to 30 seconds, which cuts its reads from 5,000 to 500 per second | Storefront team on call |
| Assistant slow, over its budget or taking capacity | Any time | Kill switch: the assistant gives only the standard order-status message | Ordering team on call |
| Still above objective | Any time | Lower the history page's limits; history shedding already runs automatically | To be named (OE-04) |
| Oldest order waiting for payment above 5 minutes | Any time | Show the longer confirmation time on the order page; call the provider's sale-day contact | Ordering team on call |
| Errors above 1% for 5 minutes | Any time | Cap traffic at the gateway to the last rate at which errors stayed below 1%, and never above the stress-tested 1,500 per second; queue page for the excess | Incident commander |
| Stand-down | 2026-01-09, 10:00 | Scale back; lift the freeze | Platform team |

The gateway cap is the last switch because it turns customers away; it is used only when placement itself is at risk.

<a id="sec-sign_off"></a>

# Sign-off

The panel signs the decision once each high-risk condition has evidence attached. The review is repeated before every planned peak whose target exceeds the last stress-tested load.

| Role | Decision |
| :--- | :--- |
| Head of engineering | Go with conditions |
| Ordering team's software architect | Go with conditions; RE-05 owned, RE-06 tracked with finance |
| Storefront team lead | Go with conditions; OE-04 and SE-03 owned |
| Platform team lead | Go with conditions; PE-05 owned |
| Security engineering | Go with conditions; no veto if SE-03 closes on its date |

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 19.6: Preparing checkout for the annual sale*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch19-performance-concurrency.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 20.6: Making order placement observable*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch20-observability-operability.qmd
3. DocForge software architecture examples (2026). *Annual sale case: illustrative assumptions (cases/annual-sale/assumptions.yaml)*.
4. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 16.7: Performance testing*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch16-testable-architecture.qmd
5. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 15.7: Making order placement resilient*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch15-distributed-workflows-resilience.qmd
6. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 19.1.5: Capacity models*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch19-performance-concurrency.qmd
7. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 1.6: Framing the architecture of the Order service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch01-software-architecture-foundations.qmd
