---
title: "Architecture Principles: The Checkout Codebase"
subtitle: "The rules every change to the Order service and its neighbours is reviewed and tested against"
doc_type: principles
scope: "The Order service core, the Payments service, their consumers and the backends for frontend"
owner: "Architecture forum"
language: en
date: "2026-12-14"
data:
  principles: "data/principles.yaml"
document_control:
  version: "1.1.0"
  status: "Approved"
  owner: "Architecture forum"
  reviewers:
    - "Team leads of the five stream-aligned teams"
    - "Platform team lead"
  approvers:
    - "Head of engineering"
  history:
    - version: "1.0.0"
      date: "2026-11-13"
      author: "Architecture forum"
      changes: "Five principles drawn from two years of decision records and incidents"
    - version: "1.1.0"
      date: "2026-12-14"
      author: "Architecture forum"
      changes: "Review question, evidence and fitness function per principle; tensions; waivers; the idempotency principle added as P-02 after INC-2026-231, and the later ones renumbered"
---

# Purpose and Scope {#sec-purpose}

These principles state the rules the checkout's architecture depends on, so that a team can check its own change against them before anyone reviews it. They are drawn from two years of decision records, incidents and reviews on the Order service, not from a template. Each one is checked by a machine where it can be; the handbook's lesson from the duplicate-notifications incident is that conventions not checked by a machine are eventually broken [@evo-handbook-a4].

The scope is the code the five stream-aligned teams, the pricing team and the platform team change: the Order service core, the Payments service, the consumers of order events and the backends for frontend. Decisions are made through the advice process with decision records and a fortnightly architecture forum [@evo-handbook-24-6]; these principles are what the forum's advice is measured against.

<!-- standards -->

# Principles {#sec-principles}

The principles below are generated from the data file and grouped by TOGAF domain (business, data, application, technology), so every document quotes the same wording.

<!-- principles -->

# Applying the Principles {#sec-applying}

## How a review tests each principle {#sec-review_tests}

@tbl-questions gives, for each principle, the question the reviewer asks, the evidence that answers it, and an example of a change that fails it.

| Principle | Review question | Evidence | A change that fails |
| :--- | :--- | :--- | :--- |
| P-01 | Whose table is this, and who else touches it? | Architecture test for cross-schema access; the module map | A new `cart_sync` table in the `ordering` schema, read by the mobile backend |
| P-02 | What happens when this message arrives twice? | The shared fixture's result in the consumer's build | A notification consumer that sends an email per delivery |
| P-03 | Which test fails if this rule is broken? | The fitness function and its last run | A rule added to the wiki with no check |
| P-04 | Would a second provider need a change in the core? | The port's contract fixtures against each adapter | Provider error codes inspected in an Ordering use case |
| P-05 | Can every current consumer read this change? | Contract diff and schema compatibility check | A field renamed in `OrderConfirmed` without a new version |
| P-06 | Where is the record, and what would reopen it? | The decision record next to the code | A boundary moved after a hallway agreement |

: Review questions {#tbl-questions}

The failing examples are real cases from this codebase: the first is the saved-carts proposal before its review, the second the incident of November 2026.

## How the principles are checked {#sec-fitness}

| Principle | Fitness function | Runs |
| :--- | :--- | :--- |
| P-01 | Architecture test: no query crosses schemas; each module's database user has rights only on its schema | Every build |
| P-02 | Shared fixture delivers each message twice and asserts a single effect [@evo-handbook-3-7] | Every consumer's build |
| P-03 | A list of fitness functions, each linked to the rule it checks; a rule without one is a guideline | Monthly forum review |
| P-04 | Contract fixtures for the payment and pricing ports against every adapter | Every build |
| P-05 | Contract diff for the API; full compatibility check for event schemas | Every producer's build |
| P-06 | Check that a change touching two teams' code links a decision record | Every pull request |

The fitness functions for dependencies, latency budgets, synchronous calls and event compatibility are the guardrails of the evolution roadmap [@evo-handbook-23-6].

## How the principles pull against each other {#sec-tensions}

- **P-01 against speed.** Reading another module's table is always faster to build than asking its interface. The answer is the interface, or an event and a local read model, never the table.
- **P-05 against cleanup.** Compatible change keeps old fields alive; the sunset with consumers is how they leave, as order events version 1 will by the end of July 2027.
- **P-06 against flow.** Recording every decision would slow teams down; the threshold is "costly to reverse" or "crosses a team boundary", not every choice.

# Standards and Guidelines {#sec-standards}

| Standard | Scope | Status |
| :--- | :--- | :--- |
| One schema and one database user per module | Every module and service | Mandatory |
| Inbox or version check in every consumer | Every message consumer | Mandatory |
| Ports in domain terms for external systems | Every integration | Mandatory |
| Contract diff and schema registry checks | Every API and event producer | Mandatory |
| Decision record in MADR format next to the code | Decisions costly to reverse | Mandatory |
| Service template with inbox, outbox and telemetry | New services and consumers | Guideline |

: Standards that make the principles testable {#tbl-standards}

# Exceptions and Waivers Process {#sec-exceptions}

1. The team asks for a waiver at the architecture forum, naming the principle, the component, the reason and the duration.
2. The forum gives advice and records it; the team that owns the component decides and records the decision.
3. A waiver has an expiry date and an owner; an expired waiver is a finding until the team complies.

A waiver of P-02 is not granted for a consumer whose effect reaches a customer or money. A consumer that cannot be made idempotent is stopped until it can.

| Waiver | Principle | Component | Reason | Expires | Owner |
| :--- | :--- | :--- | :--- | :--- | :--- |
| W-01 | P-01 | Returns module | Legacy code reads the `ordering` schema; the reads move to Ordering's interface with work package WP-08 | 2027-07-31 | Fulfilment team lead |
| W-02 | P-05 | Order events version 1 | Its notice period has ended, but two consumers still read it | 2027-07-31 | Ordering team lead |
| W-03 | P-02 | Reporting-store loader and analytics export | No inbox yet; a repeat distorts a report and reaches neither a customer nor money | 2027-01-31 | Platform team lead |

The waivers are illustrative [@evo-assumptions]. The forum reports open waivers to the head of engineering each quarter.

# Governance and Review {#sec-governance}

The architecture forum owns these principles and reviews them when an incident, a repeated waiver or a new kind of component shows a gap; P-02 was added in this way after the duplicate-notifications incident [@evo-handbook-a4].

| Measure | Principle | Reported |
| :--- | :--- | :--- |
| Fitness-function failures caught at the change that caused them | All | Monthly |
| Consumers without the shared fixture | P-02 | Monthly; zero to pass |
| Open waivers and their age | All | Quarterly |
| Decisions whose trigger was met but not reviewed | P-06 | Quarterly |

New team members learn the principles through katas and mentored decision records at the forum, so that decision skill spreads with decision authority [@evo-handbook-24-6].
