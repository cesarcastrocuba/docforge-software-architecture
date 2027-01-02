# Keep saved carts in the Cart and Pricing module, merged per line across devices

2025-09-11
<a id="sec-context"></a>

# Context and Problem Statement

Customers want their cart to follow them between the web storefront and the mobile app. Today each client keeps its own cart, so a customer who adds items on the phone finds an empty cart on the laptop. The mobile app is often used with poor coverage, so changes made offline must reach the cart when the connection returns [1].

The first proposal stored the cart in the browser, synchronized it to a new `cart_sync` table in the `ordering` schema and let the mobile backend read that table directly. The design review found that it placed cart data in a schema another module owns, bypassed the module interface, and left the behaviour undefined when two devices edit the cart offline [2]. It also noted that the proposal had no decision record.

Where should a saved cart live, and what rule decides the result when two devices change it?

This document follows [MADR 4.0.0](https://adr.github.io/madr/). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-decision_drivers"></a>

# Decision Drivers

In order of weight:

1. One owner for cart data, reached only through its module interface [3].
2. No item a customer added is lost when devices edit the cart offline.
3. A change visible on the other device within five seconds at p95 [2].
4. Prices at checkout always current.
5. No change in Ordering, and nothing new for the platform team to run.

<a id="sec-considered_options"></a>

# Considered Options

- Saved cart in the Cart and Pricing module, merged per line
- Browser and app carts synchronized to a table in the ordering schema
- Browser-only and app-only carts
- Cart as a conflict-free replicated data type on the clients

<a id="sec-decision_outcome"></a>

# Decision Outcome

Chosen option: "Saved cart in the Cart and Pricing module, merged per line", because it is the only option that meets drivers 1 to 4 and needs no change in Ordering. The cart stays in the module's schema; both backends for frontend call the module's interface; offline changes arrive as one batch and are merged with a stated rule: added lines are kept, and when both devices change the same line, the later change wins for that line only [2]. The cart stores products and quantities, never prices. One new event, `CartChanged`, tells the mobile client that the cart changed.

Status: accepted. The browser-only option is kept in this record as the baseline the feature replaces.

<a id="sec-consequences"></a>

## Consequences

- Good, because the cart has one owner and one system of record; the architecture tests that forbid cross-schema access keep holding.
- Good, because no added item is lost in a merge, and the rule can be explained to customers and tested.
- Good, because prices are computed at checkout through Pricing, so a cart saved for a week never shows last week's price.
- Bad, because last-writer-wins depends on device clocks for offline changes. The app sends its own time with each batch, and the server uses it to correct the timestamps; a clock changed between the edit and the synchronization is the remaining gap.
- Bad, because every cart change now publishes an event, which adds load to the broker and the push service.
- Neutral, because the web storefront needs a network call to read the cart on page load, which its query cache already makes for other server data [4].

<a id="sec-confirmation"></a>

## Confirmation

| Test or control | Pass condition |
| :--- | :--- |
| Architecture tests | No module other than Cart and Pricing reads the `cart` schema; no backend for frontend reads any schema |
| Property-based tests of the merge rule | No added line lost, and no older change beating a newer one, for random interleavings of offline and online changes, clock errors and delays |
| Synthetic journey across two devices in pre-production | Change visible on the other device within 5 seconds at p95 |
| Contract test for `CartChanged` | Schema registered; mobile backend's consumer passes |

Review trigger: customers ask to share a cart with other people, which would make the cart collaborative data and reopen the replicated-data-type option; or support contacts about lost cart changes exceed a level agreed with the product owner.

<a id="sec-pros_and_cons"></a>

# Pros and Cons of the Options

## Saved cart in the Cart and Pricing module, merged per line

- Good, because it reuses the existing module and interfaces [2].
- Good, because the merge rule is explicit and testable.
- Bad, because the rule depends on device clocks for offline changes, which the server has to correct.

## Browser and app carts synchronized to a table in the ordering schema

- Good, because the clients keep working from a local copy.
- Bad, because cart data lands in a schema owned by Ordering, and the mobile backend reads it directly, bypassing the module interface [2].
- Bad, because it stores prices, which go stale before checkout.

## Browser-only and app-only carts

- Good, because nothing changes and nothing new runs.
- Bad, because the customer's cart does not follow them; the feature is not delivered.

## Cart as a conflict-free replicated data type on the clients

- Good, because concurrent edits merge without a server rule [1].
- Neutral, because it suits collaborative data, which a single customer's cart is not.
- Bad, because both clients would need the same library and data format, and the merged result would still need the module to accept it.

<a id="sec-more_information"></a>

# More Information

- Derived from the handbook's worked case on reviewing a design proposal, Appendix A.6.
- The RFC in this case describes the design, its measures and its rollout.
- The architecture review records the six findings on the first proposal, the two of the second reading and their resolution.

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 13.6: Offline, mobile and cross-platform clients*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch13-front-end-architecture.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.6: Reviewing a design proposal, saved carts across devices*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 6.4: Communication and data between modules*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch06-modularity.qmd
4. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 13.8: Rebuilding the storefront client*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch13-front-end-architecture.qmd
