# Saved carts follow the customer, without touching another team's data

*How a one-hour review changed the design before any code was written*

Storefront team · 2025-09-11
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

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.6: Reviewing a design proposal, saved carts across devices*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd

<details>
<summary>Speaker notes</summary>

Each of these would have been a cross-team change after release. The review used the handbook's design review checklist: ownership, interfaces, conflict behaviour and measures, rather than preference.

</details>

## The revised design

One owner, one interface, one stated rule

<sub>FINDINGS</sub>

## The six findings of the first reading are resolved

| Finding | Classification | Resolution |
|:--- |:--- |:--- |
| Cart data in the ordering schema | Major | Stays in the Cart and Pricing module |
| Mobile backend reads the table | Major | Calls the cart interface |
| No offline conflict rule | Major | Merge added lines; last writer wins per line |
| No sync measure | Minor | Visible on the other device within 5 s at p95 |
| Prices in the cart | Minor | Priced at checkout |
| No decision record | Minor | Decision record 0005 |

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.6: Reviewing a design proposal, saved carts across devices*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd

<details>
<summary>Speaker notes</summary>

The decision record keeps the rejected browser-only option as well. The second reading added two: the clock rule on the next slides, and a retention rule for abandoned carts.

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

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 13.6: Offline, mobile and cross-platform clients*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch13-front-end-architecture.qmd

<details>
<summary>Speaker notes</summary>

The handbook lists last-writer-wins, server-wins, field-level merge and user resolution as conflict rules, chosen per data type. A replicated data type was rejected because a single customer's cart is not collaborative data.

</details>

<sub>SECOND READING</sub>

## The first clock rule let an old change win

| Boots, same customer | What happened | Result |
|:--- |:--- |:--- |
| Phone, offline, 10:00 | Quantity set to 3 | Queued |
| Laptop, 10:30 | Quantity set to 2 | The last wish |
| Phone reconnects, 11:00: old rule | Change redated to 11:00 | 3 |
| Phone reconnects, 11:00: new rule | Change keeps 10:00 | 2 |

Source: DocForge software architecture examples (2026). *Saved carts case: illustrative assumptions (cases/saved-carts/assumptions.yaml)*.

<details>
<summary>Speaker notes</summary>

The old rule replaced any time more than five minutes off the server's with the time of arrival. An offline change is always old when it arrives. Now the phone sends its own time with the batch, the server works out how wrong the phone's clock is, and corrects each change by that difference.

</details>

## The decision

What we ask for

<sub>DECISION</sub>

## We ask you to endorse the revised design

### The design

- The revised RFC
- Its decision record

### The rollout

- New app version first, feature off
- Then staff, a tenth, everyone

### Still to be built

- Test for the clock correction
- Cart retention rule

Source: DocForge software architecture examples (2026). *Saved carts case: illustrative assumptions (cases/saved-carts/assumptions.yaml)*.

<details>
<summary>Speaker notes</summary>

No change is needed in Ordering, and nothing new runs for the platform team. The retention rule closes with the privacy notice in October, before the first customers see the feature.

</details>

## Staff can try it in the first week of October

Customers follow before the November campaign
