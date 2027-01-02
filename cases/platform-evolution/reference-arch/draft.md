# Reference Architecture: A Checkout Service or Consumer

*The shape every new service, module and consumer in the checkout starts from*

2026-12-14
<a id="sec-purpose_and_scope"></a>

# Purpose and Scope

This reference architecture sets the building blocks every new service, module or message consumer in the checkout starts from. It is the shape the Order service and the Payments service already have, written down so that the next component does not rediscover it, and so that a component written before a convention can be checked against it. The service template generates most of it.

It covers the code structure, the data, the messaging, the telemetry and the delivery of one component. Team structure and the choice of whether a capability becomes a service at all are out of scope: the first is the socio-technical design [1], and the second needs a measured reason to distribute, recorded in a decision.

This document follows [TOGAF Standard, 10th Edition, building blocks and the Enterprise Continuum](https://www.opengroup.org/togaf) and [C4 model](https://c4model.com). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-problem_and_context"></a>

# Problem and Context

Five stream-aligned teams, a pricing team and a platform team change the checkout every day [1]. Each new component used to copy whichever existing one its author knew best, and the copies drifted. Three problems followed:

- a consumer written before the inbox convention sent two or three emails per order after a broker maintenance window [2];
- traces stopped at the broker in components that did not propagate context, which made diagnosis slow;
- pipelines differed per component, so a delivery improvement reached one team at a time.

Use this reference architecture for a new checkout component that owns data or consumes messages. Do not use it for a front-end client, which follows the storefront's own architecture.

<a id="sec-principles_applied"></a>

# Principles Applied

- **Each piece of data has one owner** (P-01): the component owns its schema; nothing else reads it.
- **Every consumer is idempotent** (P-02): the inbox is part of the template, not an option.
- **Conventions are checked by a machine** (P-03): every block below has a conformance check that runs in the build.
- **Ports speak the domain** (P-04): the core imports no SDK and no framework.
- **Contracts change compatibly** (P-05): API and event contracts are checked in the producer's build.

<a id="sec-architecture_overview"></a>

# Architecture Overview

[Figure 1](#fig-template) shows the template's components. Driving adapters turn requests and messages into use-case calls; the domain core holds the rules and talks to the outside only through its ports; driven adapters implement those ports. State changes and the events they cause are written in one transaction, and a relay publishes the events. The inbox records each message's identifier with its effect.

<a id="fig-template"></a>

![The HTTP adapter and the message adapter call the use cases in the domain core. The message adapter checks the inbox before calling. The domain core uses a repository port, implemented by the repository adapter, which writes state, inbox and outbox rows to the component's own schema. The outbox relay reads outbox rows and publishes events to the broker. A provider port is implemented by a provider adapter that calls an external system.](draft_files/diagram-1.svg)

Figure 1. Component diagram: A checkout component from the template

[Figure 2](#fig-runtime) shows where a component runs: one deployment per component on the container platform, with the telemetry collector beside it and the broker and database as managed services.

<a id="fig-runtime"></a>

![On the container platform, the component's deployment runs its instances and the outbox relay; instances send telemetry to the collector, read and write the component's schema in the managed relational database and exchange messages with the event broker. The relay reads the outbox from the database and publishes to the broker.](draft_files/diagram-2.svg)

Figure 2. Deployment diagram: Where a component runs

<a id="sec-message_handling"></a>

## How a message is handled

[Figure 3](#fig-inbox) shows the same message arriving twice, because the first acknowledgment was lost. The effect and the inbox row are written in one transaction, so either both exist or neither does. The second delivery fails on the inbox's unique key and changes nothing.

<a id="fig-inbox"></a>

![The broker delivers message m-81 to the message adapter. The adapter inserts m-81 in the inbox and applies the effect in one transaction, which commits. Its acknowledgment to the broker is lost. The broker delivers m-81 again. The insert in the inbox is refused because the key exists, no effect is applied, and the adapter acknowledges the message.](draft_files/diagram-3.svg)

Figure 3. Sequence diagram: The same message delivered twice

This works when the effect is a row in the same database. An effect outside it, such as an email or a call to a provider, cannot join the transaction. The component then has to choose, and to record the choice:

<a id="tbl-effects"></a>**Table 1.** Where the effect happens decides the order of steps

| Effect | Order of steps | What a crash can cause |
| :--- | :--- | :--- |
| Row in the component's schema | Inbox row and effect in one transaction | Nothing |
| Call to a system that accepts an idempotency key, such as the payment provider | Record the key, call, mark complete; repeat the call with the same key after a crash | A repeated call with a single effect |
| Call to a system without one, such as the email provider | Record, send, mark complete; do not repeat | A lost email, never a second one [2] |

<a id="sec-architecture_building_blocks"></a>

# Architecture Building Blocks

<a id="tbl-reference-abbs"></a>**Table 2.** Architecture building blocks (ABBs) by domain

| ID | Domain | Name | Description | Owner |
| :--- | :--- | :--- | :--- | :--- |
| ABB-05 | Data | Own data store | One schema and one database user per module or service | Owning stream-aligned team |
| ABB-01 | Application | Domain core with ports | Use cases and domain model; ports for every external system, named in domain terms | Owning stream-aligned team |
| ABB-02 | Application | Driving adapters | Translate HTTP requests and messages into use-case calls; make no business decision | Owning stream-aligned team |
| ABB-03 | Application | Reliable publishing | Events written in the same transaction as the state change, then published | Owning stream-aligned team |
| ABB-04 | Application | Idempotent consumption | Every message has a single effect however often it arrives | Owning stream-aligned team |
| ABB-06 | Technology | Telemetry | Wide events, RED metrics and traces through the broker, with business attributes | Platform team |
| ABB-07 | Technology | Health and diagnostics | Liveness, readiness, build information; protected profiling and pool inspection | Platform team |
| ABB-08 | Technology | Delivery pipeline | One image per commit, staged checks, automatic canary with rollback | Platform team |

<a id="sec-solution_building_blocks"></a>

# Solution Building Blocks

<a id="tbl-reference-sbbs"></a>**Table 3.** Solution building blocks (SBBs)

| ID | Name | Realises | Standard | Lifecycle | Owner |
| :--- | :--- | :--- | :--- | :--- | :--- |
| SBB-01 | Hexagonal module layout with architecture tests | ABB-01 | Architecture tests | Current | Owning stream-aligned team |
| SBB-02 | HTTP adapter and message adapter from the template | ABB-02 | OpenAPI 3.1 | Current | Owning stream-aligned team |
| SBB-03 | Outbox table with change data capture relay | ABB-03 | — | Current | Platform team |
| SBB-04 | Inbox table and shared double-delivery fixture | ABB-04 | — | Current | Platform team |
| SBB-05 | Managed relational database | ABB-05 | Relational | Current | Platform team |
| SBB-06 | Open-standard instrumentation and collector | ABB-06 | OpenTelemetry | Current | Platform team |
| SBB-07 | Diagnostic endpoints behind on-call credentials | ABB-07 | — | Current | Platform team |
| SBB-08 | Pipeline template and canary controller | ABB-08 | Container images with SBOM | Current | Platform team |

<a id="sec-abb_coverage"></a>

## ABB Coverage

<a id="tbl-reference-coverage"></a>**Table 4.** ABB coverage by solution building blocks

| ABB ID | ABB Name | Domain | Realising SBBs | Coverage |
| :--- | :--- | :--- | :--- | :--- |
| ABB-05 | Own data store | Data | SBB-05 | Current |
| ABB-01 | Domain core with ports | Application | SBB-01 | Current |
| ABB-02 | Driving adapters | Application | SBB-02 | Current |
| ABB-03 | Reliable publishing | Application | SBB-03 | Current |
| ABB-04 | Idempotent consumption | Application | SBB-04 | Current |
| ABB-06 | Telemetry | Technology | SBB-06 | Current |
| ABB-07 | Health and diagnostics | Technology | SBB-07 | Current |
| ABB-08 | Delivery pipeline | Technology | SBB-08 | Current |

<a id="sec-key_decisions"></a>

# Key Decisions

- **An inbox in every consumer.** At-least-once delivery redelivers after rebalancing and restarts; the inbox makes a repeat harmless [3]. It became a building block after the duplicate-notifications incident [2].
- **An outbox, not a dual write.** Writing the state and then publishing can lose an event if the process stops between the two; the outbox puts both in one transaction.
- **One image per commit.** The same artefact moves through every stage, with configuration as version-controlled files and secrets from the store [4].

| Decision | Alternatives rejected | Consequence accepted |
| :--- | :--- | :--- |
| Inbox in every consumer | Exactly-once delivery from the broker | One more table per consumer; no dependence on one broker's features |
| Outbox with a change-data-capture relay | Publish after commit; distributed transaction | Events arrive a little after the commit; the relay is one more process |
| Open-standard instrumentation | A vendor's automatic agent alone | Business attributes are written by hand; the backend stays replaceable [5] |
| Template-generated pipeline | A pipeline per team | Teams change the template, not their copy |

<a id="sec-quality_attributes"></a>

# Quality Attributes

| Attribute | Target | Evidence |
| :--- | :--- | :--- |
| Single effect per message | Every message, however often delivered | Double-delivery fixture in every build |
| No lost event | Every committed change publishes its events | Relay crash test in the component suite |
| Diagnosability | A request followed across the broker | Trace through the broker in the component test |
| Deployability | Commit stage under five minutes; canary with automatic rollback [4] | Pipeline metrics |
| Boundaries | No cross-schema query; no SDK in the core | Architecture tests |

<a id="sec-variations_and_options"></a>

# Variations and Options

- **Consumer only.** A component that only reacts to events, such as Notification, drops the HTTP adapter but keeps the inbox, its own schema and the telemetry.
- **Module inside the core.** A new module in the Order service core uses the same blocks except the deployment and pipeline, which the core already has; it gets its own schema and database user.
- **Event-sourced store.** A component whose history is the record, such as the payment ledger, replaces the state tables with streams and keeps the outbox for integration events.

<a id="sec-constraints"></a>

# Constraints

- The broker delivers at least once; ordering is per key, not global.
- Products named in the building blocks are labelled examples; the template depends on open standards where one exists.
- A new process boundary needs a decision record with a measured reason to distribute.

<a id="sec-conformance"></a>

# Conformance

A component conforms when it realises every ABB with the listed SBBs and its build runs the checks below. A component that differs needs a waiver from the architecture forum, with an expiry date.

| Check | Evidence |
| :--- | :--- |
| Every ABB realised | The coverage table above, for the component |
| Single effect per message | Double-delivery fixture passing in the last build |
| Boundaries | Architecture tests passing in the last build |
| Contracts | Contract diff and schema compatibility checks passing in the producer's build |
| Telemetry | A trace that crosses the broker in the component test; redaction tests passing |
| Recovery | A restore of the component's schema rehearsed in the last quarter |

<a id="sec-existing_components"></a>

## Where the existing components stand

<a id="tbl-conformance"></a>**Table 8.** Conformance of the components in production, December 2026

| Component | State | What is missing |
| :--- | :--- | :--- |
| Order service core | Conforms, except the returns module | Returns reads the `ordering` schema (waiver W-01) |
| Payments service | Conforms, as an event-sourced variation | Nothing |
| Loyalty | Conforms | Nothing |
| Notification | Conforms since the fix of 17 November | Nothing |
| Fulfilment | Partly | Calls Ordering synchronously (debt item TD-01) |
| Reporting-store loader, analytics export | Do not conform | An inbox (waiver W-03, until 31 January 2027) |

The states are illustrative [6].

<a id="sec-known_limitations"></a>

# Known Limitations

- Components written before the template conform only after the audit in the postmortem's action AI-05; until then, the forum tracks them as waivers.
- The inbox protects against repeats inside its retention, which is twice the broker's redelivery window; a replay from further back needs a version check in the consumer.
- The template covers back-end components; front-end clients have their own architecture.

<a id="sec-governance"></a>

# Governance

The architecture forum owns this reference architecture and the platform team owns the template that generates it. A change to a building block goes through the advice process with a decision record [1], and reaches existing components through the template, not by hand.

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 24.6: Reorganizing around the checkout's contexts*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch24-socio-technical-architecture.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.4: Responding to an incident, duplicate notifications*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 14.6: Delivery semantics, ordering and idempotent consumers*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch14-messaging-events.qmd
4. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 21.6: From monthly releases to daily deployment*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch21-designing-for-deployment.qmd
5. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 22.6: Living documentation for the checkout*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch22-architecture-as-code.qmd
6. DocForge software architecture examples (2026). *Platform evolution case: illustrative assumptions (cases/platform-evolution/assumptions.yaml)*.
