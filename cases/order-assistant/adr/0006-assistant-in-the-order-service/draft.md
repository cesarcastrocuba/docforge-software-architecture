# Build the order-support assistant as a module of the Order service, with the model behind a port and read-only tools

2025-10-10
<a id="sec-context"></a>

# Context and Problem Statement

About a fifth of the contact centre's volume concerns orders in progress: a payment still pending, a shipping date, whether an item can still be changed. The answers are in the Order service, but customers cannot find them and agents look them up by hand. The business asked for a conversational assistant on the order page and in the mobile app, launched before the annual sale [1].

A language model is a new kind of dependency for the team: its answers vary, its provider retires versions on its own schedule, and it can be persuaded by the text it reads to do anything its context allows [2]. The Order service already holds the orders, enforces who may read each one and audits what changes them.

Where should the assistant live, and how much may it do on its own?

This document follows [MADR 4.0.0](https://adr.github.io/madr/). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-decision_drivers"></a>

# Decision Drivers

In order of weight:

1. No customer can see another customer's order through the assistant, whatever text reaches the model [2].
2. Answers are grounded in the order's current state and cite their source.
3. A change of model, prompt or help content goes through the pipeline and is measured before customers see it.
4. The feature degrades to a useful answer when the model is slow or unavailable, within a four-second deadline [1].
5. The existing module boundaries and architecture rules keep holding while coding agents write much of the code.
6. Launch before the annual sale in January 2026 [3].

<a id="sec-considered_options"></a>

# Considered Options

- A Support module in the Order service, model behind a port, two read-only tools
- A provider's hosted assistant widget embedded in the storefront
- An extended rule-based decision tree over the order states
- An agent with write tools that can cancel items and change delivery addresses

<a id="sec-decision_outcome"></a>

# Decision Outcome

Chosen option: "A Support module in the Order service, model behind a port, two read-only tools", because it is the only option that meets drivers 1 to 5 together: the assistant reads orders through the use cases that already authorize and audit them, and every model-specific concern sits behind one port the team can test, measure and replace [1].

The module exposes one use case, `AnswerOrderQuestion`. Its adapter fills a versioned prompt template from the repository, retrieves help articles through a retrieval port filtered by market and language, and may call two tools, `GetOrderSummary` and `GetShipmentStatus`, both read-only and both executed with the customer's identity. The model must return JSON with a message, a cited source and a next step from a fixed list; the adapter validates it, retries once on a schema failure and then returns the standard order-status message with a link to the order page [4].

Status: accepted. The rule-based decision tree is kept as the fallback; the agent with write tools is recorded as a later option, to be reopened only with the customer's confirmation of every action.

<a id="sec-consequences"></a>

## Consequences

- Good, because a manipulated model can only read what the customer could already read on the order page; there is no tool that changes anything.
- Good, because model name, version and parameters are configuration behind the port, so a retired model is replaced through the normal release process.
- Good, because the rule-based decision tree over the order states can be kept as the fallback [1].
- Bad, because the team takes on an evaluation set, its upkeep and a cost per answer it must watch; the platform team reports the cost per feature.
- Bad, because the Order service now has a dependency whose latency is measured in seconds; it must stay off the order-placement path.
- Neutral, because the storefront still builds the chat client; the contract between client and backend for frontend is the same for every option except the widget.

<a id="sec-confirmation"></a>

## Confirmation

| Test or control | Pass condition |
| :--- | :--- |
| Fitness function: model client imports | No import of the model client library outside the `Support` module's adapters |
| Fitness function: tools | No tool calls a command use case; tools call `GetOrderSummary` and `GetShipmentStatus` only |
| Evaluation set in the pipeline | Correctness above 90%, citation validity above 98%, zero leaks in the 40 adversarial cases of 320 [2] |
| Failure exercise in pre-production | With the provider blocked, every request answered by the fallback within 4 seconds |
| Release manifest | Model, prompt and retrieval versions pinned; a change of any of them goes through the pipeline |

Review trigger: the business asks the assistant to change an order, the provider changes its data-retention terms, or the fallback serves more than 2% of requests in a week [3].

<a id="sec-pros_and_cons"></a>

# Pros and Cons of the Options

## A Support module in the Order service, model behind a port, two read-only tools

- Good, because authorization, audit and the order's invariants stay in the use cases that already have them [4].
- Good, because the port gives one place for deadlines, retries, caching, redaction, telemetry and cost.
- Bad, because the team must learn to evaluate a probabilistic component, which no one on it had done before.

## A provider's hosted assistant widget embedded in the storefront

- Good, because it was the fastest path to a demonstration.
- Bad, because it needed a broad read interface to orders and placed customer data and authorization outside the team's code [1].
- Bad, because a change of the provider's model would change answers without any release on Harbourline's side.

## An extended rule-based decision tree over the order states

- Good, because it is predictable, cheap and already tested.
- Bad, because the contact logs show questions phrased in too many ways for a tree to recognize them [1].

## An agent with write tools that can cancel items and change delivery addresses

- Good, because it would resolve more contacts without an agent.
- Bad, because it puts state changes behind a probabilistic decision before the team can measure how often the model misreads a request [1].
- Neutral, because the same port and tools can grow into it later, with confirmation by the customer for every action.

<a id="sec-more_information"></a>

# More Information

The specification for the feature will be written with the contact-centre lead next week: question types with acceptance scenarios for each and the fallback behaviour. Refunds stay out of scope unless that work shows a reason to reopen this record. The quality scenarios, the threat model and the low-level design of the `Support` module follow from this record.

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 25.6: An order-support assistant built with specifications*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch25-ai-in-software-architecture.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 25.2: Quality attributes of model-backed components*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch25-ai-in-software-architecture.qmd
3. DocForge software architecture examples (2026). *Order-support assistant case: illustrative assumptions (cases/order-assistant/assumptions.yaml)*.
4. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 25.1: Model-backed components*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch25-ai-in-software-architecture.qmd
