---
title: "Reference Architecture: A Checkout Service or Consumer"
doc_type: reference-arch
subtitle: "The shape every new service, module and consumer in the checkout starts from"
name: "Checkout service template"
domain:
  - application
  - data
  - technology
version: "1.1.0"
status: approved
owner: "Architecture forum"
review_date: "2027-06-14"
language: en
date: "2026-12-14"
diagram_style: outline
data:
  building_blocks: "data/building_blocks.csv"
document_control:
  version: "1.1.0"
  status: "Approved"
  owner: "Architecture forum"
  reviewers:
    - "Platform team lead"
    - "Ordering team's software architect"
    - "Payment team's software architect"
  approvers:
    - "Head of engineering"
  history:
    - version: "1.0.0"
      date: "2026-12-04"
      author: "Architecture forum"
      changes: "Building blocks taken from the Order service and the Payments service"
    - version: "1.1.0"
      date: "2026-12-14"
      author: "Architecture forum"
      changes: "Idempotent consumption as a building block after INC-2026-231; conformance checks; handling of a message step by step; state of the existing components; variations for a consumer-only component"
---

# Purpose and Scope {#sec-purpose_and_scope}

This reference architecture sets the building blocks every new service, module or message consumer in the checkout starts from. It is the shape the Order service and the Payments service already have, written down so that the next component does not rediscover it, and so that a component written before a convention can be checked against it. The service template generates most of it.

It covers the code structure, the data, the messaging, the telemetry and the delivery of one component. Team structure and the choice of whether a capability becomes a service at all are out of scope: the first is the socio-technical design [@evo-handbook-24-6], and the second needs a measured reason to distribute, recorded in a decision.

<!-- standards -->

# Problem and Context {#sec-problem_and_context}

Five stream-aligned teams, a pricing team and a platform team change the checkout every day [@evo-handbook-24-6]. Each new component used to copy whichever existing one its author knew best, and the copies drifted. Three problems followed:

- a consumer written before the inbox convention sent two or three emails per order after a broker maintenance window [@evo-handbook-a4];
- traces stopped at the broker in components that did not propagate context, which made diagnosis slow;
- pipelines differed per component, so a delivery improvement reached one team at a time.

Use this reference architecture for a new checkout component that owns data or consumes messages. Do not use it for a front-end client, which follows the storefront's own architecture.

# Principles Applied {#sec-principles_applied}

- **Each piece of data has one owner** (P-01): the component owns its schema; nothing else reads it.
- **Every consumer is idempotent** (P-02): the inbox is part of the template, not an option.
- **Conventions are checked by a machine** (P-03): every block below has a conformance check that runs in the build.
- **Ports speak the domain** (P-04): the core imports no SDK and no framework.
- **Contracts change compatibly** (P-05): API and event contracts are checked in the producer's build.

# Architecture Overview {#sec-architecture_overview}

@fig-template shows the template's components. Driving adapters turn requests and messages into use-case calls; the domain core holds the rules and talks to the outside only through its ports; driven adapters implement those ports. State changes and the events they cause are written in one transaction, and a relay publishes the events. The inbox records each message's identifier with its effect.

```diagram
type: c4-component
id: fig-template
title: "A checkout component from the template"
orientation: landscape
alt: "The HTTP adapter and the message adapter call the use cases in the domain core. The message adapter checks the inbox before calling. The domain core uses a repository port, implemented by the repository adapter, which writes state, inbox and outbox rows to the component's own schema. The outbox relay reads outbox rows and publishes events to the broker. A provider port is implemented by a provider adapter that calls an external system."
elements:
  - {id: http, kind: component, label: "HTTP adapter", technology: "Driving adapter", description: "Maps requests to use cases", at: [0, 0]}
  - {id: msg, kind: component, label: "Message adapter", technology: "Driving adapter", description: "Checks the inbox first", at: [1, 0]}
  - {id: core, kind: component, label: "Domain core", technology: "Use cases, model, ports", description: "No framework or SDK", at: [0, 1]}
  - {id: repo, kind: component, label: "Repository adapter", technology: "Driven adapter", description: "State, inbox, outbox in one transaction", at: [1, 1]}
  - {id: provider, kind: component, label: "Provider adapter", technology: "Driven adapter, anti-corruption", description: "Domain outcomes only", at: [0, 2]}
  - {id: relay, kind: component, label: "Outbox relay", technology: "Change data capture", description: "Publishes, cleans up hourly", at: [1, 3]}
  - {id: db, kind: database, external: true, label: "Own schema", technology: "Relational", at: [1, 2]}
relations:
  - {from: http, to: core, label: "Commands, queries"}
  - {from: msg, to: core, label: "Once per message"}
  - {from: core, to: repo, label: "Repository port"}
  - {from: core, to: provider, label: "Provider port"}
  - {from: repo, to: db, label: "SQL"}
  - {from: relay, to: db, label: "Reads outbox"}
```

@fig-runtime shows where a component runs: one deployment per component on the container platform, with the telemetry collector beside it and the broker and database as managed services.

```diagram
type: deployment
id: fig-runtime
title: "Where a component runs"
style: cloud
alt: "On the container platform, the component's deployment runs its instances and the outbox relay; instances send telemetry to the collector, read and write the component's schema in the managed relational database and exchange messages with the event broker. The relay reads the outbox from the database and publishes to the broker."
orientation: landscape
spacing: compact
relation_labels: technology
elements:
  - {id: instances, kind: container, label: "Component instances", technology: "Stateless, 4 s startup", description: "Scaled on concurrency", at: [0, 1]}
  - {id: relay, kind: container, label: "Outbox relay", technology: "Single active, fenced", description: "Publishes events", at: [1, 1]}
  - {id: collector, kind: container, label: "Telemetry collector", technology: "Open standard", description: "Sampling and export", at: [0, 0]}
  - {id: broker, kind: queue, label: "Event broker", technology: "At least once", description: "Commands and events", at: [1, 2]}
  - {id: db, kind: database, label: "Managed relational database", technology: "Schema per component", description: "Point-in-time recovery", at: [0, 2]}
nodes:
  - {id: platform, label: "Container platform", technology: "Kubernetes", contains: [instances, relay, collector]}
relations:
  - {from: instances, to: collector, label: "Telemetry", technology: "OTLP"}
  - {from: instances, to: db, label: "State, inbox, outbox", technology: "SQL"}
  - {from: instances, to: broker, label: "Consume", technology: "Subscribe"}
  - {from: relay, to: db, label: "Reads outbox", technology: "CDC"}
  - {from: relay, to: broker, label: "Publish", technology: "Publish"}
```

## How a message is handled {#sec-message_handling}

@fig-inbox shows the same message arriving twice, because the first acknowledgment was lost. The effect and the inbox row are written in one transaction, so either both exist or neither does. The second delivery fails on the inbox's unique key and changes nothing.

```diagram
type: sequence
id: fig-inbox
title: "The same message delivered twice"
alt: "The broker delivers message m-81 to the message adapter. The adapter inserts m-81 in the inbox and applies the effect in one transaction, which commits. Its acknowledgment to the broker is lost. The broker delivers m-81 again. The insert in the inbox is refused because the key exists, no effect is applied, and the adapter acknowledges the message."
participants:
  - {id: broker, kind: queue, label: "Event broker"}
  - {id: msg, kind: container, label: "Message adapter"}
  - {id: db, kind: database, label: "Own schema"}
messages:
  - {from: broker, to: msg, label: "Message m-81"}
  - {from: msg, to: db, label: "Inbox m-81 + effect, commit"}
  - {from: msg, to: broker, label: "Acknowledge (lost)", kind: async}
  - {from: broker, to: msg, label: "Message m-81 again"}
  - {from: msg, to: db, label: "Inbox m-81"}
  - {from: db, to: msg, label: "Key exists: no effect", kind: reply}
  - {from: msg, to: broker, label: "Acknowledge", kind: async}
```

This works when the effect is a row in the same database. An effect outside it, such as an email or a call to a provider, cannot join the transaction. The component then has to choose, and to record the choice:

| Effect | Order of steps | What a crash can cause |
| :--- | :--- | :--- |
| Row in the component's schema | Inbox row and effect in one transaction | Nothing |
| Call to a system that accepts an idempotency key, such as the payment provider | Record the key, call, mark complete; repeat the call with the same key after a crash | A repeated call with a single effect |
| Call to a system without one, such as the email provider | Record, send, mark complete; do not repeat | A lost email, never a second one [@evo-handbook-a4] |

: Where the effect happens decides the order of steps {#tbl-effects}

# Architecture Building Blocks {#sec-architecture_building_blocks}

<!-- reference-abbs -->

# Solution Building Blocks {#sec-solution_building_blocks}

<!-- reference-sbbs -->

## ABB Coverage {#sec-abb_coverage}

<!-- reference-coverage -->

# Key Decisions {#sec-key_decisions}

- **An inbox in every consumer.** At-least-once delivery redelivers after rebalancing and restarts; the inbox makes a repeat harmless [@evo-handbook-14-6]. It became a building block after the duplicate-notifications incident [@evo-handbook-a4].
- **An outbox, not a dual write.** Writing the state and then publishing can lose an event if the process stops between the two; the outbox puts both in one transaction.
- **One image per commit.** The same artefact moves through every stage, with configuration as version-controlled files and secrets from the store [@evo-handbook-21-6].

| Decision | Alternatives rejected | Consequence accepted |
| :--- | :--- | :--- |
| Inbox in every consumer | Exactly-once delivery from the broker | One more table per consumer; no dependence on one broker's features |
| Outbox with a change-data-capture relay | Publish after commit; distributed transaction | Events arrive a little after the commit; the relay is one more process |
| Open-standard instrumentation | A vendor's automatic agent alone | Business attributes are written by hand; the backend stays replaceable [@evo-handbook-22-6] |
| Template-generated pipeline | A pipeline per team | Teams change the template, not their copy |

# Quality Attributes {#sec-quality_attributes}

| Attribute | Target | Evidence |
| :--- | :--- | :--- |
| Single effect per message | Every message, however often delivered | Double-delivery fixture in every build |
| No lost event | Every committed change publishes its events | Relay crash test in the component suite |
| Diagnosability | A request followed across the broker | Trace through the broker in the component test |
| Deployability | Commit stage under five minutes; canary with automatic rollback [@evo-handbook-21-6] | Pipeline metrics |
| Boundaries | No cross-schema query; no SDK in the core | Architecture tests |

# Variations and Options {#sec-variations_and_options}

- **Consumer only.** A component that only reacts to events, such as Notification, drops the HTTP adapter but keeps the inbox, its own schema and the telemetry.
- **Module inside the core.** A new module in the Order service core uses the same blocks except the deployment and pipeline, which the core already has; it gets its own schema and database user.
- **Event-sourced store.** A component whose history is the record, such as the payment ledger, replaces the state tables with streams and keeps the outbox for integration events.

# Constraints {#sec-constraints}

- The broker delivers at least once; ordering is per key, not global.
- Products named in the building blocks are labelled examples; the template depends on open standards where one exists.
- A new process boundary needs a decision record with a measured reason to distribute.

# Conformance {#sec-conformance}

A component conforms when it realises every ABB with the listed SBBs and its build runs the checks below. A component that differs needs a waiver from the architecture forum, with an expiry date.

| Check | Evidence |
| :--- | :--- |
| Every ABB realised | The coverage table above, for the component |
| Single effect per message | Double-delivery fixture passing in the last build |
| Boundaries | Architecture tests passing in the last build |
| Contracts | Contract diff and schema compatibility checks passing in the producer's build |
| Telemetry | A trace that crosses the broker in the component test; redaction tests passing |
| Recovery | A restore of the component's schema rehearsed in the last quarter |

## Where the existing components stand {#sec-existing_components}

| Component | State | What is missing |
| :--- | :--- | :--- |
| Order service core | Conforms, except the returns module | Returns reads the `ordering` schema (waiver W-01) |
| Payments service | Conforms, as an event-sourced variation | Nothing |
| Loyalty | Conforms | Nothing |
| Notification | Conforms since the fix of 17 November | Nothing |
| Fulfilment | Partly | Calls Ordering synchronously (debt item TD-01) |
| Reporting-store loader, analytics export | Do not conform | An inbox (waiver W-03, until 31 January 2027) |

: Conformance of the components in production, December 2026 {#tbl-conformance}

The states are illustrative [@evo-assumptions].

# Known Limitations {#sec-known_limitations}

- Components written before the template conform only after the audit in the postmortem's action AI-05; until then, the forum tracks them as waivers.
- The inbox protects against repeats inside its retention, which is twice the broker's redelivery window; a replay from further back needs a version check in the consumer.
- The template covers back-end components; front-end clients have their own architecture.

# Governance {#sec-governance}

The architecture forum owns this reference architecture and the platform team owns the template that generates it. A change to a building block goes through the advice process with a decision record [@evo-handbook-24-6], and reaches existing components through the template, not by hand.
