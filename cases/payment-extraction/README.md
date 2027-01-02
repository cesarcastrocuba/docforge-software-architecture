# Extracting Payment from the core

This is the brief the head of engineering hands in December 2025 to the
architect named to the payment team that forms in January 2026, close to
eighteen months after the modular core of the Order service went live in July 2024. Requirements marked *(handbook)* come from the source sections named in
the provenance; figures marked *(assumed)* are illustrative and listed in
`assumptions.yaml`.

The Order service case built the core as a modular monolith and wrote down the
triggers that would reopen that decision. This case is what happens when two
of them are met for one module.

## 1. Client and background

Harbourline Outfitters, the online outdoor retailer of the earlier cases, runs
its checkout on the Order service core: Cart and Pricing, Ordering, Payment and
Customer in one deployment, with Catalogue as a separate service *(handbook)*.
The two teams of four that rebuilt the checkout become five stream-aligned
teams, a pricing team and a platform team in January 2026; a payment team of
five forms around Payment for its extraction *(handbook; the date is assumed)*.
The solutions architecture examples tell a separate, parallel story of
Harbourline's checkout, with its own systems and dates. These cases follow the
handbook's reference figures (A.7), with about thirty million orders a year
(10.8) *(handbook)*.

Payment was built to be extracted. It has its own schema and its own transaction
boundary, and no query joins across it. An order is paid only through commands
that the orchestrator in Ordering sends on the broker *(handbook)*. Saved cards,
added in October 2024, gave Payment a second way in: HTTP endpoints for the
backends for frontend and the support screen, and one for the provider's
callbacks. The threat model of the Order API case describes them.

## 2. Business context and drivers

- **A regulatory audit.** The audit requires that the component handling
  payment data run with its own access controls, its own deployment approvals
  and its own audit trail *(handbook)*. The external audit of November 2025
  records this as finding AUD-2025-11-03: payment components and data need
  separate logical access, change approval and audit logging *(assumed)*. The
  finding must be closed before the audit's follow-up at the end of March 2026
  *(assumed)*.
- **A different rhythm.** Payment's changes follow the provider's calendar and
  the audit's approvals; Ordering and Pricing ship several times a week for
  campaigns. The gap has held for two quarters *(assumed)*.
- **The campaign calendar.** The annual sale is on 8 January, and a smaller
  spring campaign starts in March. No change to payment may run during either
  *(assumed)*.

## 3. Current state

| Area | Today |
| --- | --- |
| Deployment | One core deployment, one pipeline, one on-call rotation |
| Access | Every core developer can change Payment and reach its schema through the core's tooling |
| Data | `payment` schema in the core database; event-sourced ledger at up to 600 events per second at peak *(handbook)* |
| Collaboration | `AuthorizePayment` and `CapturePayment` sent as commands through the broker, even inside one unit *(handbook)*; saved methods and provider callbacks over HTTP |
| Verification | Contract tests on Payment's port; architecture tests forbid reaching its implementation *(handbook)* |

## 4. The problem

The audit's controls must cover Payment, and only Payment. Applying them to
the whole core would put every developer of Ordering, Pricing and Customer
under payment approvals. The question is whether the core's modular design is
good enough to move Payment out without redesigning it, and how to move it
without charging anyone twice or losing a ledger event.

The head of engineering's question: *how do we give Payment its own controls
and release rhythm, at a cost we know, without touching the rest of the core
and without a step we cannot undo until we are sure?*

## 5. Objectives and success measures

| Objective | Measure | Target |
| --- | --- | --- |
| Audit closed | The three controls evidenced for Payment alone | Before the follow-up *(assumed)* |
| Others unaffected | Change in release frequency of Ordering and Pricing | None |
| No payment harm | Double charges, lost or reordered ledger events | None *(handbook)* |
| No customer impact | Customer-visible incidents during the extraction | None *(handbook)* |
| Latency held | Authorization p99 after the switch | Under 1.2 seconds, leaving margin to the saga's 1.5-second timeout *(handbook; the margin is assumed)* |
| Bounded effort | Duration of the extraction | About six weeks *(handbook)* |

## 6. Scope

**In scope**

- Payment's code, schema, ledger streams and finance projections.
- The saved payment methods with their audit log, and the endpoints for them and
  for the provider's callbacks.
- The provider credentials and the ambassador that carries the provider calls.
- The removal of Payment from the core's repository, pipeline and database.

**Out of scope**

- Any change to the payment flow, the saga, the provider contract or the
  Order API.
- Splitting any other module from the core.

## 7. Stakeholders

| Role | Interest | Decision rights |
| --- | --- | --- |
| Head of engineering (sponsor) | Audit closed without slowing the other teams | Approves the decision and the plan (A) |
| Payment team's software architect | A move that can be reversed and verified | Writes the decision, plan, data architecture and register (R) |
| Ordering and catalogue (from January, pricing) teams | No change to their releases; short freezes | Consulted (C) |
| Platform team | Namespace, pipeline, access group and gateway routes from templates | Consulted; builds them (C) |
| Storefront team | Saved cards that keep working; the pause of the schema move | Consulted (C) |
| Security engineering | Evidence for each control | Approves the controls (A) |
| Finance systems | Ledger and reconciliation unchanged | Consulted on the projections (C) |

## 8. Requirements

**Key functional requirements**

1. Authorize, capture and refund payments with the same commands and events as
   today.
2. Keep the event-sourced ledger and the gift-card balances complete and in
   sequence.
3. Reconcile with the provider's settlement file every night.
4. Keep customers' saved payment methods, their audit log and the provider's
   callbacks working through every step.

**Architecturally significant quality requirements, ranked**

| Rank | Quality | Requirement | Source |
| --- | --- | --- | --- |
| 1 | Integrity | No double charge; no lost or reordered ledger event | Handbook A.5, 6.6 |
| 2 | Compliance | Own access, approvals and audit trail for payment code and data | Handbook A.5 |
| 3 | Reversibility | Every step reversible by configuration until code removal | Handbook A.5, 11.5 |
| 4 | Performance | Authorization p99 under 1.2 seconds at peak, within the 1.5-second timeout | Handbook A.7 |
| 5 | Recoverability | Payment database at a 5-minute recovery point and a 1-hour recovery time | Handbook 10.8 |

## 9. Constraints

- No change to Payment's public interface or the command contracts.
- The broker delivers at least once; consumers keep an inbox *(handbook)*.
- No change in production during a campaign or in the last seven days of a
  month, when finance closes its books *(assumed)*.
- Technology neutrality: the handbook names no products *(handbook)*. Product
  names in the views, such as Kubernetes, are illustrative, as in the Order
  service case.

## 10. Assumptions and open questions

Every assumption is listed in `assumptions.yaml`. Open questions:

1. Does the audit accept a namespace boundary, or does it require a separate
   cluster? Security engineering confirms with the auditor before step 1.
2. Should the Payments service later have its own broker cluster?
3. Who owns the finance projections once finance has its own data team?

## 11. What is asked of the architect

| Deliverable | Audience | Decision it supports |
| --- | --- | --- |
| ADR-0004: extract Payment into a separate service | Head of engineering, all teams | Extract, and on what terms |
| Migration plan | Payment, ordering and platform teams | How and when each step runs |
| Data architecture of the Payments service | Finance, security, data protection | Where payment data lives and how it is protected |
| Risk register | Head of engineering | Which risks the extraction accepts |
| Decision-review deck | Head of engineering, team leads | Endorse the extraction |

## How the documents answer the brief

1. **Reopened by its own triggers.** ADR-0004 extracts Payment because two of
   the modular monolith's revisit triggers are met, and records the merge-back
   condition as its own trigger.
2. **Run, switch, move, delete.** The migration plan runs the service on the
   existing schema, switches consumers by configuration, moves the schema with
   change data capture, and deletes the old code last. The copy back to the old
   schema runs before the first payment reaches the new database, so a reversal
   loses none.
3. **An append-only ledger moved safely.** The data architecture validates the
   move per stream, by count, sequence and hash, and keeps personal data out of
   the events.
4. **Risks treated by existing mechanisms.** The register relies on the
   `payment_attempt_id`, the inboxes and the separate transactions the core
   already had.

## Trade-offs accepted

- One more pipeline, database, network hop and on-call rotation *(handbook)*.
- No rollback by configuration after Payment's code leaves the core.
- For the 25 minutes of the schema move, early on a Tuesday, customers can use
  their saved cards but not add or remove one.
- Payment keeps sharing the core's broker cluster.
- Finance cannot total payments by customer from the ledger. Before the move,
  the data protection officer required that its events name no customer.

## What happened

| Date | Event |
| --- | --- |
| 12 to 19 January 2026 | The Payments service runs in shadow for a week. It builds the same authorizations as the module |
| 20 January | The consumers and the routes of the HTTP endpoints are switched by configuration |
| 6 February | The rehearsal on a copy measures the reversal of the schema move at 19 minutes and a full rebuild of the finance projections at 2 hours 40 minutes |
| 10 February | The schema moves to its own database with a pause of the consumers and a short dual-run |
| 20 February | Payment's code is out of the core; the old schema is archived |
| End of March | The audit's follow-up closes the finding |

The extraction took six weeks and caused no incident a customer could see.
Reconciliation with the provider showed no difference at any step. The costs
that the decision record had named arrived too: one more pipeline, a network hop
with its own timeouts, and on-call duty for a second service *(handbook; the
dates, the rehearsal's durations and the audit's closure are assumed)*. The condition for merging Payment
back into the core stays in the record.

## Views

| View | Diagram | Where |
| --- | --- | --- |
| Deployment, today | The core with its Payment module | Migration plan |
| Deployment, transition | What moves where, with the dual-run copy | Migration plan |
| Deployment, target | Payment in its own namespace and database | Migration plan, deck |
| Data flow | Commands, saved methods, callbacks, ledger, projections and reconciliation | Data architecture |
| Unit chart | Workloads per place after each step | Deck |

## Tech stack of the design

| Concern | Choice in the illustration | Decided in |
| --- | --- | --- |
| Runtime | Container platform with a namespace per service *(assumed)* | Migration plan |
| Data move | Change data capture with a short dual-run *(handbook)* | Migration plan |
| Ledger | Event-sourced streams in a relational database *(handbook)* | Data architecture |
| Verification | Contract tests on both adapters, shadow comparison, nightly reconciliation *(handbook)* | Migration plan |

## Provenance

Derived from Appendix A.5 and Sections 6.6, 10.8, 11.3, 11.5 and 11.7 of the
*Software Architecture Handbook* by Franz César Castro Cuba, release v1.11.0,
under CC BY-SA 4.0. Harbourline Outfitters, its people and every figure marked
*(assumed)* are fictitious.

## Related cases in the library

These cases of other handbooks take up a related subject.

- *AI software engineering cases*: [Very likely dead](https://cesarcastrocuba.github.io/docforge-ai-software-engineering/site/old-pricing-module/index.html)
- *Security architecture cases*: [Card data environment and payment page scripts](https://cesarcastrocuba.github.io/docforge-security-architecture/site/payment-page-cde/index.html)

## Documents

- [Extract Payment from the core into a separate Payments service](adr/0004-extract-payment/draft.md)
- [Data Architecture: Payments Service](data-architecture/draft.md)
- [Payment leaves the core in six weeks, reversible until the last step](deck/draft.md)
- [Migration Plan: Extracting Payment](migration-plan/draft.md)
- [Risk Register: Payment Extraction](risk-register/draft.md)

Source: [Software Architecture Handbook (release v1.11.0)](https://cesarcastrocuba.github.io/handbook-software-architecture/manuscript/appendices/appendix-a-worked-cases.html), section A.5.
