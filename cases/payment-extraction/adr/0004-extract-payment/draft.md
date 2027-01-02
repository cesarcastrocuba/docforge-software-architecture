# Extract Payment from the core into a separate Payments service

2025-12-04
<a id="sec-context"></a>

# Context and Problem Statement

The core of the Order service has run as a modular monolith for almost eighteen months: Cart and Pricing, Ordering, Payment and Customer in one deployment, as decided in ADR-0001 [1]. A new regulatory audit now requires that the component handling payment data run with its own access controls, its own deployment approvals and its own audit trail [2]. Today every developer with access to the core's pipeline and database can change Payment, and every release of the core is a release of Payment.

Payment also releases on its own rhythm. Its changes follow the provider's calendar and the audit's change approvals; Ordering and Pricing change several times a week for campaigns. The gap has held for two quarters [3]. The first-year review in July 2025 opened this record for that reason and left it as proposed, because a different rhythm alone was judged not worth a second service. The audit's report in November, with finding AUD-2025-11-03, made the decision due [3]. The record therefore has a lower number than two that were accepted before it.

ADR-0001 named four triggers that would reopen its decision. Two are now met for one module: Payment's release cadence differs from the rest of the core for two consecutive quarters (trigger 2), and a regulatory requirement imposes separate access controls and audit on it (trigger 3). The other two are not decisive. A payment team is being formed, but as a result of this decision, so trigger 1 is no reason for it. The annual sale of January 2026 is planned at 1,500 orders per second, which reaches the limit of trigger 4 without passing it; the technology evaluation and the readiness review of the sale deal with that load. The handbook asks for measured reasons to distribute, and the audit and the cadence are such reasons [4].

How should the core meet the audit's requirement for separate controls on payment data, without slowing the teams that do not handle it?

This document follows [MADR 4.0.0](https://adr.github.io/madr/). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-decision_drivers"></a>

# Decision Drivers

In order of weight:

1. The audit's three controls apply to the payment component and its data: separate access, separate deployment approval, separate audit trail.
2. Developers of Ordering, Pricing and Customer are not placed under the payment controls, so their release rhythm does not change.
3. No change to the payment flow, the saga or the provider's contract; the gift-card ledger and the reconciliation process are kept [2].
4. Every step can be reversed until the last, and the move fits between the annual sale of 8 January and the spring campaign.
5. The added operating cost is known and owned before the decision is taken.

<a id="sec-considered_options"></a>

# Considered Options

- Extract Payment into a separate service with its own database
- Apply the payment controls to the whole core
- Replace Payment with a hosted payment orchestration product

<a id="sec-decision_outcome"></a>

# Decision Outcome

Chosen option: "Extract Payment into a separate service with its own database", because it is the only option that meets drivers 1, 2 and 3 together. The core was built for this: Payment already has its own schema and its own transaction boundary, and orders are paid only through commands from the orchestrator in Ordering, so the extraction changes the deployment topology, not the design [2]. The HTTP endpoints for saved payment methods and provider callbacks, added in October 2024, move by a change of route. The migration plan moves it in four steps over six weeks, each reversible by configuration until Payment's code is deleted from the core.

Status: accepted. Applying the controls to the whole core is kept in this record as the fallback if the extraction stops before step 3.

<a id="sec-consequences"></a>

## Consequences

- Good, because the audit's controls attach to one namespace, one pipeline and one database, which security engineering can review on their own.
- Good, because Ordering, Pricing and Customer keep their release rhythm and their approvals.
- Good, because Payment's team owns its pipeline, its on-call and its release calendar.
- Bad, because there is one more deployment pipeline, one more database and one more on-call rotation, owned by the Payment team [2].
- Bad, because a payment command now crosses a network hop with its own timeouts; the saga's 1.5-second authorization timeout must still hold at peak [5].
- Bad, because a change to the payment port now needs contract tests and a versioned rollout instead of one build.
- Neutral, because the saved payment methods and their audit log move with Payment; the backends for frontend and the support screen keep the same addresses.
- Neutral, because the core's architecture tests no longer police Payment; a new rule forbids any reference from the core to the payment schema.

<a id="sec-confirmation"></a>

## Confirmation

| Test or control | Pass condition |
| :--- | :--- |
| Contract tests for the payment port, against both adapters during the transition | Pass on every build of the core and of the Payments service |
| Shadow comparison for a week before the switch | The new service builds the same provider requests and ledger events as the module [2] |
| Daily reconciliation with the provider | No difference between the ledger and the provider's settlement file |
| Authorization latency after the switch | p99 under 1.2 seconds, leaving margin to the saga's 1.5-second timeout, in the busiest minute of an ordinary day and in the next load test at 500 orders per second |
| Audit controls | Security engineering confirms separate access group, approval step and audit trail before Payment's code leaves the core |

Review trigger: merge the Payments service back into the core as a module if the audit requirement is withdrawn and the release cadences of Payment and Ordering stay within one week of each other for two quarters. Split further only for a new measured disintegrator, not for team size alone [4].

<a id="sec-pros_and_cons"></a>

# Pros and Cons of the Options

## Extract Payment into a separate service with its own database

- Good, because the controls cover exactly the component and data the audit names.
- Good, because the earlier modular design makes it a change of about six weeks [2].
- Good, because each step until the last is reversible by configuration.
- Bad, because it adds a pipeline, a database, a network hop and an on-call rotation.

## Apply the payment controls to the whole core

- Good, because no runtime change is needed and it could be in place within weeks.
- Good, because it keeps one deployment and one database to operate.
- Bad, because every Ordering and Pricing developer would come under the payment controls, and their releases would wait for Payment's approval process [2].
- Bad, because the audit trail would record every change to the core, most of them unrelated to payment data, which makes it harder to review.

## Replace Payment with a hosted payment orchestration product

- Good, because the provider of the product would carry part of the compliance scope.
- Neutral, because it would also add routing across several payment providers, which the business has not asked for.
- Bad, because the gift-card ledger and the reconciliation process are already built and would have to be rebuilt around the product [2].
- Bad, because the saga's commands and the event-sourced ledger would have to be mapped onto the product's model, which is a redesign, not a move.

<a id="sec-more_information"></a>

# More Information

- Derived from the handbook's worked case on extracting Payment, Appendix A.5, and its granularity drivers, Section 11.3.
- The migration plan in this case gives the four steps, their entry and exit criteria and the rollback for each.
- The data architecture gives the payment database, the ledger streams and their recovery objectives.
- The risk register lists the risks this decision accepts, with owners.
- [ADR-0001: Build the core as a modular monolith, with Catalogue as a separate service](../../../order-service/sad/adr/0001-modular-monolith-first/draft.md)

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 6.6: Building the checkout's modular core*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch06-modularity.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.5: Extracting Payment into a separate service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
3. DocForge software architecture examples (2026). *Payment extraction case: illustrative assumptions (cases/payment-extraction/assumptions.yaml)*.
4. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 11.3: Service granularity drivers*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch11-decomposition.qmd
5. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.7: Reference figures and case index*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
