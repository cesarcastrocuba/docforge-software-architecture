# Architecture Review: Saved Carts Across Devices

*Design review of RFC 0007 against the software design review checklist*

2025-09-11
<a id="sec-executive_summary"></a>

# Executive Summary

The storefront team proposed that saved carts follow the customer across web and mobile. The first version of its design stored the cart in the browser, synchronized it to a new `cart_sync` table in the `ordering` schema and let the mobile backend read that table directly [1]. The review, one hour with the checklist of the handbook's Appendix E, found three Major issues: cart data in a schema another module owns, a client backend that bypasses the module interface, and no rule for conflicting offline edits [2]. Each would have been a cross-team change after release.

**Verdict: approved after two revisions.** Version 2 of the RFC resolved all six findings of the first reading. The second reading found two more. The first was Major: to handle wrong clocks, version 2 replaced the time of any change more than five minutes old with its time of arrival, so an offline change from an hour ago would beat a newer change made online. Version 3 corrects the time instead, and the finding stays *mitigated* until the test for it passes in the pull request. The second, abandoned carts kept indefinitely, is low and open. Neither prevents the build from starting.

| Question the sponsor asked | Answer |
| :--- | :--- |
| Can the feature be built without another team's changes? | Yes, after revision: it reuses the Cart and Pricing module and needs no change in Ordering [1] |
| Will a customer lose an item they added? | No, by the merge rule, which is now stated and has a test planned for it |
| How fast will the other device see a change? | Within five seconds at p95, now a measured target |
| Will the price at checkout be right? | Yes: the cart stores no prices |

This document follows [SEI Architecture Tradeoff Analysis Method (ATAM)](https://www.sei.cmu.edu/library/atam-method-for-architecture-evaluation/), ISO/IEC/IEEE 42010:2022 and [ISO/IEC 25010:2023](https://www.iso.org/standard/78176.html). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-scope_and_method"></a>

# Scope and Method

The review was a lightweight design review: one hour, three reviewers, the RFC and the module map as evidence, and the handbook's design review checklist as the rule set [2]. The checklist is applied in the order a reviewer reads a design: purpose, structure, domain and data, contracts, quality. A change that adds a client to a module's data deserves the structure, data and contract groups in full.

The handbook classifies findings as Critical, Major, Minor or Optional. This record maps them to DocForge's severities: Major to high, Minor to medium or low by impact, and Optional to low. No finding was Critical.

| Step | Date | Participants |
| :--- | :--- | :--- |
| Read the RFC and the module map | 2025-09-02 | Reviewers |
| Review meeting, checklist walk-through | 2025-09-03, one hour | Reviewers and the storefront team |
| Second reading against RFC version 2 | 2025-09-10 | Lead reviewer |
| Check of version 3 and verdict | 2025-09-11 | Reviewers |

[Figure 1](#fig-proposed) shows the design as first proposed, with the two relations the review rejected.

<a id="fig-proposed"></a>

![As first proposed, the web client keeps the cart in the browser and synchronizes it through the web backend for frontend into a new cart_sync table in the ordering schema. The mobile backend for frontend reads the cart_sync table directly. The Cart and Pricing module, which owns carts, is not involved; Ordering's schema now holds data it does not own.](draft_files/diagram-1.svg)

Figure 1. Component diagram: Saved carts as first proposed

<a id="sec-business_drivers"></a>

# Business Drivers

- **Carts that follow the customer**: a cart filled on one device is there on the other.
- **Offline use**: the mobile app keeps working on trains and in shops with poor coverage [3].
- **Independent teams**: the storefront and mobile teams ship the feature without waiting on Ordering.

<a id="sec-architectural_approaches"></a>

# Architectural Approaches

The approaches of the revised RFC, against which the findings were checked:

- **Module interface as the only door**: both backends for frontend call the cart interface, which serves maintainability and data ownership [4].
- **Queued offline changes with client line identifiers**: replays are applied once, which serves reliability [3].
- **Stated merge rule**: added lines merged, last writer wins per line, which serves reliability and makes the behaviour testable.
- **Event for change notification**: `CartChanged` tells the mobile client to refresh, which serves the synchronization target.
- **Price at checkout**: the cart stores products and quantities only, which serves correctness.

<a id="sec-quality_attribute_utility_tree"></a>

# Quality Attribute Utility Tree

Each scenario is ranked by its importance to the business and by how hard it is to achieve: high (H), medium (M) or low (L).

<a id="tbl-review-utility-tree"></a>**Table 3.** Quality attribute utility tree

| Quality attribute | Refinement | ID | Scenario | Importance | Difficulty |
| :--- | :--- | :--- | :--- | :---: | :---: |
| **Maintainability** | Data ownership | UT-01 | A change to cart storage touches only the Cart and Pricing module | H | L |
| **Reliability** | Offline merge | UT-02 | Two devices edit the cart while one is offline; no added item is lost and the result follows a stated rule | H | M |
| **Performance Efficiency** | Synchronization delay | UT-03 | A change on one device is visible on another within five seconds at p95 | M | M |
| **Functional Suitability** | Current prices | UT-04 | A cart saved for a week is priced at checkout with current prices | H | L |

<a id="sec-scenarios_analysed"></a>

# Scenarios Analysed

| Scenario | Version 1 | Final version |
| :--- | :--- | :--- |
| UT-01 A change to cart storage | Touches Ordering's schema and the mobile backend's queries | Touches only the Cart and Pricing module |
| UT-02 Two devices edit offline | Undefined: whichever synchronization runs last overwrites the cart | Added lines merged; per-line last writer wins, with corrected times |
| UT-03 Change visible on the other device | No target | p95 within five seconds, measured in pre-production and production |
| UT-04 Cart saved for a week | Shows the stored price, which may be stale | Priced at checkout through Pricing |

<a id="sec-walkthrough"></a>

## Walk-through of UT-02

The second reading took UT-02 through a concrete case instead of reading the rule again. A customer on a train sets boots to 3 at 10:00, offline. At 10:30 the same customer sets boots to 2 on a laptop. The phone reconnects at 11:00. The customer's last wish is 2.

<a id="tbl-walkthrough"></a>**Table 5.** The same offline change under the three versions

| Version | How the offline change is dated | Result |
| :--- | :--- | :--- |
| 1 | Not at all; the last synchronization overwrites the cart | 3, and other lines changed on the laptop are lost |
| 2 | 10:00 is more than five minutes from the server's time, so it becomes 11:00 | 3, the older change wins |
| 3 | The phone sends its own time with the batch; the clock is right, so 10:00 stands | 2 |

The rule of version 2 had looked reasonable to all three reviewers, because it was written for wrong clocks and nobody had asked what it does to a right one.

<a id="sec-findings"></a>

# Findings

The findings are ordered by severity. Each names the affected quality attribute, an owner and a recommendation.

<a id="tbl-review-findings"></a>**Table 6.** Architecture review findings

| ID | Title | Severity | Quality attribute | Status | Owner | Due | Recommendation |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| AR-01 | Cart data placed in the ordering schema | High | Maintainability | Closed | Storefront team | 2025-09-08 | Keep cart state in the Cart and Pricing module's schema |
| AR-02 | Mobile backend reads the table directly | High | Maintainability | Closed | Mobile team | 2025-09-08 | Call the cart interface through the mobile backend for frontend |
| AR-03 | No conflict rule when two devices edit the cart offline | High | Reliability | Closed | Storefront team | 2025-09-08 | State the rule in the design: merge added lines, last writer wins per line |
| AR-07 | Old offline changes win by arrival time | High | Reliability | Mitigated | Storefront team | 2025-09-18 | Send the phone's time with each batch and correct every timestamp by the difference from the server's time |
| AR-04 | No measure for synchronization delay | Medium | Performance Efficiency | Closed | Storefront team | 2025-09-08 | Target a change visible on another device within five seconds at p95 |
| AR-05 | Prices stored in the synchronized cart | Medium | Functional Suitability | Closed | Catalogue team | 2025-09-08 | Store product and quantity only; price at checkout through Pricing |
| AR-06 | No decision record | Low | Maintainability | Closed | Storefront team | 2025-09-11 | Add a decision record with the rejected browser-only option |
| AR-08 | Abandoned saved carts kept indefinitely | Low | Security | Open | Storefront team | 2025-10-15 | Delete carts untouched for 90 days and state it in the privacy notice |

The summary counts findings by severity and status.

<a id="tbl-review-summary"></a>**Table 7.** Findings by severity and status

| Severity | Open | Accepted | Mitigated | Closed | Total | Share |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: |
| Critical | 0 | 0 | 0 | 0 | 0 | 0.0% |
| High | 0 | 0 | 1 | 3 | 4 | 50.0% |
| Medium | 0 | 0 | 0 | 2 | 2 | 25.0% |
| Low | 1 | 0 | 0 | 1 | 2 | 25.0% |
| **Total** | **1** | **0** | **1** | **6** | **8** | **100.0%** |

<a id="sec-risks_and_non_risks"></a>

# Risks and Non-Risks

**Risks**

- The time of an offline change comes from the phone. The server corrects a clock that is wrong, but not one that was changed between the edit and the synchronization (AR-07).
- Saved carts accumulate without a retention rule (AR-08).

**Non-risks**

- Cart data has one owner; the architecture tests that forbid cross-schema access keep holding.
- No change is needed in Ordering.
- A replayed offline batch is applied once, because each line carries a client identifier.

<a id="sec-risk_themes"></a>

# Risk Themes

- **Shortcuts through another module's data** threaten *Independent teams*: version 1 would have made the storefront and mobile teams depend on Ordering's schema.
- **Undefined concurrent behaviour** threatens *Carts that follow the customer*: without a rule, the result of offline edits is whatever happens to arrive last.

<a id="sec-sensitivity_points_and_trade_offs"></a>

# Sensitivity Points and Trade-offs

- **Sensitivity point**: the time given to an offline change. An error in it decides who wins a conflict on the same line, and only when the two changes are closer together than the error.
- **Sensitivity point**: how often an open web page reads the cart. Every three seconds meets the five-second target; every ten would miss it.
- **Trade-off**: a server-side cart needs a network call on page load, in exchange for one owner and one answer to "what is in my cart?".
- **Trade-off**: per-line last-writer-wins is simpler than a replicated data type and covers a single customer's cart; it would not cover a cart shared between people.

<a id="sec-recommendations"></a>

# Recommendations

1. Keep cart state in the Cart and Pricing module's schema.
2. Reach the cart only through its interface, from every backend for frontend.
3. State the merge rule in the design and test it with random interleavings.
4. Set and measure a target for synchronization delay.
5. Store products and quantities, not prices.
6. Record the decision with the rejected options.
7. Correct the times of offline changes by the phone's clock error, and test an old offline change against a newer online one.
8. Delete abandoned carts after a stated period.

<a id="sec-action_plan"></a>

# Action Plan

<a id="tbl-actions"></a>**Table 8.** Actions agreed in the review

| Action | Owner | Due | Status |
| :--- | :--- | :--- | :--- |
| Revise the RFC (findings AR-01 to AR-05) | Storefront team | 2025-09-08 | Done |
| Decision record 0005 | Storefront team | 2025-09-11 | Done |
| Clock correction in `mergeLines` | Storefront team | 2025-09-18 | In progress |
| Cart retention rule and privacy notice | Storefront team | 2025-10-15 | Open |

<a id="sec-follow_up"></a>

# Follow-up

No further review meeting is needed. The lead reviewer checks AR-07 and AR-08 in the pull requests that close them. The review meeting took one hour; the three Major findings it prevented would each have been a cross-team change after release [1].

<a id="sec-annexes"></a>

# Annexes

The checklist with the items marked during the meeting is kept with the review record. All three versions of RFC 0007 are in the repository's history.

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.6: Reviewing a design proposal, saved carts across devices*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix E: Software design review checklist*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-e-design-review-checklist.qmd
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 13.6: Offline, mobile and cross-platform clients*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch13-front-end-architecture.qmd
4. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 6.4: Communication and data between modules*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch06-modularity.qmd
