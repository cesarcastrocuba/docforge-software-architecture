# Saved carts follow the customer, without touching another team's data

*How a one-hour review changed the design before any code was written*

Storefront team · 2026-12-11
# Saved carts follow the customer, without touching another team's data

<sub>DESIGN REVIEW · STOREFRONT</sub>

How a one-hour review changed the design before any code was written

<details>
<summary>Speaker notes</summary>

Three parts: the first proposal and what the review found, the revised design, and what we ask you to endorse.

</details>

<sub>THE PROPOSAL</sub>

## The first design reached into a schema another team owns

### Storage

- Cart kept in the browser
- Synced to a new table
- In the ordering schema

### Access

- Mobile backend read the table
- Cart module bypassed

### Gaps

- No rule for offline conflicts
- No measure for sync delay
- Prices stored with the cart

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.6: Reviewing a design proposal, saved carts across devices*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/appendices/appendix-a-worked-cases.qmd

<details>
<summary>Speaker notes</summary>

Each of these would have been a cross-team change after release. The review used the handbook's design review checklist: ownership, interfaces, conflict behaviour and measures, rather than preference.

</details>

## The revised design

One owner, one interface, one stated rule

<sub>FINDINGS</sub>

## Every Major finding has a resolution in version 2

| Finding | Classification | Resolution |
|:--- |:--- |:--- |
| Cart data in the ordering schema | Major | Stays in the Cart and Pricing module |
| Mobile backend reads the table | Major | Calls the cart interface |
| No offline conflict rule | Major | Merge added lines; last writer wins per line |
| No sync measure | Minor | Visible on the other device within 5 s at p95 |
| Prices in the cart | Minor | Priced at checkout |

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.6: Reviewing a design proposal, saved carts across devices*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/appendices/appendix-a-worked-cases.qmd

<details>
<summary>Speaker notes</summary>

The sixth finding, no decision record, is closed by a decision record that keeps the rejected browser-only option. The second reading added two smaller findings: clock correction for conflicts, and a retention rule for abandoned carts.

</details>

<sub>CONFLICTS</sub>

## No item a customer added is ever lost

### Added lines

- Kept from both devices
- Same product: larger quantity

### Changed lines

- Last writer wins, per line
- Other lines unaffected

### Safety

- Client line identifiers
- Replays applied once
- Merge rule tested at random

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 13.6: Offline, mobile and cross-platform clients*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch13-front-end-architecture.qmd

<details>
<summary>Speaker notes</summary>

The handbook lists last-writer-wins, server-wins, field-level merge and user resolution as conflict rules, chosen per data type. A replicated data type was rejected because a single customer's cart is not collaborative data.

</details>

## The decision

What we ask for

<sub>DECISION</sub>

## We ask you to endorse the revised design

### The design

- The revised RFC
- Its decision record

### The rollout

- Behind a flag, staff first
- Then a tenth of customers

### Still open

- Clock correction
- Cart retention rule

Source: DocForge software architecture examples (2026). *Saved carts case: illustrative assumptions (cases/saved-carts/assumptions.yaml)*.

<details>
<summary>Speaker notes</summary>

No change is needed in Ordering, and nothing new runs for the platform team. The retention rule closes with the privacy notice in January.

</details>

## One cart, one owner, one stated rule

Questions and next steps
