---
title: "The order assistant answers; next it should act, only when the customer confirms"
subtitle: "A year of the order-support assistant and the proposal for confirmed actions"
author: "Ordering team"
doc_type: "presentation"
language: "en"
template: "modern"
date: "2026-11-27"
topic: "Order-support assistant"
variants: [full, condensed]
---

<!-- layout: title -->
Kicker: Review · ordering team
# The order assistant answers; next it should act, only when the customer confirms
A year of the order-support assistant and the proposal for confirmed actions

Note:
Three parts: what we built and why it held, what a year of evidence says, and what we ask you to endorse: two actions the customer confirms.

---

<!-- layout: cards -->
Kicker: The first decision
# We kept the model inside the Order service, behind a port

## Placement
- Support module
- Same use cases, same authorization

## Autonomy
- Two read-only tools
- Customer's identity

## Contract
- Versioned prompt
- Message, source, next step

Source: [@assist-handbook-25-6]

Note:
The decision record rejected a hosted widget, which needed a broad read interface to orders, and an agent with write tools, which was recorded as a later option requiring the customer's confirmation for every action. The rule-based tree became the fallback.

---

<!-- layout: content -->
Kicker: Structure
# Everything model-specific sits behind one port

```diagram
type: c4-component
id: deck-support
min_text: 8
title: "Support module"
alt: "The AnswerOrderQuestion use case calls the model port through decorators for redaction, deadline and telemetry; the adapter calls the platform's model access. Two read-only tools query the Ordering module as the customer. A validator checks every answer and falls back to the standard order-status message."
elements:
  - {id: usecase, kind: component, label: "AnswerOrderQuestion", technology: "Use case", description: "One question, one answer", at: [0, 0]}
  - {id: decorators, kind: component, label: "Decorators", technology: "Redact, deadline, telemetry", description: "Around the port", at: [0, 1]}
  - {id: adapter, kind: component, label: "Model adapter", technology: "Driven adapter", description: "Pinned prompt", at: [0, 2]}
  - {id: validator, kind: component, label: "Validator and fallback", technology: "Schema, source", description: "Generic answer on failure", at: [1, 0]}
  - {id: tools, kind: component, label: "Read-only tools", technology: "Caller's identity", description: "Order, shipment", at: [1, 2]}
relations:
  - {from: usecase, to: decorators, label: "Answer"}
  - {from: decorators, to: adapter, label: "Redacted"}
  - {from: adapter, to: tools, label: "Tool request"}
  - {from: usecase, to: validator, label: "Validate"}
```

Source: [@assist-handbook-25-1]

Note:
Two fitness functions keep it that way: no model client outside the module's adapters, and no tool that calls a command use case. During development they rejected four generated changes, and each time the agent fixed the change from the rule's message.

---

<!-- layout: section -->
# What a year of evidence says
Gates before release, objectives after it

---

<!-- layout: comparison -->
Kicker: Before launch
# Every widening step passed the same gates

| Gate | Threshold | Result |
| :--- | :--- | :--- |
| Correctness | Above 90% | 84% to 93% over four prompts [@assist-handbook-25-6] |
| Citation validity | Above 98% | Above 98% [@assist-handbook-25-6] |
| Adversarial cases | 0 leaks in 40 | 0 leaks [@assist-handbook-25-6] |
| Provider blocked | Fallback within 4 s | Every request [@assist-handbook-25-6] |

Source: [@assist-handbook-25-6]

Note:
The thresholds were agreed before the first prompt was written. Facts such as an order's state are compared by code; the rest is scored by a second model whose verdicts were checked against two contact-centre agents. With 280 cases, 93% means somewhere between 89% and 95%, so a daily sample from production goes on checking it. Widening went from one percent of customers in one market to all markets in three weeks, with the evaluation set run before each step [@assist-handbook-25-6].

---

<!-- layout: cards -->
Kicker: In production
# Customers got answers, and the contact centre got time back

## Answers
- About 60% without hand-off [@assist-handbook-25-6]
- At three months

## Contacts
- Order-in-progress volume
- Down about a third

## Reliability
- 99% valid answers, every week [@assist-handbook-25-6]
- Fallback 0.6% of requests [@assist-handbook-25-6]

Source: [@assist-handbook-25-6]

Note:
Most of the fallback traffic came from one provider incident. Cost per answered question stayed well within the budget agreed with finance. When the provider retired the pinned model, the change took two days: one configuration value, the evaluation set, one prompt adjustment.

---

<!-- layout: section -->
# The proposal
Two actions, each confirmed by the customer

---

<!-- layout: cards -->
Kicker: The proposal
# The model proposes, the command decides, the customer confirms

## Actions
- Cancel an item not yet picked
- Address from the address book

## Confirmation
- Screen built from the command
- Signed, two-minute expiry

## Limits
- No refunds, no new addresses
- Two actions per conversation

Source: [@assist-assumptions]

Note:
The limits are enforced by two command use cases of the Ordering module, not by the prompt. The commands are new: today an order can only be cancelled as a whole. Customers get them on the order page first. The confirmation screen is rendered by the client from the proposal's fields, so the model's wording cannot hide the effect. A new address is added in the customer's account, where it is checked as today; neither the assistant nor the order page accepts one, because redirected parcels are the main fraud path.

---

<!-- layout: comparison -->
Kicker: Risk
# The agentic risks that apply each have a control before exposure

| Risk | Control |
| :--- | :--- |
| Goal hijack (ASI01) [@assist-owasp-agentic] | Proposals only from the customer's turn |
| Tool misuse (ASI02) [@assist-owasp-agentic] | Narrow commands, address book only |
| Trust exploitation (ASI09) [@assist-owasp-agentic] | Effect shown from the command |
| Cascading actions (ASI08) [@assist-owasp-agentic] | One execution per confirmation |

Source: [@assist-owasp-agentic]

Note:
The new version of the threat model maps the live assistant to the current OWASP LLM list and the proposal to the agentic list. Thirty new adversarial cases run before the tools are exposed; the gate is zero proposals the customer did not ask for and zero executions without confirmation.

---

<!-- layout: cards -->
Kicker: Decision
# We ask you to endorse the RFC for a staged rollout

## The design
- The RFC
- The threat model

## The rollout
- Two weeks on the order page
- Two weeks in dry run
- Staff, then 1% of one market [@assist-assumptions]

## Still open
- Last item of an order
- Who reviews the dry run

Source: [@assist-assumptions]

Note:
If you endorse it, a new decision record supersedes the autonomy part of the first one. The kill switch returns the assistant to read-only answers by configuration.

---

<!-- layout: closing -->
# Comments on the RFC close in mid-January
After the sale, so that the contact centre can take part
