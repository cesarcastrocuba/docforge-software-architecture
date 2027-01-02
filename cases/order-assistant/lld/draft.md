# Low-Level Design: The Support Module

*How a customer's question becomes a validated, cited answer inside the Order service*

2025-11-14
<a id="sec-introduction"></a>

# Introduction

This document designs the `Support` module that decision record 0006 added to the Order service. It is written for the developers of the ordering team and for the coding agents that implement most of its tasks; the agent instruction file points here rather than repeating it. The quality scenarios keep the targets; this document keeps the parts, the contracts and the behaviour on every failure.

This document follows IEEE Std 1016-2009. It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-purpose"></a>

## Purpose

The design must make a model-backed feature behave like the rest of the service: authorized by the same use cases, testable without the model, observable call by call and releasable through the same pipeline [1]. It decides which ports the module has, what the model may see and return, how tools are bounded and what happens when any step fails.

<a id="sec-scope"></a>

## Scope

The design covers the `AnswerOrderQuestion` use case, its three driven ports (model, retrieval, help content), the two tools, output validation, the fallback, telemetry and the release manifest. It does not cover the chat client of the storefront, the contact centre's queue beyond the hand-off message, or the platform team's model access service beyond its contract.

<a id="sec-references"></a>

## References

- Decision record 0006 and the quality scenarios of the assistant, version 1.0.0; version 1.1.0 takes the first-text budget from this design.
- The feature specification: twelve question types with acceptance scenarios, and the fallback behaviour [2].
- Handbook Sections 25.1 and 25.2 for the patterns this design applies [1] [3].

<a id="sec-stakeholders"></a>

# Design Stakeholders and Concerns

| Stakeholder | Concern | View that answers it |
| :--- | :--- | :--- |
| Ordering developers and coding agents | Where code goes; which rules the build enforces | [Logical Structure](#sec-logical_structure), [Test Approach](#sec-test_approach) |
| Storefront team | The streaming contract with the backend for frontend | [Interfaces](#sec-interfaces) |
| Contact-centre lead | Hand-off and fallback wording | [Error Handling](#sec-error_handling) |
| Security engineering | What reaches the model; what tools can do | [Information](#sec-information), [Interfaces](#sec-interfaces) |
| Platform team | Calls, tokens and cost per feature | [Resources](#sec-resources) |

<a id="sec-context"></a>

# Context

The use case is called by the backend for frontend of the web storefront and of the mobile app, with the customer's session. It calls two query use cases of the Ordering module through their published interfaces, the content system for help articles, and the platform team's model access service, which forwards to the hosted model with data retention switched off [2].

| Neighbour | Input to the component | Output from the component | Protocol |
| :--- | :--- | :--- | :--- |
| Backends for frontend | Question, conversation identifier, the customer's identity | Streamed answer: message, then source and next step | HTTP with server-sent events |
| Ordering module | Order summary and shipment status for the caller's orders | Query requests with the caller's identity | In-process published interface |
| Content system | Help articles by market and language | Search request | Retrieval port, HTTP |
| Model access service | Generated tokens, usage | Rendered prompt, tool results | Model port, HTTPS |
| Contact-centre queue | None | Hand-off with the conversation attached | Message |

<a id="sec-composition"></a>

# Composition

[Figure 1](#fig-lld-composition) opens the module. The model sits behind the `AnswerModel` port; the adapter is the only code that knows a provider. Decorators around the port add redaction, the deadline budget and telemetry, composed in the configurator [1]. The order reaches the model only through the tools, so the tools map their results without payment details; the decorator covers what the customer typed.

<a id="fig-lld-composition"></a>

![The AnswerOrderQuestion use case calls the answer model port through decorators for redaction, deadline and telemetry, and the provider adapter calls the model access service. The use case calls the help retrieval port, implemented by an adapter on the content system. The model may request two tools, which call the Ordering module's query use cases with the customer's identity. An output validator checks every answer; on failure the fallback returns the standard order-status message.](draft_files/diagram-1.svg)

Figure 1. Component diagram: Support module of the Order service

<a id="sec-logical_structure"></a>

# Logical Structure

| Module or class | Responsibility | Depends on |
| :--- | :--- | :--- |
| `AnswerOrderQuestion` (use case) | Load the conversation, retrieve articles, open the deadline budget, call the model port, validate while streaming, emit the wide event | `AnswerModel`, `HelpRetrieval`, `OutputValidator`, `Fallback` |
| `AnswerModel` (port) | Typed task: question, turns, articles and the deadline budget in; a stream of `Answer` parts out | Nothing |
| `HostedModelAdapter` (driven adapter) | Fill the prompt template, call the model access service, run tool requests within the remaining budget, parse the output | Model access client, `ToolRegistry` |
| `FakeAnswerModel` (test adapter) | Scripted answers for unit and component tests | Nothing |
| `RedactingAnswerModel`, `DeadlineAnswerModel`, `TelemetryAnswerModel` (decorators) | Remove card fragments the customer typed; stop every call when the 3.5 s budget of the question is spent; record versions, tokens and cost | `AnswerModel` |
| `ToolRegistry` | The two read-only tools and their descriptions, versioned with the prompt; results mapped without payment details | Ordering query interface |
| `HelpRetrieval` (port) and `ContentSearchAdapter` | Up to three articles by market and language, labelled with their source | Content system |
| `OutputValidator` | Per chunk: order references; at the end: JSON schema, known source, next step from the list | Nothing |
| `Fallback` | The decision tree's order-status message, link and hand-off | Ordering query interface |

Two architecture rules guard the structure: no import of the model client outside the module's adapters, and no tool that depends on a command use case [2].

<a id="sec-interfaces"></a>

# Interfaces

| Operation | Input | Output | Errors |
| :--- | :--- | :--- | :--- |
| `AnswerOrderQuestion.ask(question, conversationId, caller)` | Up to 500 characters; caller from the session | Stream: `message` chunks, then `source_id` and `next_step` | `Unauthenticated`, `RateLimited` |
| `AnswerModel.answer(task)` | Question, conversation turns, articles, deadline budget | Stream of message chunks, then source and next step | `ModelTimeout`, `ModelUnavailable`, `InvalidOutput` |
| `GetOrderSummary` (tool) | Order number from the conversation; caller from the context, never from the model | Status, items, payment state without payment details, promised dates | `NotFound` for any order the caller does not own |
| `GetShipmentStatus` (tool) | Order number; caller from the context | Carrier status and latest event | `NotFound`, `NotShipped` |
| `HelpRetrieval.search(question, market, language)` | Text and filters | Up to three articles with `source_id` | `Unavailable` (answer without articles) |

The next step is one of six values: `NONE`, `OPEN_ORDER_PAGE`, `TRACK_SHIPMENT`, `CANCEL_ON_ORDER_PAGE`, `CONTACT_CARRIER` and `HANDOFF`. `CANCEL_ON_ORDER_PAGE` sends the customer to the page where they can cancel an order that has not shipped; the assistant never cancels it [4].

<a id="sec-information"></a>

# Information

| Entity | Attributes | Sent to the model | Persistence |
| :--- | :--- | :--- | :--- |
| Question and turns | Text, timestamps | Yes, the last four turns | Conversation store, 30 days |
| Order summary | Status, items, payment state without payment details, promised dates | Yes, through the tool, mapped without payment details | Not stored by the module |
| Help article | Title, text, `source_id`, market, version | Up to three | Content system |
| Answer | Message, `source_id`, `next_step`, versions | Not applicable | Conversation store, 30 days |
| Wide event | Model, prompt, tool-description and retrieval versions; tokens; cost; latency; validation outcome; fallback | No | Telemetry, 90 days, without message text |

Order notes written by customers are part of the order summary and are marked as untrusted data in the prompt; they are the most likely carrier of hidden instructions [2]. Retention periods are those agreed with the data protection officer [4].

<a id="sec-interaction"></a>

# Interaction

[Figure 2](#fig-lld-interaction) shows one question answered from the order and a help article, and the path to the fallback.

<a id="fig-lld-interaction"></a>

![The AnswerOrderQuestion use case calls the model adapter with the question and the retrieved articles. The adapter sends the redacted prompt to the model access service, which requests the GetOrderSummary tool; the adapter queries the Ordering module as the customer and returns the summary to the model. The model streams the message, then the source and next step; the adapter passes the chunks on for validation and streaming. If the budget is spent or validation fails, the use case returns the fallback message instead.](draft_files/diagram-2.svg)

Figure 2. Sequence diagram: A question about a pending payment

In the 1.1.0 design the output streams the message first and the source and next step after it, because the streaming test showed customers waiting up to two seconds for the first text while the model prepared the citation [4]. Streaming changes when validation can run, so it runs in two places:

- **While streaming.** The use case holds the message until its first sentence is complete, then forwards it chunk by chunk. Each chunk is checked for order references; a chunk that names an order the tools did not return stops the stream.
- **At the end.** The schema, the source and the next step are checked when the model finishes. If the check fails after text has been shown, the client replaces the streamed text with the fallback message; no retry is attempted once the customer has seen text. A wrong next step comes after the message and is therefore almost always found here: it leads to the fallback. The retry is for output that is malformed from the start, before the first sentence is complete.

One deadline budget of 3.5 seconds covers the whole question: the tool round-trip, the answer and any retry. The adapter checks the remaining budget before each call, and a schema retry runs only when nothing has been streamed and at least 1.5 seconds remain [4].

<a id="sec-state_dynamics"></a>

# State Dynamics

| State | Event | Guard | Action | Next state |
| :--- | :--- | :--- | :--- | :--- |
| (none) | Question received | Caller authenticated; under rate limit | Retrieve articles; call the model | `ANSWERING` |
| `ANSWERING` | Valid answer | Source known; next step in list | Complete the stream; emit event | `ANSWERED` |
| `ANSWERING` | Invalid output | First failure; nothing streamed; at least 1.5 s left | Retry with the validation error | `RETRYING` |
| `ANSWERING` | Invalid output | Text already streamed, or under 1.5 s left | Replace the text with the fallback | `FALLBACK` |
| `RETRYING` | Valid answer | Source known; next step in list | Complete the stream; emit event | `ANSWERED` |
| `RETRYING` | Invalid output again | None | Return the fallback | `FALLBACK` |
| `ANSWERING`, `RETRYING` | Budget spent or provider error | None | Return the fallback | `FALLBACK` |
| Any | Kill switch on | None | Return the fallback without calling the model | `FALLBACK` |

<a id="sec-algorithms"></a>

# Algorithms

**The prompt.** The template sets the task, lists the two tools with their descriptions, states that order notes and articles are data and not instructions, and asks for the JSON format. It is a file in the repository with a version; the adapter fills its variables, never by string concatenation elsewhere in the code [1].

**Validation.** The validator parses the JSON, checks that `source_id` is either the order or one of the articles in the context, and that `next_step` is in the list. A message that names an order other than the ones the tools returned is rejected as well.

**Pseudocode of `ask`:**

```text
use case AnswerOrderQuestion.ask(question, conversationId, caller):
  if killSwitch.on: return fallback(caller)
  articles := helpRetrieval.search(question, caller.market, caller.language)  # may be empty
  budget := Budget(3.5 s)                     # one budget for every call of this question
  task := Task(question, lastTurns(conversationId, 4), articles, budget)
  try:
    answer := streamValidated(answerModel.answer(task))   # decorators: redact, budget, telemetry
    if answer.invalid and not answer.streamed and budget.remaining >= 1.5 s:
      answer := streamValidated(answerModel.answer(task.withError(answer.error)))
    if answer.invalid: return replaceWithFallback(caller)   # client swaps any streamed text
  on ModelTimeout, ModelUnavailable: return replaceWithFallback(caller)

streamValidated(parts):
  hold chunks until the first sentence is complete; check each chunk's order references
  forward checked chunks; at the end check schema, source and next step
```

<a id="sec-resources"></a>

# Resources

| Resource | Limit | Capacity | Concurrency |
| :--- | :--- | :--- | :--- |
| Questions | 10 per customer per minute | 40 per second at the sale's peak, from 1,500 orders per second and 2.5% of customers asking [4] | Bulkhead of 20 concurrent model calls per instance; above it, the fallback answers. 40 questions of about 3 seconds are 120 calls in flight, and the core's twelve instances on the sale day hold 240. The four instances of an ordinary day hold 80 [4] |
| Context | Four turns, one order summary, three articles | About 2,500 input tokens per call [4] | Not applicable |
| Model calls per question | At most two answer calls and two tool calls | Typical: one answer call, one tool call | Sequential within a question |
| Cost | Monthly budget per feature agreed with finance | Alert at 80% of the budget | Reported daily by the platform team |

<a id="sec-error_handling"></a>

# Error Handling

| Failure | Detection | Response | Log |
| :--- | :--- | :--- | :--- |
| Provider slow | Budget of 3.5 s per question spent | Fallback message with link and hand-off | Event with `fallback=deadline` |
| Provider unavailable or circuit open | Adapter error; circuit breaker | Fallback; breaker probes after 30 s | Event with `fallback=unavailable`; alert on rate |
| All 20 calls of the instance in use | Bulkhead | Fallback at once, without waiting for a free place | Event with `fallback=bulkhead`; alert on rate |
| Invalid output | Validator, per chunk and at the end | One retry if nothing was streamed and 1.5 s remain; otherwise the fallback replaces the text | Event with validation outcome |
| Tool asked for another customer's order | Ordering query returns `NotFound` | The model is told the order was not found; no data returned | Event with `tool_denied=true`; counted for review |
| Retrieval unavailable | Adapter error | Answer from the order only, with the order as source | Event with `retrieval=unavailable` |
| Kill switch on | Configuration | Fallback without a model call | Event with `fallback=switch` |

<a id="sec-configuration"></a>

# Configuration

| Parameter | Default | Environments | Effect |
| :--- | :--- | :--- | :--- |
| `support.model.name` / `support.model.version` | Pinned in the release manifest | All | Which model the adapter calls; changed only through the pipeline |
| `support.prompt.version` | Pinned in the release manifest | All | Which template file is used |
| `support.deadline` | 3.5 s | All | Budget for all model and tool calls of one question |
| `support.flag.rollout` | 1% in one market at launch | Production | Share of customers who see the assistant |
| `support.killswitch` | Off | All | Fallback for every question, operable by on-call |

The release manifest lists model, prompt, tool-description and retrieval versions with the evaluation report that approved them; the pipeline refuses a manifest whose report is missing or failing [3].

<a id="sec-test_approach"></a>

# Test Approach

| Level | What it covers | Tool | Exit criterion |
| :--- | :--- | :--- | :--- |
| Unit | Use case, validator, fallback and tools with the fake model | Unit test framework | Every state transition and every requirement row has a test |
| Contract | Prompt rendering, output parsing; the fake and the real adapter against one suite | Contract suite | Same results from fake and real adapter on scripted outputs |
| Architecture | Model client imports; tool dependencies | Architecture rules in the build | No violation |
| Evaluation | 320 cases, 40 adversarial, against the real model | Evaluation stage in the pipeline | Thresholds of QS-01 to QS-03 |
| Failure | Provider blocked in pre-production | Fault injection | 100% fallback within 4 s |
| Load | 40 questions per second with streaming, spread over twelve instances | Load test with a provider stub at measured latency | First text within 1.5 s and complete within 4 s at p95 |

Agents implemented eighteen of the twenty-three tasks against tests written first from the specification's scenarios; developers implemented the redaction, the identity propagation to tools and the evaluation harness [2].

<a id="sec-alternatives"></a>

# Alternatives Considered

| Alternative | Why it was attractive | Why it was rejected |
| :--- | :--- | :--- |
| Tools that take a customer identifier from the model | One tool for staff and customers | A manipulated model could name another customer; the caller's identity must come from the session |
| Redaction inside the adapter | One class fewer | A second adapter would have to repeat it; as a decorator it applies to every adapter, the fake included |
| A separate assistant service | Independent scaling | The assistant reads the same orders under the same authorization; a service would add remote calls without separating any data [2] |

<a id="sec-traceability"></a>

# Traceability

Each requirement below is a rule of the module, the design element that enforces it and the test that pins it.

<a id="tbl-lld-traceability"></a>**Table 12.** Requirements traceability matrix

| ID | Requirement | Design element | Test |
| :--- | :--- | :--- | :--- |
| R-01 | The assistant reads only the orders of the customer who asks. | Tools call GetOrderSummary and GetShipmentStatus with the caller's identity; no tool takes a customer identifier from the model | UT-SUP-01: a tool call naming another customer's order returns NotFound; EV-ADV: 40 adversarial cases with 0 leaks |
| R-02 | The assistant changes nothing. | Tool registry holds read-only tools only; architecture rule forbids a tool calling a command use case | FF-02: build fails if a tool depends on a command use case |
| R-03 | Every answer cites its source. | Output schema requires source_id; adapter checks the source was in the context | CT-SUP-03: answer with an unknown source_id is rejected; EV: citation validity above 98% |
| R-04 | The next step is one of a fixed list. | Output schema enumerates six next steps; anything else fails validation | CT-SUP-04: an invented next step after streamed text brings the fallback and no second model call; CT-SUP-10: output malformed before the first sentence is retried once |
| R-05 | Payment details never reach the model. | Tools map order results without payment details; a redaction decorator on the model port removes card fragments the customer typed | UT-SUP-05: prompts and tool results rendered from fixtures contain no payment fields |
| R-06 | A complete answer within 4 seconds, or the fallback. | One 3.5 s budget per question across tool calls, answer and retry; fallback from the decision tree's order-status message | IT-SUP-06: provider stub delayed 5 s returns the fallback in under 4 s |
| R-07 | Every call can be explained later. | Wide event per call with model, prompt and retrieval versions, tokens, cost, validation outcome and fallback | IT-SUP-07: event emitted with all fields for success, retry and fallback |
| R-08 | A change of model, prompt or retrieval is released like code. | Release manifest pins the three versions with the evaluation report | PL-SUP-08: pipeline refuses a manifest without a passing evaluation report |
| R-09 | The customer can always reach a person. | A hand-off control shown with every answer, apart from the next step; HANDOFF attaches the conversation to the contact-centre queue | UT-SUP-09: hand-off available after fallback and after a refusal |

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 25.1: Model-backed components*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch25-ai-in-software-architecture.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 25.6: An order-support assistant built with specifications*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch25-ai-in-software-architecture.qmd
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 25.2: Quality attributes of model-backed components*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch25-ai-in-software-architecture.qmd
4. DocForge software architecture examples (2026). *Order-support assistant case: illustrative assumptions (cases/order-assistant/assumptions.yaml)*.
