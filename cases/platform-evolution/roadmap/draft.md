---
title: "Architecture Roadmap: Evolving the Order Service"
subtitle: "Nine months to bring lead time back to a day while gift orders, marketplace sellers and a second provider arrive"
doc_type: "roadmap"
baseline: "Lead time of three days, forty debt items, legacy returns code, an internal HTTP client and order events version 1 overdue for retirement"
target: "Lead time of about a day, no high-interest debt older than a quarter, a third of returns replaced behind its interface and 60% covered by tests, both retirements done"
horizon: "2027-Q1 to 2027-Q3"
language: "en"
date: "2026-12-14"
diagram_style: "outline"
data:
  work_packages: "data/work_packages.csv"
document_control:
  version: "1.1.0"
  status: "Approved"
  owner: "Ordering team's software architect"
  reviewers:
    - "Architecture forum"
    - "Platform team lead"
    - "Product leadership"
  approvers:
    - "Head of engineering"
  history:
    - version: "1.0.0"
      date: "2026-12-04"
      author: "Ordering team's software architect"
      changes: "Plateaus and work packages from the quarterly evolvability measures"
    - version: "1.1.0"
      date: "2026-12-14"
      author: "Ordering team's software architect"
      changes: "Investment map by capability, capacity agreement with product leadership, the returns decision, measures per plateau; gift orders moved to the second quarter and sellers separated from the rest of returns"
---

# Context and Drivers {#sec-context_and_drivers}

Two years after the rebuild, the Order service faces new pressures: gift orders, marketplace sellers and a second payment provider. Lead time has crept up from one day to three, the debt register holds forty items, the returns module is still legacy code, and an internal HTTP client and an old event version are overdue for retirement [@evo-handbook-23-6].

The quarterly evolvability measures show lead time for returns at three times the service average and the legacy returns code at the top of the hotspot report [@evo-handbook-23-6]. Product leadership agreed to a quarter of the teams' capacity for this work, presented as the enabler for marketplace returns, with an estimate of the time it saves [@evo-handbook-23-6].

- **Gift orders and marketplace sellers** must be delivered without a rewrite.
- **A second payment provider** is needed for two markets where the first has poor acceptance rates [@evo-handbook-23-6].
- **Lead time** must return to about one day. It is counted here from the start of work on a change to its release. The pipeline takes less than an hour of it [@evo-handbook-21-6]; the days are lost in understanding the code, waiting for other teams and repeating tests.

<!-- standards -->

# Baseline Architecture {#sec-baseline_architecture}

@fig-investment maps the Order service's capabilities by where the roadmap invests. The darkest boxes are the hotspots: returns, the pricing interface and the provider integration.

```diagram
type: capability-map
id: fig-investment
title: "Where the evolution invests"
alt: "A capability map of the Order service with five columns: Cart and pricing, Ordering, Payment, Returns and Platform guardrails. Investment is highest in returns rules, the pricing interface, provider routing and the fitness functions; low in cart management, order placement and notifications."
heat_scale: investment
wrap: 3
legend: auto
capabilities:
  - {id: cartpricing, name: Cart and pricing, level: 1, heat: 3}
  - {id: carts, name: Cart management, level: 2, parent: cartpricing, heat: 1}
  - {id: quotes, name: Pricing interface, level: 2, parent: cartpricing, heat: 4}
  - {id: ordering, name: Ordering, level: 1, heat: 2}
  - {id: placement, name: Order placement, level: 2, parent: ordering, heat: 1}
  - {id: giftorders, name: Gift orders, level: 2, parent: ordering, heat: 3}
  - {id: events, name: Order events, level: 2, parent: ordering, heat: 3}
  - {id: payment, name: Payment, level: 1, heat: 3}
  - {id: routing, name: Provider routing, level: 2, parent: payment, heat: 4}
  - {id: recon, name: Reconciliation, level: 2, parent: payment, heat: 2}
  - {id: returns, name: Returns, level: 1, heat: 5}
  - {id: returnrules, name: Returns rules, level: 2, parent: returns, heat: 5}
  - {id: sellerreturns, name: Marketplace returns, level: 2, parent: returns, heat: 4}
  - {id: guardrails, name: Platform guardrails, level: 1, heat: 4}
  - {id: fitness, name: Fitness functions, level: 2, parent: guardrails, heat: 4}
  - {id: httpclient, name: Internal HTTP client, level: 2, parent: guardrails, heat: 3}
```

The investment levels are illustrative [@evo-assumptions].

| Area | Baseline |
| :--- | :--- |
| Delivery | Lead time of three days, up from one [@evo-handbook-23-6] |
| Debt | Forty items: fourteen architectural, eighteen code-level in returns and pricing, eight in tests and tooling; nine high-interest [@evo-handbook-23-6] |
| Returns | Legacy code, the top hotspot, with returns lead time three times the average |
| Pricing | An interface that every caller depends on directly |
| Payment | One provider behind a port written in domain terms |
| Retirements | Internal HTTP client and order events version 1 still in use |

# Target Architecture {#sec-target_architecture}

At the end of the horizon, gift orders and marketplace sellers run on the same core, lead time is back to about one day, and the debt register holds no high-interest item older than a quarter. A third of the returns module has been replaced behind its existing interface, starting with the rules sellers need, and 60 percent of its behaviour is covered by tests; the rest continues in the same way after the programme. A second provider is routed by market behind the payment port, the pricing interface is a port, and both retirements are complete [@evo-handbook-23-6].

Guardrails keep the target from eroding: fitness functions for dependencies, latency budgets, synchronous calls and event compatibility run in every build [@evo-handbook-23-6].

# Gap Analysis {#sec-gap_analysis}

| Area | Baseline | Target | Gap |
| :--- | :--- | :--- | :--- |
| Guardrails | Dependency rules only | Four kinds of fitness function in every build | Budgets, synchronous-call and event-compatibility checks |
| Debt | A register of forty items; the nine of high interest have an owner and a target date since December | None of high interest older than a quarter | 15% of each iteration [@evo-handbook-23-6] |
| Payment | One provider | Two, routed by market | An adapter, contract fixtures and a routing rule |
| Pricing | Direct dependency | A port, introduced by branch by abstraction | The port; a rule against new dependencies; removal of the old interface |
| Returns | Legacy code | A third replaced behind its interface, 60% covered by tests | Characterization tests, sprouted rules, a parallel run |
| Retirements | HTTP client, events v1 | Both gone | A central migration; a sunset with consumers |

# Transition Plateaus {#sec-transition_plateaus}

The change crosses four stable states. Each can stay in production while the next is built, so if the programme stops after any plateau, the teams keep what they have gained.

| Plateau | Ends | What the teams can do | Measure at exit |
| :--- | :--- | :--- | :--- |
| P1 Guardrails | 2027-03-31 | See a regression at the change that causes it; change the returns rules sellers need with tests around them | All four fitness functions in every build; those rules covered by characterization tests |
| P2 Providers, pricing and gift orders | 2027-06-30 | Route payments by market; change pricing behind a port; sell gift orders | Second provider live in two markets; old pricing interface removed; gift orders on sale |
| P3 Returns and retirements | 2027-07-31 | Accept returns for a seller's items | Eligibility, refund and status rules replaced; HTTP client and events v1 gone |
| P4 Target | 2027-09-30 | Open the shop to marketplace sellers | First sellers live; a third of returns replaced and 60% covered; lead time about one day in August and in September |

The plateau dates are illustrative [@evo-assumptions].

## P1 Guardrails {#sec-plateau-p1}

Fitness functions go first because every later package changes code that other teams depend on. The debt register was classified in December; in this plateau its nine high-interest items get a place in an iteration. The fulfilment team starts at the same time with characterization tests for three groups of returns rules, the ones marketplace sellers will use: whether an item can be returned, how much is refunded, and which status follows.

## P2 Providers, pricing and gift orders {#sec-plateau-p2}

The second provider needs a new adapter, its contract fixtures and a routing rule by market in the Payment component; the port does not change because its contract was written in domain terms [@evo-handbook-23-6]. Automatic failover between providers is not in scope: it would need reconciling two providers for one attempt and a guard against a charge at both, which the business case does not justify. It stays a later option behind the same port. The pricing interface becomes a port by branch by abstraction, with a rule against new direct dependencies, and the old interface is removed.

Gift orders come out in this plateau, because nothing in them needs returns or the pricing port. A gift order adds a second address, a message and a packing option to the order, all of which version 2 of the order events can carry. The first plan had put them last, together with marketplace sellers, and product leadership asked why.

## P3 Returns and retirements {#sec-plateau-p3}

Returns is replaced, not rewritten. A rewrite was estimated at five months with a freeze on returns features while marketplace sellers waited, and with the risk of losing rules known only to the old code; wrapping the module and leaving it would have kept the hotspot [@evo-handbook-23-6]. Characterization tests pin the existing behaviour first; each replaced rule goes live behind a flag and is compared with the old one on real returns. The three groups that sellers need are finished here, a month and a half before the first seller joins. The other rules follow in P4 and afterwards, whenever a change touches them. The HTTP client is migrated centrally by the platform team, and order events version 1 is sunset with its consumers.

## P4 Target {#sec-plateau-p4}

Marketplace sellers are the largest feature of the programme and the only one that needed the hotspot repaired first. A seller's items travel in a delivery of their own, which only version 2 of the order events can describe, so they also wait for the end of version 1 in July. They join in the middle of September, starting with a few. The roadmap closes at the end of September if lead time was about one day in August and again in September.

# Work Packages {#sec-work_packages}

The tables below come from `data/work_packages.csv`: the packages in start order, then the quarters in which each is active.

<!-- roadmap-plan -->

# Dependencies and Risks {#sec-dependencies_and_risks}

- **Capacity:** the roadmap uses fifteen percent of each iteration for debt and a dedicated initiative for the pricing cycle [@evo-handbook-23-6]. If feature pressure takes the fifteen percent, P3 is late first, and with it the marketplace sellers. Product leadership has agreed to that link in writing.
- **New debt keeps arriving:** about two items a month is normal; the register's purpose is to make the cost of shortcuts visible, not to reach zero [@evo-handbook-23-6].
- **Uncertain decisions:** the broker choice is spiked before any commitment (WP-06), so the roadmap does not depend on it.

| Dependency | Needed by | Owner | If late |
| :--- | :--- | :--- | :--- |
| Fitness functions in every build | WP-04, WP-05, WP-09, WP-10 | Platform team | Packages proceed, with manual review of the rule each fitness function would check |
| Provider contract and test environment | WP-04 | Payment team | The second provider waits; pricing continues |
| Consumers' move off events v1 | WP-10, WP-12 | Each consuming team | The sunset date moves and the sellers move with it, because version 1 cannot describe an order with several deliveries; no consumer is cut off |
| Characterization tests of the rules sellers need | WP-08 | Fulfilment team | No rule is replaced without them; the first sellers join later |
| Contracts with the first sellers | WP-12 | Product leadership | The feature is released for staff only |
| Decision on RFC 0008, cancelling one item and changing the address of an order, in review until 15 January 2027 | WP-11 | Ordering team's software architect | No package needs a yes, and the plan holds no capacity for one. The RFC changes the same aggregate, API and events as gift orders. If it is accepted, the head of engineering decides whether it moves gift orders to a later date in P2 or waits until P4 has closed |

# Governance {#sec-governance}

The teams track lead time, change failure rate, fitness-function results and the size of the debt register every month [@evo-handbook-23-6]. The architecture forum reviews each plateau's exit; decisions inside a plateau follow the advice process, with decision records [@evo-handbook-24-6]. A plateau whose measure is not met stays in production as it is, and the next one waits.
