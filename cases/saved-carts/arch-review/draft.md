---
title: "Architecture Review: Saved Carts Across Devices"
subtitle: "Design review of RFC 0007 against the software design review checklist"
doc_type: "arch-review"
system: "Saved carts across devices (Cart and Pricing module, web and mobile backends for frontend)"
review_date: "2025-09-03"
reviewers:
  - "Ordering team's software architect (lead reviewer)"
  - "Catalogue team lead"
  - "Mobile team lead"
scope: "RFC 0007, version 1: cart storage, synchronization between devices, interfaces and measures"
method: "lightweight"
language: "en"
date: "2025-09-11"
diagram_style: "outline"
data:
  findings: "data/findings.csv"
  utility_tree: "data/utility-tree.csv"
document_control:
  version: "1.1.0"
  status: "Reviewed"
  owner: "Ordering team's software architect"
  reviewers:
    - "Storefront team lead"
  approvers:
    - "Head of engineering"
  history:
    - version: "1.0.0"
      date: "2025-09-03"
      author: "Ordering team's software architect"
      changes: "One-hour review of RFC 0007 version 1; six findings"
    - version: "1.1.0"
      date: "2025-09-11"
      author: "Ordering team's software architect"
      changes: "Resolution of each finding checked against RFC 0007 version 2; two findings added from the second reading and checked in version 3; verdict"
---

# Executive Summary {#sec-executive_summary}

The storefront team proposed that saved carts follow the customer across web and mobile. The first version of its design stored the cart in the browser, synchronized it to a new `cart_sync` table in the `ordering` schema and let the mobile backend read that table directly [@carts-handbook-a6]. The review, one hour with the checklist of the handbook's Appendix E, found three Major issues: cart data in a schema another module owns, a client backend that bypasses the module interface, and no rule for conflicting offline edits [@carts-handbook-e]. Each would have been a cross-team change after release.

**Verdict: approved after two revisions.** Version 2 of the RFC resolved all six findings of the first reading. The second reading found two more. The first was Major: to handle wrong clocks, version 2 replaced the time of any change more than five minutes old with its time of arrival, so an offline change from an hour ago would beat a newer change made online. Version 3 corrects the time instead, and the finding stays *mitigated* until the test for it passes in the pull request. The second, abandoned carts kept indefinitely, is low and open. Neither prevents the build from starting.

| Question the sponsor asked | Answer |
| :--- | :--- |
| Can the feature be built without another team's changes? | Yes, after revision: it reuses the Cart and Pricing module and needs no change in Ordering [@carts-handbook-a6] |
| Will a customer lose an item they added? | No, by the merge rule, which is now stated and has a test planned for it |
| How fast will the other device see a change? | Within five seconds at p95, now a measured target |
| Will the price at checkout be right? | Yes: the cart stores no prices |

<!-- standards -->

# Scope and Method {#sec-scope_and_method}

The review was a lightweight design review: one hour, three reviewers, the RFC and the module map as evidence, and the handbook's design review checklist as the rule set [@carts-handbook-e]. The checklist is applied in the order a reviewer reads a design: purpose, structure, domain and data, contracts, quality. A change that adds a client to a module's data deserves the structure, data and contract groups in full.

The handbook classifies findings as Critical, Major, Minor or Optional. This record maps them to DocForge's severities: Major to high, Minor to medium or low by impact, and Optional to low. No finding was Critical.

| Step | Date | Participants |
| :--- | :--- | :--- |
| Read the RFC and the module map | 2025-09-02 | Reviewers |
| Review meeting, checklist walk-through | 2025-09-03, one hour | Reviewers and the storefront team |
| Second reading against RFC version 2 | 2025-09-10 | Lead reviewer |
| Check of version 3 and verdict | 2025-09-11 | Reviewers |

@fig-proposed shows the design as first proposed, with the two relations the review rejected.

```diagram
type: c4-component
id: fig-proposed
title: "Saved carts as first proposed"
orientation: landscape
alt: "As first proposed, the web client keeps the cart in the browser and synchronizes it through the web backend for frontend into a new cart_sync table in the ordering schema. The mobile backend for frontend reads the cart_sync table directly. The Cart and Pricing module, which owns carts, is not involved; Ordering's schema now holds data it does not own."
elements:
  - {id: webbff, kind: container, external: true, label: "Web BFF", technology: "Storefront team", description: "Syncs the browser cart", at: [0, 0]}
  - {id: mobilebff, kind: container, external: true, label: "Mobile BFF", technology: "Mobile team", description: "App screens", at: [1, 0]}
  - {id: ordering, kind: component, label: "Ordering", technology: "Module", description: "Owns the ordering schema", at: [0, 1]}
  - {id: cart, kind: component, label: "Cart and Pricing", technology: "Module", description: "Owns carts; bypassed", at: [1, 1]}
  - {id: sync, kind: database, external: true, label: "cart_sync table", technology: "In the ordering schema", at: [0, 2]}
relations:
  - {from: webbff, to: ordering, label: "Write cart_sync (proposed)"}
  - {from: ordering, to: sync, label: "Owns schema"}
  - {from: mobilebff, to: sync, label: "Direct read (rejected)"}
```

# Business Drivers {#sec-business_drivers}

- **Carts that follow the customer**: a cart filled on one device is there on the other.
- **Offline use**: the mobile app keeps working on trains and in shops with poor coverage [@carts-handbook-13-6].
- **Independent teams**: the storefront and mobile teams ship the feature without waiting on Ordering.

# Architectural Approaches {#sec-architectural_approaches}

The approaches of the revised RFC, against which the findings were checked:

- **Module interface as the only door**: both backends for frontend call the cart interface, which serves maintainability and data ownership [@carts-handbook-6-4].
- **Queued offline changes with client line identifiers**: replays are applied once, which serves reliability [@carts-handbook-13-6].
- **Stated merge rule**: added lines merged, last writer wins per line, which serves reliability and makes the behaviour testable.
- **Event for change notification**: `CartChanged` tells the mobile client to refresh, which serves the synchronization target.
- **Price at checkout**: the cart stores products and quantities only, which serves correctness.

# Quality Attribute Utility Tree {#sec-quality_attribute_utility_tree}

Each scenario is ranked by its importance to the business and by how hard it is to achieve: high (H), medium (M) or low (L).

<!-- utility-tree -->

# Scenarios Analysed {#sec-scenarios_analysed}

| Scenario | Version 1 | Final version |
| :--- | :--- | :--- |
| UT-01 A change to cart storage | Touches Ordering's schema and the mobile backend's queries | Touches only the Cart and Pricing module |
| UT-02 Two devices edit offline | Undefined: whichever synchronization runs last overwrites the cart | Added lines merged; per-line last writer wins, with corrected times |
| UT-03 Change visible on the other device | No target | p95 within five seconds, measured in pre-production and production |
| UT-04 Cart saved for a week | Shows the stored price, which may be stale | Priced at checkout through Pricing |

## Walk-through of UT-02 {#sec-walkthrough}

The second reading took UT-02 through a concrete case instead of reading the rule again. A customer on a train sets boots to 3 at 10:00, offline. At 10:30 the same customer sets boots to 2 on a laptop. The phone reconnects at 11:00. The customer's last wish is 2.

| Version | How the offline change is dated | Result |
| :--- | :--- | :--- |
| 1 | Not at all; the last synchronization overwrites the cart | 3, and other lines changed on the laptop are lost |
| 2 | 10:00 is more than five minutes from the server's time, so it becomes 11:00 | 3, the older change wins |
| 3 | The phone sends its own time with the batch; the clock is right, so 10:00 stands | 2 |

: The same offline change under the three versions {#tbl-walkthrough}

The rule of version 2 had looked reasonable to all three reviewers, because it was written for wrong clocks and nobody had asked what it does to a right one.

# Findings {#sec-findings}

The findings are ordered by severity. Each names the affected quality attribute, an owner and a recommendation.

<!-- review-findings -->

The summary counts findings by severity and status.

<!-- review-summary -->

# Risks and Non-Risks {#sec-risks_and_non_risks}

**Risks**

- The time of an offline change comes from the phone. The server corrects a clock that is wrong, but not one that was changed between the edit and the synchronization (AR-07).
- Saved carts accumulate without a retention rule (AR-08).

**Non-risks**

- Cart data has one owner; the architecture tests that forbid cross-schema access keep holding.
- No change is needed in Ordering.
- A replayed offline batch is applied once, because each line carries a client identifier.

# Risk Themes {#sec-risk_themes}

- **Shortcuts through another module's data** threaten *Independent teams*: version 1 would have made the storefront and mobile teams depend on Ordering's schema.
- **Undefined concurrent behaviour** threatens *Carts that follow the customer*: without a rule, the result of offline edits is whatever happens to arrive last.

# Sensitivity Points and Trade-offs {#sec-sensitivity_points_and_trade_offs}

- **Sensitivity point**: the time given to an offline change. An error in it decides who wins a conflict on the same line, and only when the two changes are closer together than the error.
- **Sensitivity point**: how often an open web page reads the cart. Every three seconds meets the five-second target; every ten would miss it.
- **Trade-off**: a server-side cart needs a network call on page load, in exchange for one owner and one answer to "what is in my cart?".
- **Trade-off**: per-line last-writer-wins is simpler than a replicated data type and covers a single customer's cart; it would not cover a cart shared between people.

# Recommendations {#sec-recommendations}

1. Keep cart state in the Cart and Pricing module's schema.
2. Reach the cart only through its interface, from every backend for frontend.
3. State the merge rule in the design and test it with random interleavings.
4. Set and measure a target for synchronization delay.
5. Store products and quantities, not prices.
6. Record the decision with the rejected options.
7. Correct the times of offline changes by the phone's clock error, and test an old offline change against a newer online one.
8. Delete abandoned carts after a stated period.

# Action Plan {#sec-action_plan}

| Action | Owner | Due | Status |
| :--- | :--- | :--- | :--- |
| Revise the RFC (findings AR-01 to AR-05) | Storefront team | 2025-09-08 | Done |
| Decision record 0005 | Storefront team | 2025-09-11 | Done |
| Clock correction in `mergeLines` | Storefront team | 2025-09-18 | In progress |
| Cart retention rule and privacy notice | Storefront team | 2025-10-15 | Open |

: Actions agreed in the review {#tbl-actions}

# Follow-up {#sec-follow_up}

No further review meeting is needed. The lead reviewer checks AR-07 and AR-08 in the pull requests that close them. The review meeting took one hour; the three Major findings it prevented would each have been a cross-team change after release [@carts-handbook-a6].

# Annexes {#sec-annexes}

The checklist with the items marked during the meeting is kept with the review record. All three versions of RFC 0007 are in the repository's history.
