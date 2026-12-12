# Quality Scenarios: The Order Service

*Utility tree, scenarios, tactics and fitness functions before the first campaign*

2026-12-09
<a id="sec-business_drivers"></a>

# Business Drivers

Two campaigns a year produce most of the margin, and the first one after release puts the Order service at five times its ordinary load: about 500 order submissions per second against about 100 on an ordinary day [1]. The old checkout lost 212 orders when a slow payment provider filled its threads, and eleven incidents in a year came from order status set in several code paths [2]. The team therefore ranked four characteristics: integrity, availability, modifiability and performance [3].

This document states those characteristics as scenarios a test can check. The architecture description keeps the quality tree in its section 10; this document adds the ratings, the tactics and the fitness function that protects each scenario.

This document follows [ISO/IEC 25010:2023, Product quality model](https://www.iso.org/standard/78176.html), [SEI ATAM utility tree (CMU/SEI-2000-TR-004) and Quality Attribute Workshop (CMU/SEI-2003-TR-016)](https://www.sei.cmu.edu/library/) and Bass, Clements and Kazman, Software Architecture in Practice, 4th edition (2021). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-utility_tree"></a>

# Utility Tree

Nine scenarios sit under three ISO/IEC 25010:2023 characteristics. Integrity, which the team ranked first, is recorded as functional correctness, because a double charge is a wrong result, not a security breach. Five scenarios are rated high importance; QS-03 and QS-05 are also hard to achieve and drive the architecture [4].

<a id="tbl-utility-tree"></a>**Table 1.** Utility tree (importance, difficulty)

| Attribute | Refinement | ID | Scenario | Rating |
| :--- | :--- | :--- | :--- | :--- |
| **Functional suitability** | Correctness: concurrent commands | QS-02 | A callback and a cancellation arrive within milliseconds → One command wins; the other is reloaded and decided by the rules → 0 invariants broken; version conflicts below 1 in 10000 commands | (H,M) |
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

Each scenario states its six parts with figures the team could test [3]. Normal load was measured at about 100 submissions per second, so five times normal load is the 500 per second of QS-05 [1].

<a id="tbl-scenario-stimulus"></a>**Table 2.** Scenarios: source, stimulus, artifact and environment

| ID | Source | Stimulus | Artifact | Environment |
| :--- | :--- | :--- | :--- | :--- |
| QS-03 | Payment provider | No response for up to 15 minutes | Order-acceptance path | Campaign peak of 500 submissions per second |
| QS-05 | Customers | 500 order submissions per second | Order API | Campaign peak |
| QS-01 | Payment provider or client | The same authorization request arrives twice | Payment module | Normal operation |
| QS-02 | Payment callback and customer | A callback and a cancellation arrive within milliseconds | Order aggregate | Campaign load |
| QS-04 | Infrastructure | The broker is unavailable for 1 hour | Order API and outbox relay | Normal operation |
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
| QS-02 | One command wins; the other is reloaded and decided by the rules | 0 invariants broken; version conflicts below 1 in 10000 commands | (H,M) |
| QS-04 | Orders are acknowledged and the outbox drains when the broker returns | 0 acknowledged orders without their event | (H,M) |
| QS-07 | A new adapter and its contract fixtures are added | 0 changes in any domain or application package | (M,M) |
| QS-06 | Optional calls fall back and the order continues | p99 acknowledgment still within 2 s | (M,L) |
| QS-08 | A tax plug-in and configuration are added | 0 changes outside Pricing's plug-in folder | (M,L) |
| QS-09 | The suite runs with fakes and no infrastructure | Completes in under 1 minute | (M,L) |

<a id="sec-tactics"></a>

# Tactics

Each tactic names the scenario it serves and the cost the team accepted for it [3].

<a id="tbl-tactics"></a>**Table 4.** Tactics and their accepted cost

| Scenario | Tactics chosen | Cost accepted |
| --- | --- | --- |
| QS-01 | Idempotency key; transaction with outbox | One stored key per attempt; an outbox relay to operate |
| QS-03 | Timeout; circuit breaker; degraded acceptance | Orders wait in `PAYMENT_PENDING`; a reconciliation job |
| QS-05 | Stateless acceptance; bounded pools; recommendations off the path | Recommendations may be missing at peak |
| QS-07 | Port and adapter; contract tests | Mapping code and a fake to maintain |

The tactics depend on numbers, and each number is recorded with its reason [3]:

- The payment call times out after 1.5 seconds, above the provider's measured p99 of 0.9 seconds and inside the 3-second deadline of the whole request [3].
- The circuit breaker opens when half of at least twenty calls in ten seconds fail, and tests the provider again after thirty seconds [3].
- Reconciliation queries the provider for pending orders every five minutes [3].

Each value lives in named configuration that links to this record, so a change to it is reviewed against the scenario it serves.

<a id="sec-fitness_functions"></a>

# Fitness Functions

Every scenario has a fitness function, and all of them run without a person. The first run of the fault-injection test for QS-03 failed: a retry in the reconciliation job generated a new attempt identifier instead of reusing the stored one, which would have broken QS-01 [3]. The defect was fixed and the test kept as a regression guard. The load test for QS-05 exposed a connection pool sized for the old peak; the pool is now set from the capacity model [3].

<a id="tbl-fitness-functions"></a>**Table 5.** Fitness functions

| ID | Fitness function | Automated | Measure it protects |
| :--- | :--- | :--- | :--- |
| QS-03 | Nightly fault-injection test with Payments failing for 15 minutes | Yes | p99 acknowledgment within 2 s; every pending order final within 1 hour of recovery |
| QS-05 | Nightly load test at the design peak | Yes | p99 acknowledgment within 2 s |
| QS-01 | Idempotency test in every build | Yes | At most 1 authorization per payment_attempt_id against the provider's records |
| QS-02 | Aggregate unit tests of the five invariants in every build | Yes | 0 invariants broken; version conflicts below 1 in 10000 commands |
| QS-04 | Outbox drain test with the broker stopped | Yes | 0 acknowledged orders without their event |
| QS-07 | Architecture test in every build; provider contract tests | Yes | 0 changes in any domain or application package |
| QS-06 | Load test with optional dependencies stubbed down | Yes | p99 acknowledgment still within 2 s |
| QS-08 | Architecture test on the plug-in boundary in every build | Yes | 0 changes outside Pricing's plug-in folder |
| QS-09 | Build-time budget on the core suite | Yes | Completes in under 1 minute |

<a id="sec-tradeoffs"></a>

# Trade-offs and Sensitivity Points

- **Price cache against integrity.** A cache of product prices would have helped QS-05 but allowed an order to be priced with a stale promotion. The team rejected it and precomputed the price list when a promotion changes [3].
- **Degraded acceptance against immediate confirmation.** QS-03 keeps acceptance fast by holding orders in `PAYMENT_PENDING`; the customer may wait for confirmation, which the acknowledgment objective does not measure.
- **The payment timeout is a sensitivity point** for QS-03 and QS-05 together: a longer timeout holds threads at peak, a shorter one sends more orders to reconciliation.

Three tactics were considered and not adopted [3]. Retrying the payment call inside the request multiplies load on a provider that is already struggling. A second provider as an automatic fallback needed a second contract and reconciliation process; it is recorded as a later option. Queuing submissions before acceptance would have delayed the order identifier and broken the acknowledgment measure.

<a id="sec-results"></a>

# Results

During the campaign, Payments had a twelve-minute partial outage. Order acceptance stayed within its objective, 3,100 orders waited in `PAYMENT_PENDING`, and reconciliation completed them within forty minutes with no duplicate charge [3]. The review found one scenario without a tactic, peak search latency, which was added to the backlog for the performance work.

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.7: Reference figures and case index*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/appendices/appendix-a-worked-cases.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.1: Reference design, the Order service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/appendices/appendix-a-worked-cases.qmd
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 3.8: Meeting the Order service's scenarios with tactics*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch03-quality-attribute-tactics.qmd
4. DocForge software architecture examples (2026). *Order service case: illustrative assumptions (cases/order-service/assumptions.yaml)*.
