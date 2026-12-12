# Saved Carts Across Devices
<a id="sec-summary"></a>

# Summary

Customers who add items on one device find an empty cart on another. This RFC proposes that a signed-in customer's cart follows them across the web storefront and the mobile app, including edits made offline, with a change visible on another device within five seconds at p95. The cart stays where it is owned today, in the Cart and Pricing module of the Order service core; the clients reach it through their backends for frontend, and the mobile app is told of changes by one new event, `CartChanged` [1].

This is the second version. The first stored the cart in a new table in the `ordering` schema and let the mobile backend read it directly; the design review classified three findings as Major, and this version resolves all six findings it recorded. The section *Changes after review* lists them.

This document follows [IETF RFC structure](https://www.ietf.org/standards/rfcs/), [PEP 1 proposal lifecycle](https://peps.python.org/pep-0001/), [RFC 2119](https://www.rfc-editor.org/rfc/rfc2119) and [RFC 8174](https://www.rfc-editor.org/rfc/rfc8174). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-motivation"></a>

# Motivation

- **Lost carts.** Customers browse on the phone and buy on the laptop, or the reverse. Today each client keeps its own cart, so the second device starts empty, and part of what the customer chose is never bought [2].
- **Offline edits.** The mobile app is used on trains and in shops with poor coverage. A customer who adds an item offline expects it in the cart when the connection returns, and on the web afterwards.
- **One cart, one owner.** The Cart and Pricing module already owns carts and prices; a second copy elsewhere would create two answers to "what is in my cart?" [3].

Goals: one cart per signed-in customer; offline edits on mobile merged without losing an added item; a change visible on the other device within five seconds at p95 [1]; prices always computed at checkout. Non-goals: carts shared between customers; anonymous carts across devices.

<a id="sec-proposal"></a>

# Proposal and Detailed Design

[Figure 1](#fig-design) shows the design. Both backends for frontend call the cart interface of the Cart and Pricing module; neither reads its tables. The module publishes `CartChanged` when a cart changes, and the mobile backend turns it into a push notification so that an open app refreshes [1]. The web storefront reads the cart through its query cache when a page opens, as it does for other server data [4].

<a id="fig-design"></a>

![The web backend for frontend and the mobile backend for frontend call the cart interface of the Cart and Pricing module to read and change the cart. The cart service in the module writes cart lines to the cart schema and publishes CartChanged through its outbox to the mobile backend. The mobile backend turns CartChanged into a push notification for the app. At checkout, Ordering asks Cart and Pricing for a final quote.](draft_files/diagram-1.svg)

Figure 1. Component diagram: Saved carts: components

<a id="sec-cart_model"></a>

## The cart model

A cart holds lines; a line holds a product and a quantity, with a version and the time of its last change. The cart stores no price: the price is computed when the cart is shown and again, finally, at checkout through Pricing, so a cart saved for a week never shows last week's price at checkout [1]. Each line has a client-generated identifier, so that a change replayed after a lost connection is recognised and applied once [5].

| Operation | Effect | Idempotency |
| :--- | :--- | :--- |
| `addItem(product, quantity)` | Adds a line, or raises the quantity of the existing line for that product | Client line identifier |
| `changeLine(line, quantity)` | Sets the quantity; zero removes the line | Line version |
| `getCart()` | Returns lines with current prices and the cart version | — |
| `mergeLines(changes)` | Applies a batch of offline changes with the merge rule below | Client line identifiers |

<a id="sec-offline_conflicts"></a>

## Offline edits and conflicts

The mobile app queues changes made offline and sends them as one `mergeLines` call when the connection returns. Two devices can change the same cart while one is offline, so the rule is stated here, not left to whichever write arrives last [5]:

- **Added lines are merged.** A line added on either device is kept. Adding the same product on both devices keeps one line with the larger quantity.
- **Changed lines: last writer wins, per line.** When both devices change the quantity of the same line, the change with the later timestamp wins for that line only; other lines are unaffected [1].
- **Removal wins over an older change.** A removal later than the other device's change removes the line; an earlier removal is overridden by a later change.

[Figure 2](#fig-merge) shows the common case: the phone adds a line offline while the laptop changes another, and both survive.

<a id="fig-merge"></a>

![Offline, the mobile app adds a tent to its queued changes. Meanwhile the web backend changes the quantity of boots in the cart through the cart interface. When the phone reconnects, the mobile backend sends the queued tent line with mergeLines; the cart interface keeps both the new tent line and the changed boots line and publishes CartChanged; the mobile backend receives it and the web page shows both lines on its next read.](draft_files/diagram-2.svg)

Figure 2. Sequence diagram: An offline edit merged with an online one

<a id="sec-guest_cart"></a>

## Signing in with a guest cart

A customer can fill a cart before signing in. On sign-in, the guest cart's lines are merged into the saved cart with the same rule as an offline batch, and the guest cart is deleted. Anonymous carts are not shared across devices.

<a id="sec-measures"></a>

## Measures

| Measure | Target | How it is measured |
| :--- | :--- | :--- |
| Time from a change to its visibility on another device | p95 within 5 seconds [1] | Synthetic journey in pre-production on every release; event age at the mobile backend in production |
| Lines lost in a merge | None | Property-based tests of the merge rule with random interleavings |
| Cart read latency at the backend for frontend | p95 within 150 ms | Component test on every merge [2] |

<a id="sec-alternatives_considered"></a>

# Alternatives Considered

| Option | Why not chosen |
| :--- | :--- |
| Cart in the browser, synchronized to a `cart_sync` table in the `ordering` schema, read directly by the mobile backend (version 1) | Placed cart data in a schema another module owns, and let a client backend bypass the module interface [1] |
| Browser-only and app-only carts, as today | Does not meet the goal; recorded in the decision record as the baseline |
| Conflict-free replicated data type for the cart | Merges without a server rule, but a cart is not collaborative data and the simple per-line rule covers every case the product team listed [5] |
| A separate cart service | No measured reason to distribute; Cart and Pricing change together and already form one module [3] |

<a id="sec-drawbacks_and_risks"></a>

# Drawbacks and Risks

- Last-writer-wins depends on device clocks. A phone with a wrong clock can win a conflict it should lose; the server replaces a client timestamp more than five minutes from its own time with the server's arrival time.
- `CartChanged` adds load to the broker and to the push service. One event per change, at most one push per cart every ten seconds.
- A customer who removes an item on one device and adds it on another may be surprised by the result; the product team accepted the rule after reading the examples above.

<a id="sec-migration_and_rollout"></a>

# Migration and Rollout

1. Add versions and client line identifiers to cart lines, with an expand-and-contract schema change.
2. Release `mergeLines` and `CartChanged` behind a flag; the web storefront reads the saved cart for staff accounts.
3. Turn the flag on for 10% of signed-in customers, then for all, watching the five-second measure.
4. Release the mobile app version that queues offline changes and listens for the push.

Each step can be undone by turning the flag off; carts stay in the same schema throughout.

<a id="sec-security_and_privacy"></a>

# Security and Privacy

A cart belongs to one customer: every operation checks that the cart's owner is the signed-in customer, and the cart identifier never comes from the client. A cart holds products and quantities, not personal data beyond the customer reference; abandoned carts are deleted after 90 days [2].

<a id="sec-open_questions"></a>

# Open Questions

1. Should a saved cart survive sign-out on a shared computer? Proposed: no, the web client clears its copy on sign-out.
2. Should customers be told when an offline change lost a conflict? Proposed: not in the first release; measured through support contacts.

<a id="sec-changes_after_review"></a>

# Changes after review

| Review finding | Change in this version |
| :--- | :--- |
| AR-01 Cart data in the `ordering` schema | Cart lines stay in the Cart and Pricing module's schema |
| AR-02 Mobile backend reads the table directly | The mobile backend calls the cart interface |
| AR-03 No conflict rule for offline edits | Merge of added lines; last writer wins per line |
| AR-04 No measure for synchronization delay | p95 within five seconds, measured in pre-production and production |
| AR-05 Prices stored in the synchronized cart | Product and quantity only; price at checkout |
| AR-06 No decision record | Decision record 0005 added, with the rejected options |

<a id="sec-decision_record"></a>

# Decision Record

Accepted on 2026-12-11. The placement of the cart and the conflict rule are recorded in decision record 0005; the review is recorded in the architecture review of 2026-12-03.

<a id="sec-references"></a>

# References

The handbook passages cited above, Appendix A.6 in particular.

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.6: Reviewing a design proposal, saved carts across devices*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/appendices/appendix-a-worked-cases.qmd
2. DocForge software architecture examples (2026). *Saved carts case: illustrative assumptions (cases/saved-carts/assumptions.yaml)*.
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 6.4: Communication and data between modules*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch06-modularity.qmd
4. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 13.8: Rebuilding the storefront client*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch13-front-end-architecture.qmd
5. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 13.6: Offline, mobile and cross-platform clients*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch13-front-end-architecture.qmd
