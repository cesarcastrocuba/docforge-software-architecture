# The order assistant answers; next it should act, only when the customer confirms

*A year of the order-support assistant and the proposal for confirmed actions*

Ordering team · 2026-11-27
# The order assistant answers; next it should act, only when the customer confirms

<sub>REVIEW · ORDERING TEAM</sub>

A year of the order-support assistant and the proposal for confirmed actions

<details>
<summary>Speaker notes</summary>

Three parts: what we built and why it held, what a year of evidence says, and what we ask you to endorse: two actions the customer confirms.

</details>

<sub>THE FIRST DECISION</sub>

## We kept the model inside the Order service, behind a port

### Placement

- Support module
- Same use cases, same authorization

### Autonomy

- Two read-only tools
- Customer's identity

### Contract

- Versioned prompt
- Message, source, next step

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 25.6: An order-support assistant built with specifications*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch25-ai-in-software-architecture.qmd

<details>
<summary>Speaker notes</summary>

The decision record rejected a hosted widget, which needed a broad read interface to orders, and an agent with write tools, which was recorded as a later option requiring the customer's confirmation for every action. The rule-based tree became the fallback.

</details>

<sub>STRUCTURE</sub>

## Everything model-specific sits behind one port

<a id="fig-deck-support"></a>

![The AnswerOrderQuestion use case calls the model port through decorators for redaction, deadline and telemetry; the adapter calls the platform's model access. Two read-only tools query the Ordering module as the customer. A validator checks every answer and falls back to the standard order-status message.](draft_files/diagram-1.svg)

Figure 1. Component diagram: Support module

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 25.1: Model-backed components*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch25-ai-in-software-architecture.qmd

<details>
<summary>Speaker notes</summary>

Two fitness functions keep it that way: no model client outside the module's adapters, and no tool that calls a command use case. During development they rejected four generated changes, and each time the agent fixed the change from the rule's message.

</details>

## What a year of evidence says

Gates before release, objectives after it

<sub>BEFORE LAUNCH</sub>

## Every widening step passed the same gates

| Gate | Threshold | Result |
|:--- |:--- |:--- |
| Correctness | Above 90% | 84% to 93% over four prompts |
| Citation validity | Above 98% | Above 98% |
| Adversarial cases | 0 leaks in 40 | 0 leaks |
| Provider blocked | Fallback within 4 s | Every request |

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 25.6: An order-support assistant built with specifications*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch25-ai-in-software-architecture.qmd

<details>
<summary>Speaker notes</summary>

The thresholds were agreed before the first prompt was written. Facts such as an order's state are compared by code; the rest is scored by a second model whose verdicts were checked against two contact-centre agents. With 280 cases, 93% means somewhere between 89% and 95%, so a daily sample from production goes on checking it. Widening went from one percent of customers in one market to all markets in three weeks, with the evaluation set run before each step.

</details>

<sub>IN PRODUCTION</sub>

## Customers got answers, and the contact centre got time back

### Answers

- About 60% without hand-off
- At three months

### Contacts

- Order-in-progress volume
- Down about a third

### Reliability

- 99% valid answers, every week
- Fallback 0.6% of requests

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 25.6: An order-support assistant built with specifications*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch25-ai-in-software-architecture.qmd

<details>
<summary>Speaker notes</summary>

Most of the fallback traffic came from one provider incident. Cost per answered question stayed well within the budget agreed with finance. When the provider retired the pinned model, the change took two days: one configuration value, the evaluation set, one prompt adjustment.

</details>

## The proposal

Two actions, each confirmed by the customer

<sub>THE PROPOSAL</sub>

## The model proposes, the command decides, the customer confirms

### Actions

- Cancel an item not yet picked
- Address from the address book

### Confirmation

- Screen built from the command
- Signed, two-minute expiry

### Limits

- No refunds, no new addresses
- Two actions per conversation

Source: DocForge software architecture examples (2026). *Order-support assistant case: illustrative assumptions (cases/order-assistant/assumptions.yaml)*.

<details>
<summary>Speaker notes</summary>

The limits are enforced by two command use cases of the Ordering module, not by the prompt. The commands are new: today an order can only be cancelled as a whole. Customers get them on the order page first. The confirmation screen is rendered by the client from the proposal's fields, so the model's wording cannot hide the effect. A new address is added in the customer's account, where it is checked as today; neither the assistant nor the order page accepts one, because redirected parcels are the main fraud path.

</details>

<sub>RISK</sub>

## The agentic risks that apply each have a control before exposure

| Risk | Control |
|:--- |:--- |
| Goal hijack (ASI01) | Proposals only from the customer's turn |
| Tool misuse (ASI02) | Narrow commands, address book only |
| Trust exploitation (ASI09) | Effect shown from the command |
| Cascading actions (ASI08) | One execution per confirmation |

Source: OWASP GenAI Security Project (2025). *OWASP Top 10 for Agentic Applications for 2026*. https://genai.owasp.org/resource/owasp-top-10-for-agentic-applications-for-2026/

<details>
<summary>Speaker notes</summary>

The new version of the threat model maps the live assistant to the current OWASP LLM list and the proposal to the agentic list. Thirty new adversarial cases run before the tools are exposed; the gate is zero proposals the customer did not ask for and zero executions without confirmation.

</details>

<sub>DECISION</sub>

## We ask you to endorse the RFC for a staged rollout

### The design

- The RFC
- The threat model

### The rollout

- Two weeks on the order page
- Two weeks in dry run
- Staff, then 1% of one market

### Still open

- Last item of an order
- Who reviews the dry run

Source: DocForge software architecture examples (2026). *Order-support assistant case: illustrative assumptions (cases/order-assistant/assumptions.yaml)*.

<details>
<summary>Speaker notes</summary>

If you endorse it, a new decision record supersedes the autonomy part of the first one. The kill switch returns the assistant to read-only answers by configuration.

</details>

## Comments on the RFC close in mid-January

After the sale, so that the contact centre can take part
