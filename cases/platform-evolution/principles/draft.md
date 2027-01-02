# Architecture Principles: The Checkout Codebase

*The rules every change to the Order service and its neighbours is reviewed and tested against*

2026-12-14
<a id="sec-purpose"></a>

# Purpose and Scope

These principles state the rules the checkout's architecture depends on, so that a team can check its own change against them before anyone reviews it. They are drawn from two years of decision records, incidents and reviews on the Order service, not from a template. Each one is checked by a machine where it can be; the handbook's lesson from the duplicate-notifications incident is that conventions not checked by a machine are eventually broken [1].

The scope is the code the five stream-aligned teams, the pricing team and the platform team change: the Order service core, the Payments service, the consumers of order events and the backends for frontend. Decisions are made through the advice process with decision records and a fortnightly architecture forum [2]; these principles are what the forum's advice is measured against.

This document follows [TOGAF Standard, 10th Edition, architecture principles](https://www.opengroup.org/togaf). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-principles"></a>

# Principles

The principles below are generated from the data file and grouped by TOGAF domain (business, data, application, technology), so every document quotes the same wording.

## P-06 · Every significant decision is recorded with its trigger

**Domain:** Business

### Statement

A decision that is costly to reverse is recorded with its alternatives, consequences and the measured condition that would reopen it.

### Rationale

A decision without its reasons is repeated, reversed by accident or defended past its time; a trigger tells the team when to look again.

### Implications

Decision records live next to the code; the advice process requires one before a change that crosses team boundaries; the forum reviews triggers quarterly.

### Status

Approved

## P-01 · Each piece of data has one owner

**Domain:** Data

### Statement

Every table belongs to one module or service, and nothing else reads or writes it; others ask through the owner's interface or consume its events.

### Rationale

Shared tables couple teams invisibly: a schema change in one place breaks code in another, and no one can say which answer is right.

### Implications

Each module has its own schema and database user; architecture tests forbid cross-schema queries; a report that needs joins reads the reporting store.

### Status

Approved

## P-02 · Every consumer is idempotent

**Domain:** Application

### Statement

Every consumer of a message tolerates receiving it more than once, through an inbox or a version check, and has a single effect per message.

### Rationale

At-least-once delivery redelivers messages after rebalancing, retries and restarts; a consumer that assumes once will eventually act twice.

### Implications

A shared fixture delivers each message twice in every consumer's build; the service template starts with an inbox; the review checklist asks for it.

### Status

Approved

## P-04 · Ports speak the domain

**Domain:** Application

### Statement

Interfaces to external systems are ports owned by the core and named in domain terms; adapters translate and make no business decision.

### Rationale

A port in domain terms survives a change of provider or framework: a second provider needs a new adapter, not a new design.

### Implications

Provider codes are mapped to domain outcomes in the adapter; contract fixtures run against every adapter; the core imports no SDK.

### Status

Approved

## P-05 · Contracts change compatibly

**Domain:** Application

### Statement

APIs and events evolve compatibly within a version; a breaking change gets a new version, a notice period and a sunset with its consumers.

### Rationale

Consumers release on their own schedules; a breaking change by surprise turns one team's release into everyone's incident.

### Implications

Contract diffs and schema compatibility checks run in the producer's build; each version has a named sunset owner.

### Status

Approved

## P-03 · Conventions are checked by a machine

**Domain:** Technology

### Statement

A rule the architecture depends on is enforced by a fitness function in the build, not only written in a document.

### Rationale

Conventions that are not checked by a machine are eventually broken, usually by code written before the convention or by someone who never read it.

### Implications

Dependency rules, latency budgets, synchronous-call limits and event compatibility run as tests; a new rule ships with its check or is marked as a guideline.

### Status

Approved

<a id="sec-applying"></a>

# Applying the Principles

<a id="sec-review_tests"></a>

## How a review tests each principle

[Table 1](#tbl-questions) gives, for each principle, the question the reviewer asks, the evidence that answers it, and an example of a change that fails it.

<a id="tbl-questions"></a>**Table 1.** Review questions

| Principle | Review question | Evidence | A change that fails |
| :--- | :--- | :--- | :--- |
| P-01 | Whose table is this, and who else touches it? | Architecture test for cross-schema access; the module map | A new `cart_sync` table in the `ordering` schema, read by the mobile backend |
| P-02 | What happens when this message arrives twice? | The shared fixture's result in the consumer's build | A notification consumer that sends an email per delivery |
| P-03 | Which test fails if this rule is broken? | The fitness function and its last run | A rule added to the wiki with no check |
| P-04 | Would a second provider need a change in the core? | The port's contract fixtures against each adapter | Provider error codes inspected in an Ordering use case |
| P-05 | Can every current consumer read this change? | Contract diff and schema compatibility check | A field renamed in `OrderConfirmed` without a new version |
| P-06 | Where is the record, and what would reopen it? | The decision record next to the code | A boundary moved after a hallway agreement |

The failing examples are real cases from this codebase: the first is the saved-carts proposal before its review, the second the incident of November 2026.

<a id="sec-fitness"></a>

## How the principles are checked

| Principle | Fitness function | Runs |
| :--- | :--- | :--- |
| P-01 | Architecture test: no query crosses schemas; each module's database user has rights only on its schema | Every build |
| P-02 | Shared fixture delivers each message twice and asserts a single effect [3] | Every consumer's build |
| P-03 | A list of fitness functions, each linked to the rule it checks; a rule without one is a guideline | Monthly forum review |
| P-04 | Contract fixtures for the payment and pricing ports against every adapter | Every build |
| P-05 | Contract diff for the API; full compatibility check for event schemas | Every producer's build |
| P-06 | Check that a change touching two teams' code links a decision record | Every pull request |

The fitness functions for dependencies, latency budgets, synchronous calls and event compatibility are the guardrails of the evolution roadmap [4].

<a id="sec-tensions"></a>

## How the principles pull against each other

- **P-01 against speed.** Reading another module's table is always faster to build than asking its interface. The answer is the interface, or an event and a local read model, never the table.
- **P-05 against cleanup.** Compatible change keeps old fields alive; the sunset with consumers is how they leave, as order events version 1 will by the end of July 2027.
- **P-06 against flow.** Recording every decision would slow teams down; the threshold is "costly to reverse" or "crosses a team boundary", not every choice.

<a id="sec-standards"></a>

# Standards and Guidelines

<a id="tbl-standards"></a>**Table 3.** Standards that make the principles testable

| Standard | Scope | Status |
| :--- | :--- | :--- |
| One schema and one database user per module | Every module and service | Mandatory |
| Inbox or version check in every consumer | Every message consumer | Mandatory |
| Ports in domain terms for external systems | Every integration | Mandatory |
| Contract diff and schema registry checks | Every API and event producer | Mandatory |
| Decision record in MADR format next to the code | Decisions costly to reverse | Mandatory |
| Service template with inbox, outbox and telemetry | New services and consumers | Guideline |

<a id="sec-exceptions"></a>

# Exceptions and Waivers Process

1. The team asks for a waiver at the architecture forum, naming the principle, the component, the reason and the duration.
2. The forum gives advice and records it; the team that owns the component decides and records the decision.
3. A waiver has an expiry date and an owner; an expired waiver is a finding until the team complies.

A waiver of P-02 is not granted for a consumer whose effect reaches a customer or money. A consumer that cannot be made idempotent is stopped until it can.

| Waiver | Principle | Component | Reason | Expires | Owner |
| :--- | :--- | :--- | :--- | :--- | :--- |
| W-01 | P-01 | Returns module | Legacy code reads the `ordering` schema; the reads move to Ordering's interface with work package WP-08 | 2027-07-31 | Fulfilment team lead |
| W-02 | P-05 | Order events version 1 | Its notice period has ended, but two consumers still read it | 2027-07-31 | Ordering team lead |
| W-03 | P-02 | Reporting-store loader and analytics export | No inbox yet; a repeat distorts a report and reaches neither a customer nor money | 2027-01-31 | Platform team lead |

The waivers are illustrative [5]. The forum reports open waivers to the head of engineering each quarter.

<a id="sec-governance"></a>

# Governance and Review

The architecture forum owns these principles and reviews them when an incident, a repeated waiver or a new kind of component shows a gap; P-02 was added in this way after the duplicate-notifications incident [1].

| Measure | Principle | Reported |
| :--- | :--- | :--- |
| Fitness-function failures caught at the change that caused them | All | Monthly |
| Consumers without the shared fixture | P-02 | Monthly; zero to pass |
| Open waivers and their age | All | Quarterly |
| Decisions whose trigger was met but not reviewed | P-06 | Quarterly |

New team members learn the principles through katas and mentored decision records at the forum, so that decision skill spreads with decision authority [2].

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.4: Responding to an incident, duplicate notifications*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 24.6: Reorganizing around the checkout's contexts*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch24-socio-technical-architecture.qmd
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 3.7: Fitness functions in the codebase*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch03-quality-attribute-tactics.qmd
4. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 23.6: Two years of evolving the Order service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch23-evolving-architecture.qmd
5. DocForge software architecture examples (2026). *Platform evolution case: illustrative assumptions (cases/platform-evolution/assumptions.yaml)*.
