# Architecture Roadmap: Evolving the Order Service

*Nine months to bring lead time back to a day while gift orders, marketplace sellers and a second provider arrive*

2026-12-14
<a id="sec-context_and_drivers"></a>

# Context and Drivers

Two years after the rebuild, the Order service faces new pressures: gift orders, marketplace sellers and a second payment provider. Lead time has crept up from one day to three, the debt register holds forty items, the returns module is still legacy code, and an internal HTTP client and an old event version are overdue for retirement [1].

The roadmap is triggered by evidence, not by taste. The quarterly evolvability measures show lead time for returns at three times the service average and the legacy returns code at the top of the hotspot report [1]. Product leadership agreed to a quarter of the teams' capacity for this work, presented as the enabler for marketplace returns, with an estimate of the time it saves [1].

- **Gift orders and marketplace sellers** must be delivered without a rewrite.
- **A second payment provider** is needed for two markets where the first has poor acceptance rates [1].
- **Lead time** must return to about one day, the level the delivery design reached [2].

This document follows [TOGAF Standard, 10th Edition, ADM phases E and F](https://www.opengroup.org/togaf). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-baseline_architecture"></a>

# Baseline Architecture

[Figure 1](#fig-investment) maps the Order service's capabilities by where the roadmap invests. The darkest boxes are the hotspots: returns, the pricing interface and the provider integration.

<a id="fig-investment"></a>

![A capability map of the Order service with five columns: Cart and pricing, Ordering, Payment, Returns and Platform guardrails. Investment is highest in returns rules, the pricing interface, provider routing and the fitness functions; low in cart management, order placement and notifications.](draft_files/diagram-1.svg)

Figure 1. Capability map diagram: Where the evolution invests

The investment levels are illustrative [3].

| Area | Baseline |
| :--- | :--- |
| Delivery | Lead time of three days, up from one [1] |
| Debt | Forty items: fourteen architectural, eighteen code-level in returns and pricing, eight in tests and tooling; nine high-interest [1] |
| Returns | Legacy code, the top hotspot, with returns lead time three times the average |
| Pricing | An interface that every caller depends on directly |
| Payment | One provider behind a port written in domain terms |
| Retirements | Internal HTTP client and order events version 1 still in use |

<a id="sec-target_architecture"></a>

# Target Architecture

At the end of the horizon, gift orders and marketplace sellers run on the same core, lead time is back to about one day, and the debt register holds no high-interest item older than a quarter. Returns is replaced incrementally behind its existing interface, a second provider is routed by market behind the payment port, the pricing interface is a port, and both retirements are complete [1].

Guardrails keep the target from eroding: fitness functions for dependencies, latency budgets, synchronous calls and event compatibility run in every build [1].

<a id="sec-gap_analysis"></a>

# Gap Analysis

| Area | Baseline | Target | Gap |
| :--- | :--- | :--- | :--- |
| Guardrails | Dependency rules only | Four kinds of fitness function in every build | Budgets, synchronous-call and event-compatibility checks |
| Debt | A list of forty | A register with kind, cause and interest; hotspots paid first | Classification; 15% of each iteration [1] |
| Payment | One provider | Two, routed by market | An adapter, contract fixtures and a routing rule |
| Pricing | Direct dependency | A port, introduced by branch by abstraction | The port; a rule against new dependencies; removal of the old interface |
| Returns | Legacy code | Replaced rule by rule behind its interface | Characterization tests, sprouted rules, a parallel run |
| Retirements | HTTP client, events v1 | Both gone | A central migration; a sunset with consumers |

<a id="sec-transition_plateaus"></a>

# Transition Plateaus

The change crosses four stable states. Each can stay in production while the next is built, so if the programme stops after any plateau, the teams keep what they have gained.

| Plateau | Ends | What the teams can do | Measure at exit |
| :--- | :--- | :--- | :--- |
| P1 Guardrails | 2027-03-31 | See a regression at the change that causes it; rank debt by interest | All four fitness functions in every build; register classified |
| P2 Providers and pricing | 2027-06-30 | Route payments by market; change pricing behind a port | Second provider live in two markets; old pricing interface removed |
| P3 Returns and retirements | 2027-09-15 | Change returns rules without fear | Characterization coverage of returns above half; HTTP client and events v1 gone |
| P4 Target | 2027-09-30 | Deliver gift orders and marketplace sellers | Lead time about one day for two months |

The plateau dates are illustrative [3].

<a id="sec-plateau-p1"></a>

## P1 Guardrails

Fitness functions go first because every later package changes code that other teams depend on. The register is classified by kind, cause and interest, and the nine high-interest items are ranked by the roadmap changes they slow down.

<a id="sec-plateau-p2"></a>

## P2 Providers and pricing

The second provider needs a new adapter, its contract fixtures and a routing rule by market in the Payment component; the port does not change because its contract was written in domain terms [1]. Automatic failover between providers is not in scope: it would need reconciling two providers for one attempt and a guard against a charge at both, which the business case does not justify. It stays a later option behind the same port. The pricing interface becomes a port by branch by abstraction, with a rule against new direct dependencies, and the old interface is removed.

<a id="sec-plateau-p3"></a>

## P3 Returns and retirements

Returns is replaced, not rewritten. A rewrite was estimated at five months with a freeze on returns features while marketplace sellers waited, and with the risk of losing rules known only to the old code; wrapping the module and leaving it would have kept the hotspot [1]. Characterization tests pin the existing behaviour first; each replaced rule goes live behind a flag and is compared with the old one on real returns. The HTTP client is migrated centrally by the platform team, and order events version 1 is sunset with its consumers.

<a id="sec-plateau-p4"></a>

## P4 Target

Gift orders and marketplace sellers are built on the evolved core. The roadmap closes when lead time has held at about one day for two months.

<a id="sec-work_packages"></a>

# Work Packages

The tables below come from `data/work_packages.csv`: the packages in start order, then the quarters in which each is active.

<a id="tbl-roadmap-packages"></a>**Table 4.** Work packages, in start order

| Work package | Plateau | Start | End | Depends on | Owner |
| :--- | :--- | :---: | :---: | :--- | :--- |
| WP-01 — Fitness functions for dependencies and latency budgets | P1 Guardrails | 2027 Q1 | 2027 Q1 | — | Platform team |
| WP-02 — Fitness functions for synchronous calls and event compatibility | P1 Guardrails | 2027 Q1 | 2027 Q1 | WP-01 | Platform team |
| WP-03 — Debt register classified by kind and interest; nine high-interest items ranked | P1 Guardrails | 2027 Q1 | 2027 Q1 | — | Ordering team's software architect |
| WP-04 — Second payment provider behind the payment port with routing by market | P2 Providers and pricing | 2027 Q1 | 2027 Q2 | WP-02 | Payment team |
| WP-05 — Pricing port by branch by abstraction; old interface removed | P2 Providers and pricing | 2027 Q1 | 2027 Q2 | WP-01 | Pricing team |
| WP-06 — Broker choice spiked before commitment | P2 Providers and pricing | 2027 Q2 | 2027 Q2 | — | Platform team |
| WP-07 — Characterization tests over the returns module | P3 Returns and retirements | 2027 Q2 | 2027 Q2 | WP-03 | Fulfilment team |
| WP-08 — Returns rules replaced incrementally behind flags with a parallel run | P3 Returns and retirements | 2027 Q2 | 2027 Q3 | WP-07 | Fulfilment team |
| WP-09 — Central migration off the internal HTTP client | P3 Returns and retirements | 2027 Q2 | 2027 Q2 | WP-02 | Platform team |
| WP-10 — Sunset of order events version 1 | P3 Returns and retirements | 2027 Q2 | 2027 Q3 | WP-02 | Ordering team |
| WP-11 — Gift orders and marketplace sellers on the evolved core | P4 Target | 2027 Q3 | 2027 Q3 | WP-04, WP-05, WP-08 | Ordering team |

<a id="tbl-roadmap-timeline"></a>**Table 5.** Transition timeline

| ID | 2027 Q1 | 2027 Q2 | 2027 Q3 |
| :--- | :---: | :---: | :---: |
| WP-01 | ■ |  |  |
| WP-02 | ■ |  |  |
| WP-03 | ■ |  |  |
| WP-04 | ■ | ■ |  |
| WP-05 | ■ | ■ |  |
| WP-06 |  | ■ |  |
| WP-07 |  | ■ |  |
| WP-08 |  | ■ | ■ |
| WP-09 |  | ■ |  |
| WP-10 |  | ■ | ■ |
| WP-11 |  |  | ■ |

<a id="sec-dependencies_and_risks"></a>

# Dependencies and Risks

- **Capacity:** the roadmap uses fifteen percent of each iteration for debt and a dedicated initiative for the pricing cycle [1]. If feature pressure takes the fifteen percent, P3 slips first.
- **New debt keeps arriving:** about two items a month is normal; the register's purpose is to make the cost of shortcuts visible, not to reach zero [1].
- **Uncertain decisions:** the broker choice is spiked before any commitment (WP-06), so the roadmap does not depend on it.

| Dependency | Needed by | Owner | If late |
| :--- | :--- | :--- | :--- |
| Fitness functions in every build | WP-04, WP-05, WP-09, WP-10 | Platform team | Packages proceed, with manual review of the rule each fitness function would check |
| Provider contract and test environment | WP-04 | Payment team | The second provider waits; pricing continues |
| Consumers' move off events v1 | WP-10 | Each consuming team | The sunset date moves; no consumer is cut off |
| Characterization coverage | WP-08 | Fulfilment team | No rule is replaced without coverage |

<a id="sec-governance"></a>

# Governance

The teams track lead time, change failure rate, fitness-function results and the size of the debt register every month [1]. The architecture forum reviews each plateau's exit; decisions inside a plateau follow the advice process, with decision records [4]. A plateau whose measure is not met stays in production as it is, and the next one waits.

<a id="sec-references"></a>

# References

The handbook passages cited above. The principles and the reference architecture in this case state the rules the guardrails enforce; the postmortem shows why a convention needs a machine to check it.

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 23.6: Two years of evolving the Order service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch23-evolving-architecture.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 21.6: From monthly releases to daily deployment*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch21-designing-for-deployment.qmd
3. DocForge software architecture examples (2026). *Platform evolution case: illustrative assumptions (cases/platform-evolution/assumptions.yaml)*.
4. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 24.6: Reorganizing around the checkout's contexts*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch24-socio-technical-architecture.qmd
