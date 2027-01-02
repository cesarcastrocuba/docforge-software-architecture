# Domain Model: The Checkout

*Subdomains, bounded contexts, context map, language and the Order aggregate*

2026-03-02
<a id="sec-domain_overview"></a>

# Domain Overview

The checkout turns a customer's cart into a priced, paid and confirmed order and hands it to the warehouse, finance and customer care. The old system had grown around one `Order` table used by sales, the warehouse and finance: a change in one area routinely broke another, and a new promotion type took months [1]. This model set the boundaries for the rebuild in 2024 and has been kept current since: it now records what the first year showed and which team owns each context.

The boundaries come from evidence, not from a blank page. A two-week analysis of the legacy system gave the first hypothesis: column usage by department, a change-coupling map from five years of history and twenty-three terms used with more than one meaning. Two big-picture event-storming sessions, one for the purchase flow and one for post-purchase processes, then tested it with 180 events and 25 hot spots, and found three meanings of "order" [1]. The sessions moved one boundary: returns, first placed in Fulfilment, are driven by customer-service rules and became a Customer Care context [1].

<a id="tbl-subdomains"></a>**Table 1.** Subdomains and the investment each receives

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

This document follows Eric Evans, Domain-Driven Design: Tackling Complexity in the Heart of Software (2003), Vaughn Vernon, Implementing Domain-Driven Design (2013) and [DDD Crew, Bounded Context Canvas v5](https://github.com/ddd-crew/bounded-context-canvas). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-bounded_contexts"></a>

# Bounded Contexts

The model has nine bounded contexts. Three are core and receive the rich domain models; the supporting contexts are built simply and the generic ones wrap an adopted service. The rebuild began with an ordering team and a catalogue team of four developers each; eighteen months later the contexts belonged to stream-aligned teams [2]. The catalogue names the current owner and, in brackets, the earlier one. The payment team was the last to form, when an audit asked for separate controls on payment data. Finance belongs to the finance systems team, outside the checkout [1].

<a id="tbl-context-catalog"></a>**Table 2.** Bounded contexts

| ID | Context | Type | Team | Responsibility |
| :--- | :--- | :--- | :--- | :--- |
| ordering | Ordering | Core | Ordering team | Turns an accepted cart into an order and takes it through payment to a final state, enforcing the order's invariants. |
| payment | Payment | Core | Payment team (ordering team until February 2026) | Authorizes, captures, voids and refunds the payment attempts of an order, through the external provider for cards and from its own ledger for gift cards, and hides the provider's codes. |
| pricing | Pricing | Core | Pricing team (catalogue team until January 2026) | Prices a cart with stacked promotions and market tax plug-ins, and issues the quote that Ordering accepts. |
| catalogue | Catalogue | Supporting | Catalogue team | Publishes the products that can be sold and their attributes; built simply as a read-optimized service. |
| customer-care | Customer Care | Supporting | Fulfilment team | Handles returns and customer requests after shipment, under customer-service rules. |
| finance | Finance | Supporting | Finance systems team | Raises invoices from confirmed orders and settles them with the payment records. |
| fulfilment | Fulfilment | Supporting | Fulfilment team (separate system) | Turns confirmed orders into shipments and protects its model from the warehouse system with an anti-corruption layer. |
| identity | Identity | Generic | Platform team | Authenticates customers and issues the token claims every context accepts; adopted as a service. |
| notification | Notification | Generic | Fulfilment team (ordering team at first) | Sends customer e-mails through an adopted delivery service; a thin context. |

Pricing and Ordering are modules of the core deployable unit; Catalogue is a separate service; Fulfilment is a separate system integrated through events [1]. Payment was a module of the core for its first eighteen months and has been a service since February 2026. Its commands, events and terms stayed the same, which is the evidence that the boundary was drawn around the language and could outlive one deployment.

<a id="sec-context_map"></a>

# Context Map

Ordering is the hub of the map. It is downstream of Pricing, from which it takes only the quote, and upstream of every context that reacts to an order, through an open-host service and a published language of order events [1]. Ordering and Payment are partners with a small shared kernel. Identity is consumed as a conformist.

<a id="fig-context-map"></a>

![Elements: Catalogue (context), Pricing (context), Identity (context), Payment (context), Ordering (context), Notification (context), Fulfilment (context), Finance (context), Customer Care (context). Relations: U: Supplier / D: Customer; U: Supplier / D: Customer; D: CF; Partnership / Shared kernel; U: OHS, PL; U: OHS, PL; U: OHS, PL; U: OHS, PL.](draft_files/diagram-1.svg)

Figure 1. Context map diagram: Checkout context map

<a id="tbl-context-relationships"></a>**Table 3.** Context map relationships

| Upstream (U) | Downstream (D) | Patterns | Notes |
| :--- | :--- | :--- | :--- |
| Catalogue | Pricing | Customer-supplier | Pricing reads products and list prices from the catalogue's events and states the attributes it needs. |
| Identity | Ordering | Conformist | Ordering accepts the identity service's token claims as they are. |
| Ordering | Customer Care | Open host service, Published language | Customer Care reads order and shipment facts from the reporting store and owns the returns process. |
| Ordering | Finance | Open host service, Published language | Finance raises an Invoice from each confirmed order, which it reads from the reporting store fed by the order events. |
| Ordering | Fulfilment | Open host service, Published language | Fulfilment consumes the published language of order events; its own anti-corruption layer faces the warehouse system. |
| Ordering | Notification | Open host service, Published language | Notification turns order events into customer e-mails. |
| Ordering | Payment | Partnership, Shared kernel | The two plan changes to the payment commands together; the shared kernel is limited to identifiers and the Money type. |
| Pricing | Ordering | Customer-supplier | Ordering states its needs as a consumer contract; the quote is the only interface between them. |

Two anti-corruption layers do not appear as relationships between contexts because they face systems outside the model. Fulfilment translates the warehouse system's pick lists and status codes into shipments, and Payment translates the provider's decline codes into four domain outcomes, so that the `Order` aggregate never sees them [3]. The external tax service is reached through an adapter in Pricing. Loyalty and analytics also subscribe to the order events, but they are outside the checkout domain and are left off the map.

<a id="sec-context_canvases"></a>

# Bounded Context Canvases

The three core contexts have a full canvas; the supporting and generic ones record their classification and role. The metrics are those the team measured in the first year [1] [3]. The glossaries behind the canvases were revised eleven times in that year, and each revision was followed by the renaming in code [1].

## Ordering

<a id="tbl-canvas-ordering"></a>**Table 4.** Bounded Context Canvas: Ordering

| Canvas section | Content |
| :--- | :--- |
| Purpose | Accept an order, see it through payment to a final state exactly once and tell the rest of the business about it. |
| Strategic classification | Domain: Core; Business model: Revenue generator; Evolution: Custom built |
| Domain roles | Execution context, Gateway context |
| Inbound communication | Web and mobile backends for frontend: PlaceOrder and CancelOrder commands; Logistics partners: PlaceOrder through the partner channel; Payment: PaymentAuthorized and PaymentFailed events, the second with one of four reasons; Fulfilment: ShipmentDispatched event |
| Outbound communication | Pricing: quote request; Payment: AuthorizePayment, CapturePayment, VoidAuthorization and RefundPayment commands with a payment attempt identifier; Fulfilment, Notification, Loyalty and analytics: order events; Finance and Customer Care: the same events, read through the reporting store |
| Ubiquitous language | Order, Order number, Payment attempt, PAYMENT_PENDING |
| Business decisions | An order whose payment outcome is unknown waits in PAYMENT_PENDING and is resolved by reconciliation; A confirmed order may be cancelled only before shipment, compared on business time; A cancellation asked for while payment is in progress is recorded and applied when the outcome is known; Each use case changes one Order; other rules run after commit through the outbox |
| Assumptions | A customer's limit on unpaid orders is a soft rule, checked by a query and corrected afterwards |
| Verification metrics | Invariant violations reaching production: 0 in the first six months; Version conflicts: below 1 in 10,000 commands |
| Open questions | Revisit the aggregate boundary if orders with more than about fifty payment attempts become common |

## Payment

<a id="tbl-canvas-payment"></a>**Table 5.** Bounded Context Canvas: Payment

| Canvas section | Content |
| :--- | :--- |
| Purpose | Turn the provider's protocol and its more than forty decline codes into four failure reasons that Ordering understands. |
| Strategic classification | Domain: Core; Business model: Revenue generator; Evolution: Custom built |
| Domain roles | Gateway context |
| Inbound communication | Ordering: AuthorizePayment, CapturePayment, VoidAuthorization and RefundPayment commands; Backends for frontend: add, list and remove saved payment methods; the support screen looks them up; Payment provider: callbacks |
| Outbound communication | Ordering: PaymentAuthorized and PaymentFailed events; Payment provider: authorization and status calls through an adapter |
| Ubiquitous language | Authorization outcome |
| Business decisions | A retried callback with a known payment attempt identifier changes nothing; A payment call times out after 1.5 seconds; reconciliation asks the provider every five minutes |
| Verification metrics | Authorizations per payment attempt identifier: at most 1 |

## Pricing

<a id="tbl-canvas-pricing"></a>**Table 6.** Bounded Context Canvas: Pricing

| Canvas section | Content |
| :--- | :--- |
| Purpose | Give every cart the price the marketing team intends, with the promotions of the day and the tax rules of the market. |
| Strategic classification | Domain: Core; Business model: Revenue generator; Evolution: Custom built |
| Domain roles | Analysis context |
| Inbound communication | Web storefront: QuoteCart query; Catalogue: product and list-price events |
| Outbound communication | Ordering: quote, the only interface between the two contexts; External tax service: tax request through an adapter |
| Ubiquitous language | Cart, Promotion, Quote |
| Business decisions | Promotions are precomputed into the price list when a promotion changes; prices are not cached at checkout; Tax rules are plug-ins per market, so a new market adds a plug-in and configuration |
| Verification metrics | Lead time of a new promotion type: one to two weeks |
| Open questions | Should the pricing team own the cart as well as the quote? |

## Catalogue

<a id="tbl-canvas-catalogue"></a>**Table 7.** Bounded Context Canvas: Catalogue

| Canvas section | Content |
| :--- | :--- |
| Purpose | Publishes the products that can be sold and their attributes; built simply as a read-optimized service. |
| Strategic classification | Domain: Supporting; Business model: Engagement creator; Evolution: Product |
| Domain roles | Specification context |
| Ubiquitous language | Product |

## Customer Care

<a id="tbl-canvas-customer-care"></a>**Table 8.** Bounded Context Canvas: Customer Care

| Canvas section | Content |
| :--- | :--- |
| Purpose | Handles returns and customer requests after shipment, under customer-service rules. |
| Strategic classification | Domain: Supporting; Business model: Engagement creator; Evolution: Product |
| Domain roles | Execution context |
| Ubiquitous language | Return |

## Finance

<a id="tbl-canvas-finance"></a>**Table 9.** Bounded Context Canvas: Finance

| Canvas section | Content |
| :--- | :--- |
| Purpose | Raises invoices from confirmed orders and settles them with the payment records. |
| Strategic classification | Domain: Supporting; Business model: Compliance enforcer; Evolution: Product |
| Domain roles | Audit context |
| Ubiquitous language | Invoice |

## Fulfilment

<a id="tbl-canvas-fulfilment"></a>**Table 10.** Bounded Context Canvas: Fulfilment

| Canvas section | Content |
| :--- | :--- |
| Purpose | Turns confirmed orders into shipments and protects its model from the warehouse system with an anti-corruption layer. |
| Strategic classification | Domain: Supporting; Business model: Engagement creator; Evolution: Product |
| Domain roles | Execution context |
| Ubiquitous language | Shipment |

## Identity

<a id="tbl-canvas-identity"></a>**Table 11.** Bounded Context Canvas: Identity

| Canvas section | Content |
| :--- | :--- |
| Purpose | Authenticates customers and issues the token claims every context accepts; adopted as a service. |
| Strategic classification | Domain: Generic; Business model: Compliance enforcer; Evolution: Commodity |
| Domain roles | Gateway context |

## Notification

<a id="tbl-canvas-notification"></a>**Table 12.** Bounded Context Canvas: Notification

| Canvas section | Content |
| :--- | :--- |
| Purpose | Sends customer e-mails through an adopted delivery service; a thin context. |
| Strategic classification | Domain: Generic; Business model: Engagement creator; Evolution: Commodity |
| Domain roles | Gateway context |

<a id="sec-ubiquitous_language"></a>

# Ubiquitous Language

Each term means one thing inside its context. The three meanings of "order" became three terms: `Order` in Ordering, `Shipment` in Fulfilment and `Invoice` in Finance [1]. Each context links its glossary from its module documentation, so names in code can be checked against it.

<a id="tbl-ubiquitous-language"></a>**Table 13.** Ubiquitous language

| Term | Context | Definition |
| :--- | :--- | :--- |
| Product | Catalogue | An item that can be sold, with the attributes the storefront shows. |
| Return | Customer Care | A customer's request to send back shipped items, decided by customer-service rules. |
| Invoice | Finance | The financial record raised from a confirmed order; what the old system also called an order. |
| Shipment | Fulfilment | The unit of work of the warehouse, created from a confirmed order; what the old system also called an order. |
| Order | Ordering | A priced cart the customer has committed to pay, with its lines, payment attempts and state. |
| Order number | Ordering | The number the customer reads in e-mails and quotes to the contact centre; other systems refer to an order by its identifier. |
| Payment attempt | Ordering | One try to authorize the order total, or the part of it that one payment method pays, identified by a payment attempt identifier that makes retries idempotent. |
| PAYMENT_PENDING | Ordering | The state of an order whose payment outcome is not yet known; reconciliation resolves it. |
| Authorization outcome | Payment | The result of one attempt: authorized, unknown, or failed for one of four reasons (insufficient funds, card problem, suspected fraud, technical failure) translated from the provider's codes. |
| Cart | Pricing | The products a customer intends to buy, before an order exists; checking it out creates a valid Order. |
| Promotion | Pricing | A marketing rule that changes the price of a cart; several promotions can stack on one cart. |
| Quote | Pricing | The price of a cart at a given moment, with promotions and the market's taxes applied; the only thing Ordering takes from Pricing. |

<a id="sec-aggregates"></a>

# Aggregates

The design-level event-storming session of the Ordering context found five true invariants and three eventual rules: loyalty points, stock-reservation release and customer notification [3]. The invariants bind the order, its lines and its payment attempts, so they form one aggregate changed in one transaction; the eventual rules run in handlers after commit through the outbox.

<a id="tbl-aggregate-catalog"></a>**Table 14.** Aggregates

| ID | Aggregate | Context | Root |
| :--- | :--- | :--- | :--- |
| AGG-01 | Order | Ordering | Order |

<a id="tbl-aggregate-rules"></a>**Table 15.** Aggregate invariants and events

| ID | Invariants | Domain events |
| :--- | :--- | :--- |
| AGG-01 | Order lines cannot change after acceptance; Only one payment attempt may be in progress; Successful authorizations sum to the order total before confirmation; A confirmed order may be cancelled only before shipment; A rejected order cannot be confirmed | OrderAccepted, OrderConfirmed, OrderRejected, OrderCancelled, OrderCancellationRequested |

[Figure 2](#fig-order-model) shows the elements of the Ordering model. `Order` is the only entry point: lines and payment attempts are changed through it, and `OrderRepository` loads and saves whole orders with a version check [3].

<a id="fig-order-model"></a>

![Elements: cart (structure), order (structure), repo (structure), line (structure), attempt (structure), address (structure). Relations: creates; related; related; related; loads and saves.](draft_files/diagram-2.svg)

Figure 2. Class diagram: Ordering model around the Order aggregate

[Figure 3](#fig-order-states) shows the order's states, written down before the code because every consumer and every screen depends on them [3]. Each transition is a method on the aggregate that checks the invariants; those that other contexts react to record a domain event. A cancellation asked for while a payment is in progress does not change the state at once: the order records the request and becomes `CANCELLED` if the authorization arrives or the attempt fails for a technical reason, or `REJECTED` if the payment is declined. Every attempt that was authorized by then is voided. When no attempt is in progress, a pending order is cancelled at once [4]. An order paid with a gift card and a card has one attempt for each, one after the other, and stays `PAYMENT_PENDING` until the authorizations add up to its total.

<a id="fig-order-states"></a>

![Elements: start (state), accepted (state), pending (state), rejected (state), confirmed (state), cancelled (state), endc (state), endr (state). Relations: related; payment started; no stock; cancel; total authorized; declined, time over or stock lost; cancel (no attempt in progress); authorized or technical failure (cancel requested); cancel (not shipped); related; related; related.](draft_files/diagram-3.svg)

Figure 3. State machine diagram: Order states

A shipped order stays `CONFIRMED` and refuses cancellation; it changes only through the returns process of Customer Care [3].

<a id="sec-design_decisions"></a>

# Design Decisions

Two other ways of drawing the boundaries were considered and recorded [1]:

- **One Sales context for Pricing, Ordering and Payment.** It matched the old system and avoided integration work between the three, but it kept the three meanings of "order" together and gave promotions, the fastest-changing rules, the release rhythm of payment handling, which changes slowly and under audit. Rejected.
- **One context per entity** (Cart, Order, Order Line, Invoice, Shipment). Rejected because the invariants span the order and its lines; splitting them would need distributed coordination for rules that are local by nature.

The chosen map separates contexts where language and rate of change differ, and keeps together what one invariant binds. Inside Ordering, two aggregate boundaries were also rejected: a larger aggregate holding a customer's open orders, which would make every order of a busy customer contend for one version, and `PaymentAttempt` as an aggregate of its own, which would break the invariant that authorizations sum to the order total [3].

The rebuild does not replace the old system at once. An anti-corruption layer in front of the old `Order` table lets the new Ordering context read legacy orders in its own language, and capabilities move one at a time, starting with Pricing, the core subdomain with the highest rate of change [1].

<a id="sec-open_questions"></a>

# Open Questions

<a id="tbl-open-questions"></a>**Table 16.** Questions left open at this version

| Question | Why it is open | Who decides | What would settle it |
| --- | --- | --- | --- |
| Should the pricing team own the cart as well as the quote? | Cart and Pricing were merged because they changed together in 71% of the commits that touched either [5]; the storefront now changes the cart for reasons of its own | Pricing and storefront teams | The same count over the next year of commits, with saved carts included |
| Should `PaymentAttempt` leave the `Order` aggregate? | The boundary holds while an order has few attempts; it was to be revisited above about fifty [3] | Ordering team | Orders with more than fifty attempts becoming common; gift cards did not change this [3] |

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 8.7: Mapping the checkout's domain*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch08-strategic-ddd.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.7: Reference figures and case index*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 9.7: Modeling the Order aggregate*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch09-tactical-domain-modeling.qmd
4. DocForge software architecture examples (2026). *Order service case: illustrative assumptions (cases/order-service/assumptions.yaml)*.
5. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 6.6: Building the checkout's modular core*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch06-modularity.qmd
