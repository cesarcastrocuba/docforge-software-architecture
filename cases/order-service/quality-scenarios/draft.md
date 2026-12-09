---
title: "Quality Scenarios: The Order Service"
subtitle: "Utility tree, scenarios, tactics and fitness functions before the first campaign"
doc_type: "quality-scenarios"
system: "Order service"
version: "1.1.0"
status: "Approved"
owner: "Ordering team"
language: "en"
date: "2026-12-09"
data:
  scenarios: "data/scenarios.csv"
document_control:
  version: "1.1.0"
  status: "Approved"
  owner: "Ordering team"
  reviewers:
    - "Operations engineer"
    - "Payments team lead"
    - "Security engineering"
  approvers:
    - "Head of engineering"
  history:
    - version: "1.0.0"
      date: "2026-12-01"
      author: "Ordering team"
      changes: "Four scenarios, one per ranked characteristic, with tactics"
    - version: "1.1.0"
      date: "2026-12-09"
      author: "Ordering team"
      changes: "Nine scenarios with figures, a fitness function per scenario and the parameters on record"
---

# Business Drivers {#sec-business_drivers}

Two campaigns a year produce most of the margin, and the first one after release puts the Order service at five times its ordinary load: about 500 order submissions per second against about 100 on an ordinary day [@swa-handbook-a7]. The old checkout lost 212 orders when a slow payment provider filled its threads, and eleven incidents in a year came from order status set in several code paths [@order-handbook-a1]. The team therefore ranked four characteristics: integrity, availability, modifiability and performance [@order-handbook-3-8].

This document states those characteristics as scenarios a test can check. The architecture description keeps the quality tree in its section 10; this document adds the ratings, the tactics and the fitness function that protects each scenario.

<!-- standards -->

# Utility Tree {#sec-utility_tree}

Nine scenarios sit under three ISO/IEC 25010:2023 characteristics. Integrity, which the team ranked first, is recorded as functional correctness, because a double charge is a wrong result, not a security breach. Five scenarios are rated high importance; QS-03 and QS-05 are also hard to achieve and drive the architecture [@order-assumptions].

<!-- utility-tree -->

# Quality Attribute Scenarios {#sec-scenarios}

Each scenario states its six parts with figures the team could test [@order-handbook-3-8]. Normal load was measured at about 100 submissions per second, so five times normal load is the 500 per second of QS-05 [@swa-handbook-a7].

<!-- scenario-catalog -->

# Tactics {#sec-tactics}

Each tactic names the scenario it serves and the cost the team accepted for it [@order-handbook-3-8].

| Scenario | Tactics chosen | Cost accepted |
| --- | --- | --- |
| QS-01 | Idempotency key; transaction with outbox | One stored key per attempt; an outbox relay to operate |
| QS-03 | Timeout; circuit breaker; degraded acceptance | Orders wait in `PAYMENT_PENDING`; a reconciliation job |
| QS-05 | Stateless acceptance; bounded pools; recommendations off the path | Recommendations may be missing at peak |
| QS-07 | Port and adapter; contract tests | Mapping code and a fake to maintain |

: Tactics and their accepted cost {#tbl-tactics}

The tactics depend on numbers, and each number is recorded with its reason [@order-handbook-3-8]:

- The payment call times out after 1.5 seconds, above the provider's measured p99 of 0.9 seconds and inside the 3-second deadline of the whole request [@order-handbook-3-8].
- The circuit breaker opens when half of at least twenty calls in ten seconds fail, and tests the provider again after thirty seconds [@order-handbook-3-8].
- Reconciliation queries the provider for pending orders every five minutes [@order-handbook-3-8].

Each value lives in named configuration that links to this record, so a change to it is reviewed against the scenario it serves.

# Fitness Functions {#sec-fitness_functions}

Every scenario has a fitness function, and all of them run without a person. The first run of the fault-injection test for QS-03 failed: a retry in the reconciliation job generated a new attempt identifier instead of reusing the stored one, which would have broken QS-01 [@order-handbook-3-8]. The defect was fixed and the test kept as a regression guard. The load test for QS-05 exposed a connection pool sized for the old peak; the pool is now set from the capacity model [@order-handbook-3-8].

<!-- fitness-functions -->

# Trade-offs and Sensitivity Points {#sec-tradeoffs}

- **Price cache against integrity.** A cache of product prices would have helped QS-05 but allowed an order to be priced with a stale promotion. The team rejected it and precomputed the price list when a promotion changes [@order-handbook-3-8].
- **Degraded acceptance against immediate confirmation.** QS-03 keeps acceptance fast by holding orders in `PAYMENT_PENDING`; the customer may wait for confirmation, which the acknowledgment objective does not measure.
- **The payment timeout is a sensitivity point** for QS-03 and QS-05 together: a longer timeout holds threads at peak, a shorter one sends more orders to reconciliation.

Three tactics were considered and not adopted [@order-handbook-3-8]. Retrying the payment call inside the request multiplies load on a provider that is already struggling. A second provider as an automatic fallback needed a second contract and reconciliation process; it is recorded as a later option. Queuing submissions before acceptance would have delayed the order identifier and broken the acknowledgment measure.

# Results {#sec-results}

During the campaign, Payments had a twelve-minute partial outage. Order acceptance stayed within its objective, 3,100 orders waited in `PAYMENT_PENDING`, and reconciliation completed them within forty minutes with no duplicate charge [@order-handbook-3-8]. The review found one scenario without a tactic, peak search latency, which was added to the backlog for the performance work.
