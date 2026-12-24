---
title: "Quality Scenarios: The Order Service"
subtitle: "Utility tree, scenarios, tactics and fitness functions, and what the first campaign showed"
doc_type: "quality-scenarios"
system: "Order service"
version: "1.2.0"
status: "Approved"
owner: "Ordering team"
language: "en"
date: "2024-11-22"
data:
  scenarios: "data/scenarios.csv"
document_control:
  version: "1.2.0"
  status: "Approved"
  owner: "Ordering team"
  reviewers:
    - "Operations engineer"
    - "Payment module owner"
    - "Security engineering"
  approvers:
    - "Head of engineering"
  history:
    - version: "1.0.0"
      date: "2024-06-24"
      author: "Ordering team"
      changes: "Four scenarios, one per ranked characteristic, with tactics"
    - version: "1.1.0"
      date: "2024-10-18"
      author: "Ordering team"
      changes: "Quality review before the first campaign: nine scenarios with figures, a fitness function per scenario and the parameters on record"
    - version: "1.2.0"
      date: "2024-11-22"
      author: "Ordering team"
      changes: "Results of the first campaign and the actions that follow from it"
---

# Business Drivers {#sec-business_drivers}

Two campaigns a year produce most of the margin, and the first one after release, in November 2024, put the Order service at five times its ordinary load: about 500 order submissions per second in the busiest minutes, against about 100 in the busiest minute of an ordinary day [@swa-handbook-a7]. The old checkout had charged 212 orders that it never recorded when a slow payment provider filled its threads [@order-handbook-15-7], and eleven incidents in a year came from order status set in several code paths [@order-handbook-9-7]. The team therefore ranked four characteristics: integrity, availability, performance and modifiability.

The document serves three decisions. The ordering team uses it to choose what to test before a campaign, the operations engineer to know which figure means trouble, and the head of engineering to clear the service for the campaign. The architecture description lists the same nine scenarios in its section 10; the ratings, the tactics, the fitness functions and the campaign's results are kept here.

<!-- standards -->

# Utility Tree {#sec-utility_tree}

Nine scenarios sit under four ISO/IEC 25010:2023 characteristics: functional suitability, reliability, performance efficiency and maintainability. What the team calls integrity is recorded as functional correctness. The standard uses the word integrity for protection against unauthorized modification, a sub-characteristic of security, and a double charge is a wrong result of an authorized request. Five scenarios are rated high importance; QS-03 and QS-05 are also hard to achieve and drive the architecture [@order-assumptions].

<!-- utility-tree -->

# Quality Attribute Scenarios {#sec-scenarios}

Each scenario states its six parts with figures the team could test [@order-handbook-3-8]. Normal load was measured at about 100 submissions per second, so five times normal load is the 500 per second of QS-05 [@swa-handbook-a7]. Both figures are rates of the busiest minute, the one in which an offer opens. Over a whole ordinary day the average is about one order a second, 82,000 in all [@order-assumptions]. QS-04 uses that profile.

<!-- scenario-catalog -->

# Tactics {#sec-tactics}

Each tactic names the scenario it serves and the cost the team accepted for it [@order-handbook-3-8].

| Scenario | Tactics chosen | Cost accepted |
| --- | --- | --- |
| QS-01 | Idempotency key; transaction with outbox | One stored key per attempt; an outbox relay to operate |
| QS-02 | Version check on save; one reload and re-run | A command can fail twice and be returned as retryable |
| QS-03 | Timeout; circuit breaker; degraded acceptance | Orders wait in `PAYMENT_PENDING`; a reconciliation job |
| QS-04 | Outbox in the order's transaction; relay with a stored position | The outbox grows for as long as the broker is away: about 10,000 orders in the busiest hour of an ordinary day. The drain test uses 360,000 rows, an hour at the rate of the busiest minute |
| QS-05 | Stateless acceptance; bounded pools; recommendations off the path | Recommendations may be missing at peak |
| QS-06 | Circuit breaker and fallback per optional dependency | Points and recommendations appear late or not at all during a failure |
| QS-07, QS-09 | Port and adapter; contract tests | Mapping code and a fake to maintain |
| QS-08 | Tax plug-in per market behind one interface | A market whose rules do not fit the interface forces a change to every plug-in |

: Tactics and their accepted cost {#tbl-tactics}

The tactics depend on numbers, and each number is recorded with its reason [@order-handbook-3-8]:

- The payment call times out after 1.5 seconds, above the provider's measured p99 of 0.9 seconds and inside the 3-second deadline of the whole request [@order-handbook-3-8].
- The circuit breaker opens when half of at least twenty calls in ten seconds fail, and tests the provider again after thirty seconds [@order-handbook-3-8].
- Reconciliation queries the provider for pending orders every five minutes [@order-handbook-3-8].

The first two values explain how QS-03 and QS-05 hold together. With the provider silent, every authorization would occupy a consumer for 1.5 seconds; at 500 orders a second that is about 750 calls waiting at any moment. The breaker cuts this after ten seconds, and the orders wait in the database, where they cost a row each. Each value lives in named configuration that links to this record, so a change to it is reviewed against the scenario it serves.

The hour that QS-03 allows after recovery depends on a number the team does not control, the provider's limit of 600 authorizations per second [@order-handbook-1-6]. Fifteen minutes at 500 orders a second leave 450,000 orders waiting. If new orders then arrive at 300 a second, 300 calls a second remain for the backlog and it is gone in 25 minutes; captures wait until then. At 475 a second it takes the full hour, and at 500 it takes 75 minutes. The scenario therefore names the load after recovery. A campaign planned to stay above 300 a second beyond its opening minutes needs a higher quota from the provider first [@order-assumptions].

# Fitness Functions {#sec-fitness_functions}

Every scenario has a fitness function, and all of them run without a person. Before the campaign they found two defects. The first run of the fault-injection test for QS-03 failed: a retry in the reconciliation job generated a new attempt identifier instead of reusing the stored one, which would have broken QS-01 [@order-handbook-3-8]. The defect was fixed and the test kept as a regression guard. The load test for QS-05 exposed a connection pool sized for the old peak; the pool is now set from the capacity model [@order-handbook-3-8].

<!-- fitness-functions -->

# Trade-offs and Sensitivity Points {#sec-tradeoffs}

- **Price cache against integrity.** A cache of product prices would have helped QS-05 but allowed an order to be priced with a stale promotion. The team rejected it and precomputed the price list when a promotion changes [@order-handbook-3-8].
- **Degraded acceptance against immediate confirmation.** QS-03 keeps acceptance fast by holding orders in `PAYMENT_PENDING`. The acknowledgment objective does not measure how long the customer then waits for the confirmation, so the age of pending orders has its own alert.
- **The payment timeout is a sensitivity point.** A longer timeout holds consumer threads at peak; a shorter one sends slow but successful payments to reconciliation, where they wait up to five minutes.
- **The breaker's threshold is a sensitivity point.** Below twenty calls in ten seconds it never opens, so at night a silent provider is met by timeouts alone. The team accepted this, because the few orders affected are resolved by reconciliation.

Three tactics were considered and not adopted [@order-handbook-3-8]. Retrying the payment call inside the request multiplies load on a provider that is already struggling. A second provider as an automatic fallback needed a second contract and reconciliation process; it is recorded as a later option. Queuing submissions before acceptance would have delayed the order identifier and broken the acknowledgment measure.

# Results {#sec-results}

The campaign ran in November 2024. Payment had a partial outage of twelve minutes, which tested three scenarios in production [@order-handbook-3-8].

| Scenario | Predicted | Observed in the campaign |
| --- | --- | --- |
| QS-01 | At most one authorization per attempt | No duplicate charge among the orders that waited |
| QS-03 | Every pending order final within one hour of recovery | 3,100 orders waited in `PAYMENT_PENDING`; reconciliation completed them within forty minutes |
| QS-05 | Acknowledgment within its objective at peak | Order acceptance stayed within its objective, also during the outage |

: What the campaign showed {#tbl-campaign}

The 3,100 orders are few for twelve minutes at campaign load, because the outage was partial and most authorizations still succeeded. They took up to forty minutes because their outcome was unknown, not because of the provider's limit: each waited for the five-minute status query, and some queries failed too while the provider recovered. QS-03 has therefore been proved for a full failure only in the fault-injection test. The review found no tactic without a scenario. It found one quality without a scenario or a tactic, the latency of product search at peak, and put it on the backlog of the performance work [@order-handbook-3-8].

| Action after the campaign | Owner | Due |
| --- | --- | --- |
| Write a scenario for search latency at peak, with the catalogue team | Ordering architect | 2024-12-13 |
| Run the fault-injection test with a partial failure as well as a full one, including status queries that fail | Ordering team | 2024-12-06 |
| Add the number of orders resolved by reconciliation per run to the dashboard | Payment module owner | 2024-12-06 |

: Actions, with assumed owners and dates [@order-assumptions] {#tbl-actions}
