# Saved carts across devices

This is the brief the product owner of the storefront gives the storefront
team, and the review the ordering team's software architect runs on the team's
first design. Requirements marked *(handbook)* come from the source sections
named in the provenance; figures marked *(assumed)* are illustrative and
listed in `assumptions.yaml`.

The earlier cases were written by architects. This one starts with a
proposal from a product team, and shows what a short review against explicit
rules adds.

## 1. Client and background

Harbourline Outfitters sells through a web storefront and a mobile app, each
with its own backend for frontend owned by its client team *(handbook)*. The
Cart and Pricing module of the Order service core owns carts and computes
prices *(handbook)*.

Today each client keeps its own cart. A customer who fills a cart on the phone
finds an empty cart on the laptop.

## 2. Business context and drivers

- **Carts that follow the customer.** Customers browse on one device and buy
  on another *(handbook)*.
- **Offline use.** The mobile app is used on trains and in shops with poor
  coverage; changes made offline must survive *(handbook)*.
- **Team independence.** The storefront and mobile teams want to ship without
  waiting for Ordering.

## 3. Current state

| Area | Today |
| --- | --- |
| Web cart | Kept in the browser; lost on another device |
| Mobile cart | Kept on the device; lost on another device |
| Owner of carts | Cart and Pricing module, `cart` schema *(handbook)* |
| Review practice | Design review checklist in the handbook's Appendix E *(handbook)* |

## 4. The problem

The first design stored the cart in the browser, synchronized it to a new
`cart_sync` table in the `ordering` schema and let the mobile backend read
that table directly *(handbook)*. It would have worked in a demo, and broken
three rules: data ownership, module interfaces and defined behaviour under
concurrent edits.

The product owner's question: *how do we make carts follow customers across
devices, offline included, without creating a second owner of cart data?*

## 5. Objectives and success measures

| Objective | Measure | Target |
| --- | --- | --- |
| Cart follows the customer | Change visible on another device | Within 5 seconds at p95 *(handbook)* |
| Nothing lost offline | Added lines lost in a merge | None |
| Current prices | Carts priced at checkout with stored prices | None *(handbook)* |
| Team independence | Changes needed in Ordering | None *(handbook)* |

## 6. Scope

**In scope**

- Saved carts for signed-in customers on web and mobile.
- Offline changes on mobile and their merge.
- Guest carts merged on sign-in.

**Out of scope**

- Carts shared between customers.
- Anonymous carts across devices.

## 7. Stakeholders

| Role | Interest | Decision rights |
| --- | --- | --- |
| Product owner, storefront (sponsor) | Fewer lost carts | Approves the feature (A) |
| Storefront team | Build and own the feature | Writes the RFC and the decision record (R) |
| Mobile team | Offline queue and push refresh | Consulted (C) |
| Ordering team's software architect | Rules kept across modules | Leads the review (C) |
| Pricing team | Prices computed at checkout | Consulted (C) |

## 8. Requirements

**Architecturally significant quality requirements, ranked**

| Rank | Quality | Requirement | Source |
| --- | --- | --- | --- |
| 1 | Maintainability | Cart data has one owner, reached only through its interface | Handbook 6.4, A.6 |
| 2 | Reliability | No added item lost when devices edit offline | Handbook 13.6, A.6 |
| 3 | Correctness | Prices computed at checkout | Handbook A.6 |
| 4 | Performance | Change visible on another device within 5 s at p95 | Handbook A.6 |

## 9. Constraints

- No backend for frontend reads a module's tables *(handbook)*.
- No change to Ordering *(handbook)*.
- Technology neutrality: the handbook names no products *(handbook)*.

## 10. Assumptions and open questions

Every assumption is listed in `assumptions.yaml`. Open questions:

1. Should a saved cart survive sign-out on a shared computer?
2. Should customers be told when an offline change lost a conflict?

## 11. What is asked of the team

| Deliverable | Audience | Decision it supports |
| --- | --- | --- |
| RFC 0007: saved carts across devices | Reviewers, client teams | The design |
| Architecture review of the RFC | Product owner, head of engineering | Approve, or revise first |
| ADR-0005: where the cart lives and how it merges | All teams | The placement and conflict rule |
| Design-review deck | Product owner, team leads | Endorse the revised design |

## How the documents answer the brief

1. **Review against rules.** The review applies the design checklist and
   classifies six findings, three of them Major.
2. **One owner.** The revised RFC keeps carts in the Cart and Pricing module
   and reaches them only through its interface.
3. **A stated rule.** ADR-0005 merges added lines and lets the last writer win
   per line, confirmed by property-based tests.
4. **Measured.** Synchronization has a target and two ways to measure it.

## Trade-offs accepted

- A network call to read the cart on page load.
- Conflicts decided by device time, corrected by the server when far off.
- One event per cart change on the broker.

## Views

| View | Diagram | Where |
| --- | --- | --- |
| Components, as proposed | The `cart_sync` table and the direct read | Architecture review |
| Components, revised | Backends for frontend through the cart interface | RFC |
| Runtime | An offline edit merged with an online one | RFC |

## Tech stack of the design

| Concern | Choice in the illustration | Decided in |
| --- | --- | --- |
| Storage | Cart lines with versions in the module's schema *(handbook)* | ADR-0005 |
| Offline | Queued changes with client line identifiers *(handbook)* | RFC |
| Notification | `CartChanged` event, push to the app *(handbook)* | RFC |

## Provenance

Derived from Appendix A.6, Appendix E and Sections 6.4, 13.6 and 13.8 of the
*Software Architecture Handbook* by Franz César Castro Cuba, release v1.0.0,
under CC BY-SA 4.0. Harbourline Outfitters, its people and every figure marked
*(assumed)* are fictitious.

## Documents

- [Keep saved carts in the Cart and Pricing module, merged per line across devices](adr/0005-server-side-saved-cart/draft.md)
- [Architecture Review: Saved Carts Across Devices](arch-review/draft.md)
- [Saved carts follow the customer, without touching another team's data](deck/draft.md)
- [Saved Carts Across Devices](rfc/draft.md)

Source: [Software Architecture Handbook (release v1.0.0)](https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/appendices/appendix-a-worked-cases.qmd), section A.6.
