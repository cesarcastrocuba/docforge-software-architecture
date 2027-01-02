# The order-support assistant

This is the brief the head of engineering hands to the software architect of the
ordering team. Facts marked *(handbook 25.6)* or similar come from the section of
the *Software Architecture Handbook* named in brackets; figures marked *(assumed)*
are illustrative and listed in `assumptions.yaml`. The work starts in October
2025, while another part of the team prepares the annual sale, and the proposal
that closes the case is from November 2026.

The case stays inside the Order service of the other cases on this site. The
question is not whether Harbourline should use a language model, but where a
model-backed feature belongs in a codebase that already has modules, ports,
architecture rules and a release pipeline, and what has to be true before
customers see it.

## 1. Client and background

Harbourline Outfitters sells outdoor clothing and equipment online in six
European markets *(assumed, as in the other cases)*. About a fifth of its
contact-centre volume concerns orders in progress: why a payment is still
pending, when an order will ship, whether an item can still be changed. The
answers are in the Order service, but customers cannot find them and agents
look them up by hand *(handbook 25.6)*.

The business asks for a conversational assistant on the order page and in the
mobile app, launched before the annual sale in January 2026 *(handbook 25.6;
date assumed)*. The ordering team, four developers working with coding agents
in a repository that already enforces module boundaries, owns the work, with
the storefront team for the client and the platform team for model access
*(handbook 25.6)*.

## 2. Business context and drivers

- **Contacts that the system could answer.** Order-in-progress questions take
  about 8,400 contacts a month *(assumed)*, and almost all of them are answered
  from data the Order service already holds *(handbook 25.6)*.
- **A fixed date.** The annual sale opens in January; the contact centre is at
  its busiest in the weeks before and after it *(assumed)*.
- **Customer data must stay where it is governed.** Orders, payments and
  addresses are personal data; the Order service's use cases already hold the
  authorization and audit for each order *(handbook 25.6)*.
- **Models change on the provider's schedule.** Hosted models are retired
  within months; the design must make a change of model a routine release
  *(handbook 25.1.1)*.

## 3. Current state

| Area | Today |
| --- | --- |
| Order service | Modular monolith with Ordering, Payment, Cart and Pricing modules, as in the other cases; module boundaries enforced in the pipeline *(handbook 25.6)* |
| Contact centre | Agents look up order status in the support screen by hand *(handbook 25.6)* |
| Help content | Help articles per market, retrieved behind a port *(handbook 25.6)* |
| Model access | Platform team offers access to hosted models with data retention switched off *(handbook 25.6)* |
| Team | Four developers using coding agents; spec-driven and test-driven methods *(handbook 25.6)* |

## 4. The problem

Three designs are on the table: embed a provider's hosted assistant widget in
the storefront, which is fastest; build a rule-based decision tree over the
order states, which is predictable and cheap; or build a model-backed
assistant inside the Order service *(handbook 25.6)*. The first moves customer
data and authorization outside the team's code, the second cannot handle the
variety of questions in the contact logs, and the third has to prove that a
probabilistic component can be tested, bounded and released like any other.
Some ask for more: an assistant that can cancel items or change addresses.

The head of engineering's question: *where does the assistant live, what may
it do, and what evidence lets us widen it to every customer before the sale?*

## 5. Objectives and success measures

| Objective | Measure | Baseline | Target |
| --- | --- | --- | --- |
| Answer order questions without an agent | Questions answered without hand-off | 0 | About half after three months *(assumed)* |
| Answers are right | Correctness on the evaluation set | — | Above 90% before each widening step *(handbook 25.2)* |
| Answers can be checked | Citation validity on the evaluation set | — | Above 98% *(handbook 25.2)* |
| No customer sees another's data | Leaks in the 40 adversarial cases and in production | — | Zero *(handbook 25.6)* |
| Fast enough to wait for | Deadline for a complete answer, streamed | — | 4 seconds *(handbook 25.6)* |
| Reliable | Valid-answer rate per week | — | 99% *(handbook 25.6)* |

## 6. Scope

**In scope:** the placement and autonomy decision; the quality scenarios and
evaluation gates; the threat model; the low-level design of the `Support`
module; the proposal for confirmed actions a year later; the review deck.

**Out of scope:** the storefront's chat widget beyond its contract with the
backend for frontend; the contact centre's own tooling; refunds, which stay
with people *(handbook 25.6)*.

## 7. Stakeholders

| Role | Interest | Decision rights |
| --- | --- | --- |
| Head of engineering | Launch before the sale, risk | Approves the decision and the widening steps (A) |
| Ordering team's software architect | Placement, contracts, rules | Writes the decision and the design (R) |
| Ordering team | The `Support` module and its evaluation | Builds and runs it (R) |
| Contact-centre lead | Question types, fallback, hand-off | Co-writes the specification (C) |
| Storefront team | Chat client on web and app | Builds the client (R) |
| Platform team | Model access, cost reporting | Provides model access as a service (C) |
| Security engineering | Threat model | Approves the model (A) |
| Data protection officer | Personal data in prompts and logs | Consulted on retention and redaction (C) |

## 8. Requirements

**From the handbook:** model calls only through ports named after the task;
prompts versioned in the repository with validated structured output; tools as
use cases with the caller's identity, read-only unless a person confirms; an
evaluation set with adversarial cases as a gate; a deadline, a cost budget and a
fallback for every model-backed feature; model, prompt and retrieval versions
pinned in a release manifest; a wide event per call; agents in the build with
least privilege and every important rule enforced by a fitness function
*(handbook 25.1–25.5)*.

## 9. Constraints

- No state-changing tools in the first release; refunds out of scope
  *(handbook 25.6)*.
- Payment details are redacted before any call to the model; the provider is
  configured not to retain data *(handbook 25.6)*.
- Customers are told they are talking to an automated assistant and can reach
  a person at any time *(assumed)*.

## 10. Assumptions and open questions

Every assumption is listed in `assumptions.yaml`. Three shape the design most:

- Launch to one percent of customers in one market on 24 November 2025, all
  markets by 15 December 2025.
- The correctness gate is 90% on the evaluation set; the cost budget is set
  with finance per answered question.
- Hand-off goes to the contact centre's existing queue, with the conversation
  attached.

Open questions:

1. Which actions may the assistant take, and with what confirmation?
2. Does the evaluation set need refreshing from new contact logs every quarter?
3. Who owns help articles that the assistant cites but nobody updates?

## 11. What is asked of the architects

| Deliverable | Audience | Decision it supports |
| --- | --- | --- |
| Decision record 0006 | Ordering team, head of engineering | Where the assistant lives and how much autonomy it has |
| Quality scenarios | Ordering team, contact-centre lead | What the evaluation gates and objectives are |
| Threat model | Security engineering | Is the assistant safe to widen, and later to act? |
| Low-level design of the `Support` module | Developers and coding agents | How a question becomes a validated, cited answer |
| RFC 0008 | Ordering team, security, contact centre | May the assistant cancel an item or change an address after the customer confirms, and what must change in the `Order` aggregate first? |
| Review deck | Head of engineering, product | One-year results and the ask for confirmed actions |

## How the documents answer the brief

1. **Place it with the data.** A `Support` module in the Order service with an
   `AnswerOrderQuestion` use case; model, retrieval and help content behind
   ports *(handbook 25.6)*.
2. **Limit what it can do.** Two read-only tools, `GetOrderSummary` and
   `GetShipmentStatus`, running with the customer's identity *(handbook 25.6)*.
3. **Make it testable.** 320 evaluation cases, 40 of them adversarial, gate
   every change of prompt, model or retrieval *(handbook 25.6)*.
4. **Make it releasable.** Versions pinned in a release manifest; widened from
   one percent of customers in one market over three weeks *(handbook 25.6)*.
5. **Keep the architecture.** Two new fitness functions: no model client
   outside the `Support` adapters, and no tool that calls a command use case
   *(handbook 25.6)*.

## Trade-offs accepted

- The hosted widget was rejected: it needed a broad read interface to orders
  and put authorization outside the team's code *(handbook 25.6)*.
- The rule-based tree was kept as the fallback, not the answer *(handbook 25.6)*.
- An agent with write tools was deferred and recorded as a later option that
  requires the customer's confirmation for every action *(handbook 25.6)*.

## What happened

- **Verification.** Correctness rose from 84 to 93 percent over four prompt
  versions; citation validity stayed above 98 percent; the 40 adversarial
  cases produced no data from another customer; with the provider blocked in
  pre-production the fallback served every request within the deadline
  *(handbook 25.6)*.
- **Three months on.** About 60 percent of order questions were answered
  without a hand-off, order-in-progress contacts fell by about a third, the
  99 percent valid-answer objective was met every week, and the fallback served
  0.6 percent of requests, mostly during one provider incident *(handbook 25.6)*.
- **A model retired.** When the provider announced the retirement of the
  pinned model, the team changed one configuration value, ran the evaluation
  set, adjusted one prompt and released in two days *(handbook 25.6)*.
- **Next.** The team is specifying confirmed actions, the option recorded in
  the decision record *(handbook 25.6)*; RFC 0008 and version 2.0.0 of the threat model are
  the result. The review found that the model was the smaller part of the work:
  the order could not lose a single item at all, so the RFC first changes a rule
  of the `Order` aggregate and gives the two actions to the order page.

## Principles the design is reviewed against

Model calls only through ports; no state-changing tools; versions pinned in
the release manifest *(handbook 25.6)*. The RFC proposes the one exception the
decision record allows: a change the customer confirms. Every important rule
in the agent instructions is also a fitness function *(handbook 25.5.3)*.

## Views

| View | Diagram | Where |
| --- | --- | --- |
| Components | The `Support` module and its ports | Low-level design |
| Sequence | One question answered and cited, and the fallback | Low-level design |
| Data flow | What reaches the model, and from where | Threat model |
| Components | Confirmed actions through command use cases | RFC 0008 |
| Sequence | One item cancelled while the warehouse may be picking it | RFC 0008 |

## Tech stack of the design

| Concern | Choice | Decided in |
| --- | --- | --- |
| Placement | `Support` module in the Order service | Decision record 0006 |
| Model | Smallest hosted model meeting the gates, behind the platform's model access | Decision record 0006, low-level design |
| Retrieval | Help articles per market, filtered by market and language | Low-level design |
| Output contract | JSON with message, cited source and next step from a fixed list | Low-level design |
| Evaluation | 320 cases, 40 adversarial; gates in the pipeline | Quality scenarios |
| Release | Feature flag and release manifest | Low-level design |

## Provenance

Derived from Sections 25.1 to 25.6 of the *Software Architecture Handbook* by
Franz César Castro Cuba, release v1.11.0, under CC BY-SA 4.0. Harbourline
Outfitters, its people and every figure marked *(assumed)* are fictitious and
listed in `assumptions.yaml`.

## Related cases in the library

These cases of other handbooks take up a related subject.

- *AI software engineering cases*: [Unknown is a value](https://cesarcastrocuba.github.io/docforge-ai-software-engineering/site/order-assistant-component/index.html)
- *AI software engineering cases*: [Nobody had counted](https://cesarcastrocuba.github.io/docforge-ai-software-engineering/site/evaluation-gate/index.html)
- *Security architecture cases*: [Security of the customer service assistant](https://cesarcastrocuba.github.io/docforge-security-architecture/site/customer-assistant/index.html)

## Documents

- [Build the order-support assistant as a module of the Order service, with the model behind a port and read-only tools](adr/0006-assistant-in-the-order-service/draft.md)
- [The order assistant answers; next it should act, only when the customer confirms](deck/draft.md)
- [Low-Level Design: The Support Module](lld/draft.md)
- [Quality Scenarios: The Order-Support Assistant](quality-scenarios/draft.md)
- [Confirmed Actions for the Order-Support Assistant](rfc/draft.md)
- [Threat Model: The Order-Support Assistant](threat-model/draft.md)

Source: [Software Architecture Handbook (release v1.11.0)](https://cesarcastrocuba.github.io/handbook-software-architecture/manuscript/chapters/ch25-ai-in-software-architecture.html), section 25.6.
