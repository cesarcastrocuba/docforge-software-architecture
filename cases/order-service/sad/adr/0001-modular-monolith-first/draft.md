# Build the core as a modular monolith, with Catalogue as a separate service

2024-06-19
<a id="sec-context"></a>

# Context and Problem Statement

Harbourline's checkout is being rebuilt to support three new markets and campaigns with five times normal load, by two teams of four developers [1]. The ranked characteristics are data integrity, availability at peak of 99.9%, modifiability for new markets and payment providers, and scalability to 500 orders per second with p99 below two seconds [1]. The teams know relational databases well, and a platform team already operates a container platform.

The prototype the ordering team inherited is a layered monolith: packages by technical layer, one database, and no rule that stops a controller from reading another feature's tables. It cannot scale browsing without scaling ordering, and every change risks a rule that some other code path depends on. Before anything else is designed, the team must choose the style: how the system is partitioned and how many deployable units it has.

The forces pull in different directions:

- **Transactions.** Placing an order touches the cart, the order and its payment attempt; local transactions keep them consistent without a saga for every step.
- **Independent scaling.** Catalogue browsing peaks far above ordering during campaigns; scaling the whole system for it is waste.
- **Team capacity.** Every deployable unit brings a pipeline, a data store, credentials, dashboards and an on-call rota. Two teams can run only a few of them well.
- **Change.** Markets and providers must be added in one place, and a later team must be able to take a module away without a rewrite.

The first release is four weeks away, so the choice must also be one the teams can reach from the prototype's code. Which architectural style and deployment topology should the rebuilt checkout core use?

This document follows [MADR 4.0.0](https://adr.github.io/madr/). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-decision_drivers"></a>

# Decision Drivers

In order of weight:

1. Order integrity: the order, its lines and its payment attempts change consistently.
2. Operability by two teams of four, on the existing container platform and broker.
3. Independent scaling of Catalogue browsing from ordering at campaign peak.
4. Modifiability: a new market or provider lands in one module.
5. A path to extract a module later, without a rewrite, when a measured trigger is met.

<a id="sec-considered_options"></a>

# Considered Options

- Modular monolith for the core, with Catalogue as a separate service
- Service-based architecture: five services on a shared database
- Microservices: eight services, each with its own data store

<a id="sec-decision_outcome"></a>

# Decision Outcome

Chosen option: "Modular monolith for the core, with Catalogue as a separate service", because it is the only option that meets drivers 1 and 2 together while still meeting 3: local transactions for Cart, Ordering and Payment, three production deployments that two teams can operate, and a Catalogue quantum that scales on its own [1]. Each module of the core has its own schema and is structured internally as ports and adapters, which keeps drivers 4 and 5 open. Notification and Loyalty subscribe to the core's events through the broker; tax rules use a microkernel inside Pricing; receipt generation is a serverless function.

Status: accepted. Revisit when any trigger in [Confirmation](#sec-confirmation) is met.

<a id="sec-consequences"></a>

## Consequences

- Good, because turning a cart into an order needs no saga between Cart and Ordering; only the steps that involve Inventory and the payment provider do (ADR-0002).
- Good, because two teams run three deployments, one relational database server and one broker; the operating cost of the microservices candidate was estimated at about two and a half times the hybrid's, before on-call duty [1].
- Good, because Catalogue scales independently of the core, so a campaign's browsing load does not force scaling the order path.
- Good, because each module has its own schema and published interface, so a module can later become a service by changing the deployment topology, not the design.
- Bad, because Cart, Ordering and Payment share one release: a defect in one module delays the others.
- Bad, because the core database server is a single point of failure for the core; separate schemas keep local transactions but share the server.
- Bad, because the broker must be operated from the first release, with its runbook and dead-letter handling.
- Bad, because the module boundaries hold only while machines check them: without the architecture tests below, the monolith decays into the layered prototype.
- Bad, because the prototype breaks the new rules on the first day. Existing violations go on an allow-list that may only shrink, and separate schemas for every module will take longer than the four weeks to release.

<a id="sec-confirmation"></a>

## Confirmation

The decision is protected by fitness functions that run in every build or every night [1]:

| Check | Pass condition | Runs |
| :--- | :--- | :--- |
| Module matrix test | No cross-module reference to internals, except those on the shrinking allow-list | Every build |
| Schema grant test | No query joins tables from two schemas; each module's user reads only its schema; same allow-list | Every build |
| Event contract test | Every event the core publishes matches its registered schema | Every build |
| Load test | Core at 500 orders per second; Catalogue at its own peak | Nightly |

The record names four revisit triggers, each with a measure [1]:

1. A third team forms to own one module, which makes independent deployment worth its cost.
2. A module's release cadence differs from the rest for two consecutive quarters.
3. A regulatory requirement imposes separate access controls or audit on one module.
4. Core load exceeds 1,500 orders per second, three times the design peak, which needs a new capacity analysis because the single database becomes the limit.

The work this decision creates is in the plan, so its cost is visible: the architecture tests, the event contract tests, the broker runbook and the dead-letter review.

<a id="sec-pros_and_cons"></a>

# Pros and Cons of the Options

## Modular monolith for the core, with Catalogue as a separate service

- Good, because local transactions keep Cart, Ordering and Payment consistent without distributed coordination.
- Good, because operations stay within what two teams can carry: three deployments, one database server, one broker.
- Good, because Catalogue's read-optimized store and scaling are independent of the core.
- Neutral, because module boundaries are enforced by tests rather than by the network, which is cheaper but only as strong as the build.
- Bad, because one release for the core couples the release cadence of its modules.
- Bad, because the core database is a shared failure domain.

## Service-based architecture: five services on a shared database

- Good, because Catalogue could scale separately, as in the chosen option.
- Good, because services could be deployed separately.
- Bad, because the shared database couples the schemas of all five services: they deploy separately but cannot change separately [1].
- Bad, because it gives little gain over modules for the core while adding four pipelines and network calls between them.

## Microservices: eight services, each with its own data store

- Good, because it gives maximum independence of deployment and scaling.
- Good, because each service could choose its own store.
- Bad, because the order flow spans services from day one, so order placement needs sagas between Cart, Ordering and Payment for consistency that local transactions give for free [1].
- Bad, because two teams cannot operate eight services with their pipelines, data stores and on-call duties.
- Bad, because its running cost was estimated at about two and a half times the hybrid's, with a service mesh for traffic between services.

<a id="sec-more_information"></a>

# More Information

- Derived from the handbook's worked example on choosing the checkout's style, Section 4.8, and the reference design in Appendix A.1.
- The SAD shows the result in its building block view (level 1 and level 2) and lists the module rules among its cross-cutting concepts.
- The payment-extraction case shows what happens when a trigger is met for one module.
- [ADR-0002: Coordinate order placement with an orchestrated saga](../0002-orchestrated-saga/draft.md)

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 4.8: Choosing the checkout's style*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch04-architectural-styles.qmd
