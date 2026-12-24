---
title: "Domain Model: The Checkout"
subtitle: "Subdomains, bounded contexts, context map, language and the Order aggregate"
doc_type: "domain-model"
domain: "Online retail checkout"
version: "1.2.0"
status: "Approved"
owner: "Ordering team"
language: "en"
date: "2026-03-02"
diagram_style: "outline"
data:
  contexts: "data/contexts.yaml"
  relationships: "data/relationships.yaml"
  terms: "data/terms.yaml"
  aggregates: "data/aggregates.yaml"
document_control:
  version: "1.2.0"
  status: "Approved"
  owner: "Ordering team"
  reviewers:
    - "Catalogue team lead"
    - "Domain expert, order operations"
    - "Finance systems team lead"
  approvers:
    - "Head of engineering"
  history:
    - version: "0.9.0"
      date: "2024-05-17"
      author: "Rebuild team"
      changes: "Boundaries from the legacy analysis and two big-picture event-storming sessions"
    - version: "1.0.0"
      date: "2024-07-05"
      author: "Ordering team"
      changes: "Relationships in detail, alternatives on record, the Order aggregate from the design-level session"
    - version: "1.1.0"
      date: "2025-07-18"
      author: "Ordering team"
      changes: "First-year review: metrics on the canvases, terms revised with the renames in code"
    - version: "1.2.0"
      date: "2026-03-02"
      author: "Ordering team"
      changes: "Owners after the move to stream-aligned teams; Payment runs as a service of its own with the same model"
---

# Domain Overview {#sec-domain_overview}

The checkout turns a customer's cart into a priced, paid and confirmed order and hands it to the warehouse, finance and customer care. The old system had grown around one `Order` table used by sales, the warehouse and finance: a change in one area routinely broke another, and a new promotion type took months [@order-handbook-8-7]. This model set the boundaries for the rebuild in 2024 and has been kept current since: it now records what the first year showed and which team owns each context.

The boundaries come from evidence, not from a blank page. A two-week analysis of the legacy system gave the first hypothesis: column usage by department, a change-coupling map from five years of history and twenty-three terms used with more than one meaning. Two big-picture event-storming sessions, one for the purchase flow and one for post-purchase processes, then tested it with 180 events and 25 hot spots, and found three meanings of "order" [@order-handbook-8-7]. The sessions moved one boundary: returns, first placed in Fulfilment, are driven by customer-service rules and became a Customer Care context [@order-handbook-8-7].

| Subdomain | Type | Bounded context(s) | Investment decision |
| --- | --- | --- | --- |
| Pricing and promotions | Core | Pricing | Build with a rich domain model; best team |
| Ordering | Core | Ordering, Payment | Build with a rich domain model |
| Catalogue | Supporting | Catalogue | Build simply; read-optimized service |
| Fulfilment | Supporting | Fulfilment | Build; anti-corruption layer over the warehouse system |
| Payment processing | Generic | External provider | Adopt; gateway in the Payment context |
| Tax calculation | Generic | External service | Adopt; plug-ins per market in Pricing |
| Identity | Generic | Identity service | Adopt; conformist |
| Email delivery | Generic | Notification | Adopt a service; thin context |

: Subdomains and the investment each receives {#tbl-subdomains}

<!-- standards -->

# Bounded Contexts {#sec-bounded_contexts}

The model has nine bounded contexts. Three are core and receive the rich domain models; the supporting contexts are built simply and the generic ones wrap an adopted service. The rebuild began with an ordering team and a catalogue team of four developers each; eighteen months later the contexts belonged to stream-aligned teams [@swa-handbook-a7]. The catalogue names the current owner and, in brackets, the earlier one. The payment team was the last to form, when an audit asked for separate controls on payment data. Finance belongs to the finance systems team, outside the checkout [@order-handbook-8-7].

<!-- context-catalog -->

Pricing and Ordering are modules of the core deployable unit; Catalogue is a separate service; Fulfilment is a separate system integrated through events [@order-handbook-8-7]. Payment was a module of the core for its first eighteen months and has been a service since February 2026. Its commands, events and terms stayed the same, which is the evidence that the boundary was drawn around the language and could outlive one deployment.

# Context Map {#sec-context_map}

Ordering is the hub of the map. It is downstream of Pricing, from which it takes only the quote, and upstream of every context that reacts to an order, through an open-host service and a published language of order events [@order-handbook-8-7]. Ordering and Payment are partners with a small shared kernel. Identity is consumed as a conformist.

```diagram
id: fig-context-map
type: context-map
title: "Checkout context map"
layout: grid
contexts:
  - {id: catalogue, name: Catalogue, kind: supporting, team: Catalogue team, at: [0, 0]}
  - {id: pricing, name: Pricing, kind: core, team: Pricing team, at: [0, 1]}
  - {id: identity, name: Identity, kind: generic, team: Platform team, at: [0, 2]}
  - {id: payment, name: Payment, kind: core, team: Payment team, at: [1, 0]}
  - {id: ordering, name: Ordering, kind: core, team: Ordering team, at: [1, 1]}
  - {id: notification, name: Notification, kind: generic, team: Fulfilment team, at: [1, 2]}
  - {id: fulfilment, name: Fulfilment, kind: supporting, team: Fulfilment team, at: [2, 0]}
  - {id: finance, name: Finance, kind: supporting, team: Finance systems team, at: [2, 1]}
  - {id: customer-care, name: Customer Care, kind: supporting, team: Fulfilment team, at: [2, 2]}
relationships:
  - {upstream: catalogue, downstream: pricing, patterns: [customer-supplier]}
  - {upstream: pricing, downstream: ordering, patterns: [customer-supplier]}
  - {upstream: identity, downstream: ordering, patterns: [conformist]}
  - {upstream: ordering, downstream: payment, patterns: [partnership, shared-kernel]}
  - {upstream: ordering, downstream: notification, patterns: [open-host-service, published-language]}
  - {upstream: ordering, downstream: fulfilment, patterns: [open-host-service, published-language]}
  - {upstream: ordering, downstream: finance, patterns: [open-host-service, published-language]}
  - {upstream: ordering, downstream: customer-care, patterns: [open-host-service, published-language]}
```

<!-- context-relationships -->

Two anti-corruption layers do not appear as relationships between contexts because they face systems outside the model. Fulfilment translates the warehouse system's pick lists and status codes into shipments, and Payment translates the provider's decline codes into four domain outcomes, so that the `Order` aggregate never sees them [@order-handbook-9-7]. The external tax service is reached through an adapter in Pricing. Loyalty and analytics also subscribe to the order events, but they are outside the checkout domain and are left off the map.

# Bounded Context Canvases {#sec-context_canvases}

The three core contexts have a full canvas; the supporting and generic ones record their classification and role. The metrics are those the team measured in the first year [@order-handbook-8-7] [@order-handbook-9-7]. The glossaries behind the canvases were revised eleven times in that year, and each revision was followed by the renaming in code [@order-handbook-8-7].

<!-- context-canvas -->

# Ubiquitous Language {#sec-ubiquitous_language}

Each term means one thing inside its context. The three meanings of "order" became three terms: `Order` in Ordering, `Shipment` in Fulfilment and `Invoice` in Finance [@order-handbook-8-7]. Each context links its glossary from its module documentation, so names in code can be checked against it.

<!-- ubiquitous-language -->

# Aggregates {#sec-aggregates}

The design-level event-storming session of the Ordering context found five true invariants and three eventual rules: loyalty points, stock-reservation release and customer notification [@order-handbook-9-7]. The invariants bind the order, its lines and its payment attempts, so they form one aggregate changed in one transaction; the eventual rules run in handlers after commit through the outbox.

<!-- aggregate-catalog -->

@fig-order-model shows the elements of the Ordering model. `Order` is the only entry point: lines and payment attempts are changed through it, and `OrderRepository` loads and saves whole orders with a version check [@order-handbook-9-7].

```diagram
id: fig-order-model
type: class-diagram
title: "Ordering model around the Order aggregate"
classes:
  - {id: cart, name: Cart, stereotype: factory, operations: ["+ checkout(quote: Quote): Order"], at: [0, 0]}
  - {id: order, name: Order, stereotype: aggregate root, attributes: ["- id: OrderId", "- state: OrderState", "- version: int", "- shippedAt: Instant [0..1]"], operations: ["+ startPaymentAttempt(amount): PaymentAttempt", "+ recordPaymentOutcome(id, outcome): void", "+ cancel(requestedAt: Instant): void", "+ recordShipment(shippedAt: Instant): void"], at: [0, 1]}
  - {id: repo, name: OrderRepository, stereotype: repository, operations: ["+ get(id: OrderId): Order", "+ save(order: Order): void"], at: [0, 2]}
  - {id: line, name: OrderLine, stereotype: value object, attributes: ["- sku: Sku", "- quantity: Quantity", "- unitPrice: Money"], at: [1, 0]}
  - {id: attempt, name: PaymentAttempt, stereotype: entity, attributes: ["- paymentAttemptId: Id", "- amount: Money", "- outcome: Outcome [0..1]"], at: [1, 1]}
  - {id: address, name: DeliveryAddress, stereotype: value object, attributes: ["- lines: String[1..4]", "- country: Country"], at: [1, 2]}
relations:
  - {from: cart, to: order, kind: dependency, label: creates}
  - {from: order, to: line, kind: composition, from_multiplicity: "1", to_multiplicity: "1..*"}
  - {from: order, to: attempt, kind: composition, from_multiplicity: "1", to_multiplicity: "0..*"}
  - {from: order, to: address, kind: composition, from_multiplicity: "1", to_multiplicity: "1"}
  - {from: repo, to: order, kind: dependency, label: loads and saves}
```

@fig-order-states shows the order's states, written down before the code because every consumer and every screen depends on them [@order-handbook-9-7]. Each transition is a method on the aggregate that checks the invariants; those that other contexts react to record a domain event. A cancellation asked for while a payment is in progress does not change the state at once: the order records the request and becomes `CANCELLED` if the authorization arrives or the attempt fails for a technical reason, or `REJECTED` if the payment is declined. Every attempt that was authorized by then is voided. When no attempt is in progress, a pending order is cancelled at once [@order-assumptions]. An order paid with a gift card and a card has one attempt for each, one after the other, and stays `PAYMENT_PENDING` until the authorizations add up to its total.

```diagram
id: fig-order-states
type: state-machine
title: "Order states"
states:
  - {id: start, kind: initial, at: [0, 0]}
  - {id: accepted, label: ACCEPTED, entry: reserve stock, at: [0, 1]}
  - {id: pending, label: PAYMENT_PENDING, entry: authorize, at: [1, 1]}
  - {id: rejected, label: REJECTED, entry: release stock, at: [1, 2]}
  - {id: confirmed, label: CONFIRMED, at: [2, 1]}
  - {id: cancelled, label: CANCELLED, entry: "release, void or refund", at: [1, 0]}
  - {id: endc, kind: final, at: [2, 0]}
  - {id: endr, kind: final, at: [2, 2]}
transitions:
  - {from: start, to: accepted}
  - {from: accepted, to: pending, trigger: payment started}
  - {from: accepted, to: rejected, trigger: no stock}
  - {from: accepted, to: cancelled, trigger: cancel}
  - {from: pending, to: confirmed, trigger: total authorized}
  - {from: pending, to: rejected, trigger: "declined, time over or stock lost"}
  - {from: pending, to: cancelled, trigger: cancel, guard: no attempt in progress}
  - {from: pending, to: cancelled, trigger: authorized or technical failure, guard: cancel requested}
  - {from: confirmed, to: confirmed, trigger: shipped}
  - {from: confirmed, to: cancelled, trigger: cancel, guard: not shipped}
  - {from: rejected, to: endr}
  - {from: cancelled, to: endc}
```

A shipped order stays `CONFIRMED` and refuses cancellation; it changes only through the returns process of Customer Care [@order-handbook-9-7].

# Design Decisions {#sec-design_decisions}

Two other ways of drawing the boundaries were considered and recorded [@order-handbook-8-7]:

- **One Sales context for Pricing, Ordering and Payment.** It matched the old system and avoided integration work between the three, but it kept the three meanings of "order" together and gave promotions, the fastest-changing rules, the release rhythm of payment handling, which changes slowly and under audit. Rejected.
- **One context per entity** (Cart, Order, Order Line, Invoice, Shipment). Rejected because the invariants span the order and its lines; splitting them would need distributed coordination for rules that are local by nature.

The chosen map separates contexts where language and rate of change differ, and keeps together what one invariant binds. Inside Ordering, two aggregate boundaries were also rejected: a larger aggregate holding a customer's open orders, which would make every order of a busy customer contend for one version, and `PaymentAttempt` as an aggregate of its own, which would break the invariant that authorizations sum to the order total [@order-handbook-9-7].

The rebuild does not replace the old system at once. An anti-corruption layer in front of the old `Order` table lets the new Ordering context read legacy orders in its own language, and capabilities move one at a time, starting with Pricing, the core subdomain with the highest rate of change [@order-handbook-8-7].

# Open Questions {#sec-open_questions}

| Question | Why it is open | Who decides | What would settle it |
| --- | --- | --- | --- |
| Should the pricing team own the cart as well as the quote? | Cart and Pricing were merged because they changed together in 71% of the commits that touched either [@order-handbook-6-6]; the storefront now changes the cart for reasons of its own | Pricing and storefront teams | The same count over the next year of commits, with saved carts included |
| Should `PaymentAttempt` leave the `Order` aggregate? | The boundary holds while an order has few attempts; it was to be revisited above about fifty [@order-handbook-9-7] | Ordering team | Orders with more than fifty attempts becoming common; gift cards did not change this [@order-handbook-9-7] |

: Questions left open at this version {#tbl-open-questions}
