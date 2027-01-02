# Quality Scenarios: The Order Service

*Utility tree, scenarios, tactics and fitness functions, and what the first campaign showed*

2024-11-22
<a id="sec-business_drivers"></a>

# Business Drivers

Two campaigns a year produce most of the margin, and the first one after release, in November 2024, put the Order service at five times its ordinary load: about 500 order submissions per second in the busiest minutes, against about 100 in the busiest minute of an ordinary day [1]. The old checkout had charged 212 orders that it never recorded when a slow payment provider filled its threads [2], and eleven incidents in a year came from order status set in several code paths [3]. The team therefore ranked four characteristics: integrity, availability, performance and modifiability.

The document serves three decisions. The ordering team uses it to choose what to test before a campaign, the operations engineer to know which figure means trouble, and the head of engineering to clear the service for the campaign. The architecture description lists the same nine scenarios in its section 10; the ratings, the tactics, the fitness functions and the campaign's results are kept here.

This document follows [ISO/IEC 25010:2023, Product quality model](https://www.iso.org/standard/78176.html), [SEI ATAM utility tree (CMU/SEI-2000-TR-004) and Quality Attribute Workshop (CMU/SEI-2003-TR-016)](https://www.sei.cmu.edu/library/) and Bass, Clements and Kazman, Software Architecture in Practice, 4th edition (2021). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-utility_tree"></a>

# Utility Tree

Nine scenarios sit under four ISO/IEC 25010:2023 characteristics: functional suitability, reliability, performance efficiency and maintainability. What the team calls integrity is recorded as functional correctness. The standard uses the word integrity for protection against unauthorized modification, a sub-characteristic of security, and a double charge is a wrong result of an authorized request. Five scenarios are rated high importance; QS-03 and QS-05 are also hard to achieve and drive the architecture [4].

<a id="tbl-utility-tree"></a>**Table 1.** Utility tree (importance, difficulty)

| Attribute | Refinement | ID | Scenario | Rating |
| :--- | :--- | :--- | :--- | :--- |
| **Functional suitability** | Correctness: concurrent commands | QS-02 | A callback and a cancellation arrive within milliseconds → The first save wins; the other command is re-run on the new version → The order ends cancelled with 1 void in both orders of arrival; version conflicts below 1 in 10000 commands | (H,M) |
|   | Correctness: one charge per attempt | QS-01 | The same authorization request arrives twice → The second request finds the attempt and changes nothing → At most 1 authorization per payment_attempt_id against the provider's records | (H,M) |
| **Performance efficiency** | Optional dependencies | QS-06 | Become unavailable → Optional calls fall back and the order continues → p99 acknowledgment still within 2 s | (M,L) |
|   | Peak throughput | QS-05 | 500 order submissions per second → Orders are acknowledged → p99 acknowledgment within 2 s | (H,H) |
| **Reliability** | Availability: broker outage | QS-04 | The broker is unavailable for 1 hour → Orders are acknowledged and the outbox drains when the broker returns → 0 acknowledged orders without their event | (H,M) |
|   | Availability: payment provider down | QS-03 | No response for up to 15 minutes → Orders are accepted and held in PAYMENT_PENDING → p99 acknowledgment within 2 s; every pending order final within 1 hour of recovery | (H,H) |
| **Maintainability** | Modifiability: new market | QS-08 | Opens a market with its own tax rules → A tax plug-in and configuration are added → 0 changes outside Pricing's plug-in folder | (M,L) |
|   | Modifiability: new payment provider | QS-07 | Asks for a second payment provider → A new adapter and its contract fixtures are added → 0 changes in any domain or application package | (M,M) |
|   | Testability: core suite | QS-09 | Runs the core test suite → The suite runs with fakes and no infrastructure → Completes in under 1 minute | (M,L) |

<a id="sec-scenarios"></a>

# Quality Attribute Scenarios

Each scenario states its six parts with figures the team could test [5]. Normal load was measured at about 100 submissions per second, so five times normal load is the 500 per second of QS-05 [1]. Both figures are rates of the busiest minute, the one in which an offer opens. Over a whole ordinary day the average is about one order a second, 82,000 in all [4]. QS-04 uses that profile.

<a id="tbl-scenario-stimulus"></a>**Table 2.** Scenarios: source, stimulus, artifact and environment

| ID | Source | Stimulus | Artifact | Environment |
| :--- | :--- | :--- | :--- | :--- |
| QS-03 | Payment provider | No response for up to 15 minutes | Order-acceptance path | Campaign peak of 500 submissions per second during the outage; at most 300 after it |
| QS-05 | Customers | 500 order submissions per second | Order API | Campaign peak |
| QS-01 | Payment provider or client | The same authorization request arrives twice | Payment module | Normal operation |
| QS-02 | Payment callback and customer | A callback and a cancellation arrive within milliseconds | Order aggregate | Campaign load |
| QS-04 | Infrastructure | The broker is unavailable for 1 hour | Order API and outbox relay | Ordinary day |
| QS-07 | Business | Asks for a second payment provider | Payment module | Development time |
| QS-06 | Loyalty or Recommendations | Become unavailable | Checkout path | Campaign peak |
| QS-08 | Business | Opens a market with its own tax rules | Cart and Pricing module | Development time |
| QS-09 | Developer | Runs the core test suite | Core deployable unit | Developer machine |

<a id="tbl-scenario-response"></a>**Table 3.** Scenarios: response and response measure

| ID | Response | Response measure | Rating |
| :--- | :--- | :--- | :--- |
| QS-03 | Orders are accepted and held in PAYMENT_PENDING | p99 acknowledgment within 2 s; every pending order final within 1 hour of recovery | (H,H) |
| QS-05 | Orders are acknowledged | p99 acknowledgment within 2 s | (H,H) |
| QS-01 | The second request finds the attempt and changes nothing | At most 1 authorization per payment_attempt_id against the provider's records | (H,M) |
| QS-02 | The first save wins; the other command is re-run on the new version | The order ends cancelled with 1 void in both orders of arrival; version conflicts below 1 in 10000 commands | (H,M) |
| QS-04 | Orders are acknowledged and the outbox drains when the broker returns | 0 acknowledged orders without their event | (H,M) |
| QS-07 | A new adapter and its contract fixtures are added | 0 changes in any domain or application package | (M,M) |
| QS-06 | Optional calls fall back and the order continues | p99 acknowledgment still within 2 s | (M,L) |
| QS-08 | A tax plug-in and configuration are added | 0 changes outside Pricing's plug-in folder | (M,L) |
| QS-09 | The suite runs with fakes and no infrastructure | Completes in under 1 minute | (M,L) |

<a id="sec-tactics"></a>

# Tactics

Each tactic names the scenario it serves and the cost the team accepted for it [5].

<a id="tbl-tactics"></a>**Table 4.** Tactics and their accepted cost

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

The tactics depend on numbers, and each number is recorded with its reason [5]:

- The payment call times out after 1.5 seconds, above the provider's measured p99 of 0.9 seconds and inside the 3-second deadline of the whole request [5].
- The circuit breaker opens when half of at least twenty calls in ten seconds fail, and tests the provider again after thirty seconds [5].
- Reconciliation queries the provider for pending orders every five minutes [5].

The first two values explain how QS-03 and QS-05 hold together. With the provider silent, every authorization would occupy a consumer for 1.5 seconds; at 500 orders a second that is about 750 calls waiting at any moment. The breaker cuts this after ten seconds, and the orders wait in the database, where they cost a row each. Each value lives in named configuration that links to this record, so a change to it is reviewed against the scenario it serves.

The hour that QS-03 allows after recovery depends on a number the team does not control, the provider's limit of 600 authorizations per second [6]. Fifteen minutes at 500 orders a second leave 450,000 orders waiting. If new orders then arrive at 300 a second, 300 calls a second remain for the backlog and it is gone in 25 minutes; captures wait until then. At 475 a second it takes the full hour, and at 500 it takes 75 minutes. The scenario therefore names the load after recovery. A campaign planned to stay above 300 a second beyond its opening minutes needs a higher quota from the provider first [4].

<a id="sec-fitness_functions"></a>

# Fitness Functions

Every scenario has a fitness function, and all of them run without a person. Before the campaign they found two defects. The first run of the fault-injection test for QS-03 failed: a retry in the reconciliation job generated a new attempt identifier instead of reusing the stored one, which would have broken QS-01 [5]. The defect was fixed and the test kept as a regression guard. The load test for QS-05 exposed a connection pool sized for the old peak; the pool is now set from the capacity model [5].

<a id="tbl-fitness-functions"></a>**Table 5.** Fitness functions

| ID | Fitness function | Automated | Measure it protects |
| :--- | :--- | :--- | :--- |
| QS-03 | Nightly fault-injection test: Payment fails for 15 minutes and the simulator then applies the provider's limit of 600 calls per second | Yes | p99 acknowledgment within 2 s; every pending order final within 1 hour of recovery |
| QS-05 | Nightly load test at the design peak | Yes | p99 acknowledgment within 2 s |
| QS-01 | Idempotency test in every build | Yes | At most 1 authorization per payment_attempt_id against the provider's records |
| QS-02 | Concurrent callback and cancellation test in every build; conflict rate in the nightly load test | Yes | The order ends cancelled with 1 void in both orders of arrival; version conflicts below 1 in 10000 commands |
| QS-04 | Outbox drain test: broker stopped until 360000 rows wait | Yes | 0 acknowledged orders without their event |
| QS-07 | Architecture test in every build; provider contract tests | Yes | 0 changes in any domain or application package |
| QS-06 | Load test with optional dependencies stubbed down | Yes | p99 acknowledgment still within 2 s |
| QS-08 | Architecture test on the plug-in boundary in every build | Yes | 0 changes outside Pricing's plug-in folder |
| QS-09 | Build-time budget on the core suite | Yes | Completes in under 1 minute |

<a id="sec-tradeoffs"></a>

# Trade-offs and Sensitivity Points

- **Price cache against integrity.** A cache of product prices would have helped QS-05 but allowed an order to be priced with a stale promotion. The team rejected it and precomputed the price list when a promotion changes [5].
- **Degraded acceptance against immediate confirmation.** QS-03 keeps acceptance fast by holding orders in `PAYMENT_PENDING`. The acknowledgment objective does not measure how long the customer then waits for the confirmation, so the age of pending orders has its own alert.
- **The payment timeout is a sensitivity point.** A longer timeout holds consumer threads at peak; a shorter one sends slow but successful payments to reconciliation, where they wait up to five minutes.
- **The breaker's threshold is a sensitivity point.** Below twenty calls in ten seconds it never opens, so at night a silent provider is met by timeouts alone. The team accepted this, because the few orders affected are resolved by reconciliation.

Three tactics were considered and not adopted [5]. Retrying the payment call inside the request multiplies load on a provider that is already struggling. A second provider as an automatic fallback needed a second contract and reconciliation process; it is recorded as a later option. Queuing submissions before acceptance would have delayed the order identifier and broken the acknowledgment measure.

<a id="sec-results"></a>

# Results

The campaign ran in November 2024. Payment had a partial outage of twelve minutes, which tested three scenarios in production [5].

<a id="tbl-campaign"></a>**Table 6.** What the campaign showed

| Scenario | Predicted | Observed in the campaign |
| --- | --- | --- |
| QS-01 | At most one authorization per attempt | No duplicate charge among the orders that waited |
| QS-03 | Every pending order final within one hour of recovery | 3,100 orders waited in `PAYMENT_PENDING`; reconciliation completed them within forty minutes |
| QS-05 | Acknowledgment within its objective at peak | Order acceptance stayed within its objective, also during the outage |

The 3,100 orders are few for twelve minutes at campaign load, because the outage was partial and most authorizations still succeeded. They took up to forty minutes because their outcome was unknown, not because of the provider's limit: each waited for the five-minute status query, and some queries failed too while the provider recovered. QS-03 has therefore been proved for a full failure only in the fault-injection test. The review found no tactic without a scenario. It found one quality without a scenario or a tactic, the latency of product search at peak, and put it on the backlog of the performance work [5].

<a id="tbl-actions"></a>**Table 7.** Actions, with assumed owners and dates [4]

| Action after the campaign | Owner | Due |
| --- | --- | --- |
| Write a scenario for search latency at peak, with the catalogue team | Ordering architect | 2024-12-13 |
| Run the fault-injection test with a partial failure as well as a full one, including status queries that fail | Ordering team | 2024-12-06 |
| Add the number of orders resolved by reconciliation per run to the dashboard | Payment module owner | 2024-12-06 |

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.7: Reference figures and case index*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 15.7: Making order placement resilient*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch15-distributed-workflows-resilience.qmd
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 9.7: Modeling the Order aggregate*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch09-tactical-domain-modeling.qmd
4. DocForge software architecture examples (2026). *Order service case: illustrative assumptions (cases/order-service/assumptions.yaml)*.
5. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 3.8: Meeting the Order service's scenarios with tactics*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch03-quality-attribute-tactics.qmd
6. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 1.6: Framing the architecture of the Order service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch01-software-architecture-foundations.qmd
