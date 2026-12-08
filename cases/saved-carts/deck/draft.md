---
title: "Saved carts follow the customer, without touching another team's data"
subtitle: "How a one-hour review changed the design before any code was written"
author: "Storefront team"
doc_type: "presentation"
language: "en"
template: "modern"
date: "2026-12-11"
topic: "Saved carts across devices"
variants: [full, condensed]
---

<!-- layout: title -->
Kicker: Design review · storefront
# Saved carts follow the customer, without touching another team's data
How a one-hour review changed the design before any code was written

Note:
Three parts: the first proposal and what the review found, the revised design, and what we ask you to endorse.

---

<!-- layout: cards -->
Kicker: The proposal
# The first design reached into a schema another team owns

## Storage
- Cart kept in the browser
- Synced to a new table
- In the ordering schema

## Access
- Mobile backend read the table
- Cart module bypassed

## Gaps
- No rule for offline conflicts
- No measure for sync delay
- Prices stored with the cart

Source: [@carts-handbook-a6]

Note:
Each of these would have been a cross-team change after release. The review used the handbook's design review checklist: ownership, interfaces, conflict behaviour and measures, rather than preference.

---

<!-- layout: section -->
# The revised design
One owner, one interface, one stated rule

---

<!-- layout: comparison -->
Kicker: 1 · Findings
# Every Major finding has a resolution in version 2

| Finding | Classification | Resolution |
| :--- | :--- | :--- |
| Cart data in the ordering schema | Major | Stays in the Cart and Pricing module |
| Mobile backend reads the table | Major | Calls the cart interface |
| No offline conflict rule | Major | Merge added lines; last writer wins per line |
| No sync measure | Minor | Visible on the other device within 5 s at p95 [@carts-handbook-a6] |
| Prices in the cart | Minor | Priced at checkout |

Source: [@carts-handbook-a6]

Note:
The sixth finding, no decision record, is closed by a decision record that keeps the rejected browser-only option. The second reading added two smaller findings: clock correction for conflicts, and a retention rule for abandoned carts.

---

<!-- layout: cards -->
Kicker: 1 · Conflicts
# No item a customer added is ever lost

## Added lines
- Kept from both devices
- Same product: larger quantity

## Changed lines
- Last writer wins, per line
- Other lines unaffected

## Safety
- Client line identifiers
- Replays applied once
- Merge rule tested at random

Source: [@carts-handbook-13-6]

Note:
The handbook lists last-writer-wins, server-wins, field-level merge and user resolution as conflict rules, chosen per data type. A replicated data type was rejected because a single customer's cart is not collaborative data.

---

<!-- layout: section -->
# The decision
What we ask for

---

<!-- layout: cards -->
Kicker: 2 · Decision
# We ask you to endorse the revised design

## The design
- The revised RFC
- Its decision record

## The rollout
- Behind a flag, staff first
- Then a tenth of customers

## Still open
- Clock correction
- Cart retention rule

Source: [@carts-assumptions]

Note:
No change is needed in Ordering, and nothing new runs for the platform team. The retention rule closes with the privacy notice in January.

---

<!-- layout: closing -->
# One cart, one owner, one stated rule
Questions and next steps
