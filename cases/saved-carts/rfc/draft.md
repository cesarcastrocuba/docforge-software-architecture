---
title: "Saved Carts Across Devices"
doc_type: rfc
rfc_id: 7
status: "accepted"
resulting_adr: 5
authors:
  - "Storefront team"
reviewers:
  - "Ordering team's software architect"
  - "Mobile team lead"
  - "Pricing team lead"
created: "2026-12-01"
review_until: "2026-12-11"
language: en
---

# Summary {#sec-summary}

Customers who add items on one device find an empty cart on another. This RFC proposes that a signed-in customer's cart follows them across the web storefront and the mobile app, including edits made offline, with a change visible on another device within five seconds at p95. The cart stays where it is owned today, in the Cart and Pricing module of the Order service core; the clients reach it through their backends for frontend, and the mobile app is told of changes by one new event, `CartChanged` [@carts-handbook-a6].

This is the second version. The first stored the cart in a new table in the `ordering` schema and let the mobile backend read it directly; the design review classified three findings as Major, and this version resolves all six findings it recorded. The section *Changes after review* lists them.

<!-- standards -->

# Motivation {#sec-motivation}

- **Lost carts.** Customers browse on the phone and buy on the laptop, or the reverse. Today each client keeps its own cart, so the second device starts empty, and part of what the customer chose is never bought [@carts-assumptions].
- **Offline edits.** The mobile app is used on trains and in shops with poor coverage. A customer who adds an item offline expects it in the cart when the connection returns, and on the web afterwards.
- **One cart, one owner.** The Cart and Pricing module already owns carts and prices; a second copy elsewhere would create two answers to "what is in my cart?" [@carts-handbook-6-4].

Goals: one cart per signed-in customer; offline edits on mobile merged without losing an added item; a change visible on the other device within five seconds at p95 [@carts-handbook-a6]; prices always computed at checkout. Non-goals: carts shared between customers; anonymous carts across devices.

# Proposal and Detailed Design {#sec-proposal}

@fig-design shows the design. Both backends for frontend call the cart interface of the Cart and Pricing module; neither reads its tables. The module publishes `CartChanged` when a cart changes, and the mobile backend turns it into a push notification so that an open app refreshes [@carts-handbook-a6]. The web storefront reads the cart through its query cache when a page opens, as it does for other server data [@carts-handbook-13-8].

```diagram
type: c4-component
id: fig-design
title: "Saved carts: components"
orientation: landscape
alt: "The web backend for frontend and the mobile backend for frontend call the cart interface of the Cart and Pricing module to read and change the cart. The cart service in the module writes cart lines to the cart schema and publishes CartChanged through its outbox to the mobile backend. The mobile backend turns CartChanged into a push notification for the app. At checkout, Ordering asks Cart and Pricing for a final quote."
elements:
  - {id: webbff, kind: container, external: true, label: "Web BFF", technology: "Storefront team", description: "Pages and checkout", at: [0, 0]}
  - {id: mobilebff, kind: container, external: true, label: "Mobile BFF", technology: "Mobile team", description: "App screens, push", at: [1, 0]}
  - {id: api, kind: component, label: "Cart interface", technology: "Module API", description: "addItem, changeLine, getCart, mergeLines", at: [0, 1]}
  - {id: cartsvc, kind: component, label: "Cart service", technology: "Module implementation", description: "Lines, versions, merge rule", at: [1, 1]}
  - {id: ordering, kind: component, label: "Ordering", technology: "Module", description: "Final quote at checkout", at: [0, 2]}
  - {id: db, kind: database, external: true, label: "cart schema", technology: "Relational", at: [1, 2]}
relations:
  - {from: webbff, to: api, label: "Read, change"}
  - {from: mobilebff, to: api, label: "Read, change, merge"}
  - {from: api, to: cartsvc, label: "Commands, queries"}
  - {from: cartsvc, to: db, label: "Lines with versions"}
  - {from: cartsvc, to: mobilebff, label: "CartChanged, via outbox"}
  - {from: ordering, to: api, label: "Final quote"}
```

## The cart model {#sec-cart_model}

A cart holds lines; a line holds a product and a quantity, with a version and the time of its last change. The cart stores no price: the price is computed when the cart is shown and again, finally, at checkout through Pricing, so a cart saved for a week never shows last week's price at checkout [@carts-handbook-a6]. Each line has a client-generated identifier, so that a change replayed after a lost connection is recognised and applied once [@carts-handbook-13-6].

| Operation | Effect | Idempotency |
| :--- | :--- | :--- |
| `addItem(product, quantity)` | Adds a line, or raises the quantity of the existing line for that product | Client line identifier |
| `changeLine(line, quantity)` | Sets the quantity; zero removes the line | Line version |
| `getCart()` | Returns lines with current prices and the cart version | — |
| `mergeLines(changes)` | Applies a batch of offline changes with the merge rule below | Client line identifiers |

## Offline edits and conflicts {#sec-offline_conflicts}

The mobile app queues changes made offline and sends them as one `mergeLines` call when the connection returns. Two devices can change the same cart while one is offline, so the rule is stated here, not left to whichever write arrives last [@carts-handbook-13-6]:

- **Added lines are merged.** A line added on either device is kept. Adding the same product on both devices keeps one line with the larger quantity.
- **Changed lines: last writer wins, per line.** When both devices change the quantity of the same line, the change with the later timestamp wins for that line only; other lines are unaffected [@carts-handbook-a6].
- **Removal wins over an older change.** A removal later than the other device's change removes the line; an earlier removal is overridden by a later change.

@fig-merge shows the common case: the phone adds a line offline while the laptop changes another, and both survive.

```diagram
type: sequence
id: fig-merge
title: "An offline edit merged with an online one"
alt: "Offline, the mobile app adds a tent to its queued changes. Meanwhile the web backend changes the quantity of boots in the cart through the cart interface. When the phone reconnects, the mobile backend sends the queued tent line with mergeLines; the cart interface keeps both the new tent line and the changed boots line and publishes CartChanged; the mobile backend receives it and the web page shows both lines on its next read."
participants:
  - {id: mobilebff, kind: container, external: true, label: "Mobile BFF"}
  - {id: api, kind: container, label: "Cart interface"}
  - {id: webbff, kind: container, external: true, label: "Web BFF"}
messages:
  - {from: webbff, to: api, label: "changeLine(boots, 2)"}
  - {from: api, to: webbff, label: "Cart version 8", kind: reply}
  - {from: mobilebff, to: api, label: "mergeLines([add tent])"}
  - {from: api, to: mobilebff, label: "Cart version 9: boots 2, tent 1", kind: reply}
  - {from: api, to: mobilebff, label: "CartChanged(version 9)", kind: async}
  - {from: webbff, to: api, label: "getCart()"}
  - {from: api, to: webbff, label: "boots 2, tent 1", kind: reply}
```

## Signing in with a guest cart {#sec-guest_cart}

A customer can fill a cart before signing in. On sign-in, the guest cart's lines are merged into the saved cart with the same rule as an offline batch, and the guest cart is deleted. Anonymous carts are not shared across devices.

## Measures {#sec-measures}

| Measure | Target | How it is measured |
| :--- | :--- | :--- |
| Time from a change to its visibility on another device | p95 within 5 seconds [@carts-handbook-a6] | Synthetic journey in pre-production on every release; event age at the mobile backend in production |
| Lines lost in a merge | None | Property-based tests of the merge rule with random interleavings |
| Cart read latency at the backend for frontend | p95 within 150 ms | Component test on every merge [@carts-assumptions] |

# Alternatives Considered {#sec-alternatives_considered}

| Option | Why not chosen |
| :--- | :--- |
| Cart in the browser, synchronized to a `cart_sync` table in the `ordering` schema, read directly by the mobile backend (version 1) | Placed cart data in a schema another module owns, and let a client backend bypass the module interface [@carts-handbook-a6] |
| Browser-only and app-only carts, as today | Does not meet the goal; recorded in the decision record as the baseline |
| Conflict-free replicated data type for the cart | Merges without a server rule, but a cart is not collaborative data and the simple per-line rule covers every case the product team listed [@carts-handbook-13-6] |
| A separate cart service | No measured reason to distribute; Cart and Pricing change together and already form one module [@carts-handbook-6-4] |

# Drawbacks and Risks {#sec-drawbacks_and_risks}

- Last-writer-wins depends on device clocks. A phone with a wrong clock can win a conflict it should lose; the server replaces a client timestamp more than five minutes from its own time with the server's arrival time.
- `CartChanged` adds load to the broker and to the push service. One event per change, at most one push per cart every ten seconds.
- A customer who removes an item on one device and adds it on another may be surprised by the result; the product team accepted the rule after reading the examples above.

# Migration and Rollout {#sec-migration_and_rollout}

1. Add versions and client line identifiers to cart lines, with an expand-and-contract schema change.
2. Release `mergeLines` and `CartChanged` behind a flag; the web storefront reads the saved cart for staff accounts.
3. Turn the flag on for 10% of signed-in customers, then for all, watching the five-second measure.
4. Release the mobile app version that queues offline changes and listens for the push.

Each step can be undone by turning the flag off; carts stay in the same schema throughout.

# Security and Privacy {#sec-security_and_privacy}

A cart belongs to one customer: every operation checks that the cart's owner is the signed-in customer, and the cart identifier never comes from the client. A cart holds products and quantities, not personal data beyond the customer reference; abandoned carts are deleted after 90 days [@carts-assumptions].

# Open Questions {#sec-open_questions}

1. Should a saved cart survive sign-out on a shared computer? Proposed: no, the web client clears its copy on sign-out.
2. Should customers be told when an offline change lost a conflict? Proposed: not in the first release; measured through support contacts.

# Changes after review {#sec-changes_after_review}

| Review finding | Change in this version |
| :--- | :--- |
| AR-01 Cart data in the `ordering` schema | Cart lines stay in the Cart and Pricing module's schema |
| AR-02 Mobile backend reads the table directly | The mobile backend calls the cart interface |
| AR-03 No conflict rule for offline edits | Merge of added lines; last writer wins per line |
| AR-04 No measure for synchronization delay | p95 within five seconds, measured in pre-production and production |
| AR-05 Prices stored in the synchronized cart | Product and quantity only; price at checkout |
| AR-06 No decision record | Decision record 0005 added, with the rejected options |

# Decision Record {#sec-decision_record}

Accepted on 2026-12-11. The placement of the cart and the conflict rule are recorded in decision record 0005; the review is recorded in the architecture review of 2026-12-03.

# References {#sec-references}

The handbook passages cited above, Appendix A.6 in particular.
