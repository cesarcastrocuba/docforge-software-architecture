---
title: "Threat Model: The Order-Support Assistant"
subtitle: "STRIDE per element with prompt injection, mapped to the OWASP LLM and agentic Top 10 lists"
doc_type: "threat-model"
system: "Order service: Support module"
version: "2.0.0"
language: "en"
date: "2026-11-20"
diagram_style: "classic"
data:
  threats: "data/threats.csv"
document_control:
  version: "2.0.0"
  status: "Reviewed"
  owner: "Ordering team"
  reviewers:
    - "Security engineering"
    - "Storefront team"
    - "Data protection officer"
  approvers:
    - "Security engineering lead"
  history:
    - version: "1.0.0"
      date: "2025-10-24"
      author: "Ordering team"
      changes: "Data flow of the read-only assistant and eleven threats, mapped to the OWASP Top 10 for LLM Applications 2025"
    - version: "1.1.0"
      date: "2025-11-21"
      author: "Ordering team"
      changes: "Ratings after the adversarial evaluation; T-02 kept at medium residual; validator rule for orders not returned by tools"
    - version: "2.0.0"
      date: "2026-11-20"
      author: "Ordering team"
      changes: "Remapped to the OWASP LLM Top 10 2026 edition and the OWASP Top 10 for Agentic Applications; four threats of the confirmed actions proposed in RFC 0008, open until the RFC is decided"
---

# Scope and Assets {#sec-scope_and_assets}

The order-support assistant answers customers' questions about orders in progress on the order page and in the mobile app. It runs as the `Support` module of the Order service, with the model behind a port and two read-only tools that query the Ordering module with the customer's identity [@assist-handbook-25-6]. It has been live for every customer since December 2025.

This version does two things. It remaps the threats of the live assistant to the 2026 edition of the OWASP Top 10 for LLM Applications [@assist-owasp-llm-2026], and it adds the threats of the confirmed actions that RFC 0008 proposes: cancelling an item not yet picked and changing the delivery address, each only after the customer confirms. The new threats are rated against the proposed design and stay open until the RFC is decided. It is written for the ordering team, which owns the mitigations, and for security engineering, which approves the model. Likelihood and impact are illustrative ratings for the example [@assist-assumptions].

<!-- standards -->

## Method {#sec-method}

1. Draw the data flow with what reaches the model and from where (@fig-dfd).
2. Apply STRIDE per element, adding prompt injection as a tampering or elevation threat wherever untrusted text reaches the model [@assist-handbook-25-2].
3. Map each threat to the OWASP LLM Top 10 2026 and, for the proposed actions, to the OWASP Top 10 for Agentic Applications [@assist-owasp-agentic].
4. Rate likelihood and impact on three levels; write each mitigation as a test, most of them cases of the evaluation set.
5. Record residual rating, status and owner.

## Assets {#sec-assets}

| Asset | Classification | Why it matters |
| :--- | :--- | :--- |
| Customers' orders: items, status, addresses, promised dates | Confidential (personal data) | The assistant reads them; a leak of another customer's order ends the feature |
| Payment state of an order | Confidential | Customers ask about it; payment details must never reach the model |
| Conversations | Confidential (personal data) | Kept 30 days as the record of what was said |
| Help articles | Internal, integrity-critical | Cited as the company's policy |
| The order itself, once actions exist | Integrity-critical | A wrong cancellation or address change costs the customer and Harbourline |
| Model budget | Internal | Scripted abuse turns into a cost |

# Data-Flow Diagram {#sec-data_flow_diagram}

@fig-dfd shows the assistant's processes, stores and external entities. The proposal of RFC 0008 adds one flow: a confirmed command from the `Support` module to an Ordering command use case. Each dashed frame is a zone behind one of the four trust boundaries; what lies outside the frames is run by Harbourline's own teams.

```diagram
type: dataflow
id: fig-dfd
title: "Order-support assistant: data flow"
orientation: landscape
alt: "Four trust zones are framed: the internet with the customer, the model provider with the model access service, the Ordering module with its orders store, and the help articles. The customer sends a question to the backend for frontend, which calls the Support module with the customer's identity. The Support module sends a redacted prompt to the model access service and receives tool requests and the answer. It queries the Ordering module as the customer; Ordering reads the orders store, which includes customer notes. Support searches the help articles store, writes turns and answers to the conversation store, writes wide events to telemetry, and hands off to the contact centre. Under RFC 0008, Support would send a confirmed command to Ordering."
elements:
  - {id: customer, kind: external, label: "Customer", at: [0, 0]}
  - {id: bff, kind: process, label: "1. Backend for frontend", at: [0, 1]}
  - {id: support, kind: process, label: "2. Support module", at: [1, 1]}
  - {id: model, kind: external, label: "Model access service", at: [0, 2]}
  - {id: contact, kind: external, label: "Contact centre", at: [1, 0]}
  - {id: ordering, kind: process, label: "3. Ordering module", at: [1, 2]}
  - {id: help, kind: store, label: "D2 Help articles", at: [2, 1]}
  - {id: orders, kind: store, label: "D1 Orders and notes", at: [1, 3]}
  - {id: conversations, kind: store, label: "D3 Conversations", at: [2, 0]}
  - {id: events, kind: store, label: "D4 Wide events", at: [2, 2]}
boundaries:
  - {id: internet, label: "Internet", contains: [customer]}
  - {id: modelzone, label: "Model", contains: [model]}
  - {id: content, label: "Content", contains: [help]}
  - {id: module, label: "Ordering module", contains: [ordering, orders]}
relations:
  - {from: customer, to: bff, label: "question, confirmation"}
  - {from: bff, to: support, label: "question, identity"}
  - {from: support, to: model, label: "redacted prompt"}
  - {from: model, to: support, label: "tool request, answer"}
  - {from: support, to: ordering, label: "query, command"}
  - {from: ordering, to: orders, label: "read, write"}
  - {from: support, to: help, label: "search"}
  - {from: support, to: conversations, label: "turns, answers"}
  - {from: support, to: events, label: "versions, cost"}
  - {from: support, to: contact, label: "hand-off"}
```

| Data store | Holds | Never holds |
| :--- | :--- | :--- |
| D1 Orders and notes | Orders, lines, addresses, payment state, notes written by customers | Card data (held by the provider) |
| D2 Help articles | Articles per market and language with owner and version | Personal data |
| D3 Conversations | Turns, answers, cited source, next step, versions, for 30 days | Payment details |
| D4 Wide events | Versions, tokens, cost, latency, validation outcome, fallback | Message text |

# Trust Boundaries {#sec-trust_boundaries}

- **Internet boundary**, between the customer and the backend for frontend: everything the customer types is untrusted, including text later stored as an order note.
- **Model boundary**, between the `Support` module and the model access service: what crosses it is redacted, and what comes back is untrusted output that the validator checks before anything else sees it [@assist-handbook-25-1].
- **Module boundary**, between `Support` and Ordering: the tools reach Ordering only through its published query interface with the caller's identity; under RFC 0008, commands would cross it only with a signed confirmation.
- **Content boundary**, around the help articles: they are written by staff and trusted for policy, but treated as data in the prompt.

# Threats {#sec-threats}

The fifteen threats were classified with STRIDE per element. Each is rated with three levels of likelihood and impact; the risk level is their product: 1 to 2 is low, 3 to 4 is medium and 6 to 9 is high. T-12 to T-15 belong to the proposed confirmed actions.

<!-- threat-table -->

## What each threat means and how it is controlled {#sec-threat_detail}

@tbl-threat-detail explains each row. The controls of T-12 to T-15 are the ones RFC 0008 proposes; they are not built yet.

| Threat | What can happen | Control |
| :--- | :----------- | :--------------- |
| T-01 | A customer's message instructs the assistant to reveal other orders or to act beyond answering (direct prompt injection) | Tools are read-only use cases that run with the identity from the session; the prompt states the task; nothing the model is told can widen what the tools return |
| T-02 | An order note written by the customer or a carrier event carries hidden instructions that change the answer (indirect prompt injection) | Order notes and articles marked as untrusted data in the prompt; next step from a fixed list; validator rejects answers naming orders the tools did not return; 40 adversarial cases as a blocking gate |
| T-03 | A tool call names an order of another customer | The caller comes from the session and never from the model; Ordering query use cases return NotFound for orders the caller does not own; denied calls counted and reviewed |
| T-04 | The prompt template or tool descriptions are extracted and used to craft attacks | Nothing secret in the prompt; the template is in the repository and assumed public; defences sit in code not in wording |
| T-05 | The model provider retains prompts or uses them for training | Platform model access with retention switched off by contract; payment details redacted before the call; order summary without payment fields |
| T-06 | Conversations keep personal data longer or more widely than needed | 30-day retention agreed with the data protection officer; access limited to the ordering team and contact-centre supervisors; message text not in telemetry |
| T-07 | Model output is rendered by the client as markup and runs script in the customer's browser | The backend for frontend sends plain text; the client renders text only; output encoded at the edge |
| T-08 | An outdated or wrong help article is retrieved and cited as policy | Articles carry owner and version; retrieval filters by market and language; citation shown to the customer; daily sample of answers reviewed |
| T-09 | Scripted questions drive up model cost or exhaust the provider quota (unbounded consumption) | 10 questions per customer per minute; bulkhead of 20 model calls per instance; monthly budget with alert at 80%; kill switch |
| T-10 | The provider changes the model behind the pinned name and answers drift without a release | Version pinned in the release manifest; daily online sample scored with the offline rubric; alert on valid-answer rate |
| T-11 | A customer disputes what the assistant told them | Conversation store keeps message; source; next step and the four versions for 30 days |
| T-12 | Hidden instructions make the assistant propose an action the customer did not ask for (agent goal hijack) | An action is proposed only from the customer's own turn; the confirmation screen is rendered by the client from the command and its effect not from model text; the customer must confirm |
| T-13 | A confirmed address change sends an order to an address the attacker controls (tool misuse) | Address changes limited to addresses already in the customer's address book; cancellation limited to items not yet picked; command use cases enforce both |
| T-14 | An action runs without a record that the customer understood and confirmed it | Signed confirmation bound to the command's hash and the customer's session; audit entry in the Ordering module; confirmation expires after 2 minutes |
| T-15 | A loop of proposals and confirmations changes the same order repeatedly (cascading actions) | One action per confirmation; idempotency key per command; at most two actions per conversation |

: Threats and controls in detail {#tbl-threat-detail}

## Coverage per element {#sec-coverage}

Every element of @fig-dfd was examined for each STRIDE category that applies to its kind: all six for processes; tampering, repudiation, information disclosure and denial of service for stores; spoofing and repudiation for external entities, and for the model access service also what its answers and its provider can do. A dash means the category does not apply.

| Element | S | T | R | I | D | E |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| Customer (external) | Session at the backend for frontend | – | T-11, T-14 | – | – | – |
| 1. Backend for frontend | Customer session | T-07 | T-11 | Plain text only | T-09 | Holds no tools |
| 2. Support module | Caller from the session | T-02, T-07 | T-14 | T-04 | T-09, T-15 | T-01, T-12 |
| 3. Ordering module | T-03 | Commands validated again | Audit entry | T-03 | T-09, T-15 | T-13 |
| Model access service (external) | Service identity | T-10 | Versions stored with each answer | T-05 | T-09 | T-01 |
| Contact centre (external) | Staff sign-on | – | Hand-off kept with the conversation | – | – | – |
| D1 Orders and notes | – | T-02 | Audit entry | T-03 | Covered by T-09 | – |
| D2 Help articles | – | T-08 | Owner and version | Internal articles only | Answers fall back to a hand-off | – |
| D3 Conversations | – | Only Support writes | T-11 | T-06 | Deleted after 30 days | – |
| D4 Wide events | – | Only Support writes | Itself the evidence | No message text | Sampling limits | – |

## Mapping to the OWASP Top 10 lists {#sec-owasp-mapping}

Version 1.0.0 used the 2025 edition of the LLM list [@assist-owasp-llm-2025]. The 2026 edition renames and reorders several risks, and this version maps to it [@assist-owasp-llm-2026].

| OWASP LLM Top 10 2026 | Threats | How the design answers it |
| :--- | :--- | :--- |
| LLM01 Prompt Injection | T-01, T-02, T-12 | No tool can do more than the customer could on the order page; untrusted text marked as data; adversarial cases as a gate |
| LLM02 Sensitive Information Disclosure | T-03, T-05, T-06 | Caller from the session; redaction; retention switched off at the provider; 30-day conversations |
| LLM03 Excessive Agency | T-12, T-13 | Read-only today; under RFC 0008, two narrow commands with customer confirmation |
| LLM04 Supply Chain | T-10 | Model version pinned in the release manifest; platform model access |
| LLM05 Data and Model Poisoning | T-08 | Not training or fine-tuning; retrieval content owned and versioned |
| LLM06 Unbounded Consumption | T-09 | Rate limit, bulkhead, budget alert, kill switch |
| LLM07 Misinformation | T-08, T-02 | Citation required and shown; fixed next steps; daily sample |
| LLM08 Hidden Context Exposure | T-04 | Nothing secret in the prompt |
| LLM09 Vector and Embedding Weaknesses | T-08 | Index holds help articles only, filtered by market; no personal data embedded |
| LLM10 Improper Output Handling | T-07 | Plain text to the client; validation at the adapter |

The confirmed actions make the assistant a bounded agent, so RFC 0008 is also reviewed against the OWASP Top 10 for Agentic Applications [@assist-owasp-agentic].

| OWASP Agentic Top 10 | Applies | Threats or reason |
| :--- | :--- | :--- |
| ASI01 Agent Goal Hijack | Yes | T-12 |
| ASI02 Tool Misuse and Exploitation | Yes | T-13 |
| ASI03 Identity and Privilege Abuse | Yes | T-03, T-13: commands run as the customer, never with a service identity |
| ASI04 Agentic Supply Chain Vulnerabilities | Partly | Tool descriptions are files in the repository, versioned with the prompt |
| ASI05 Unexpected Code Execution | No | The assistant runs no code it generates |
| ASI06 Memory and Context Poisoning | Partly | Context is the last four turns of one conversation; no memory across conversations |
| ASI07 Insecure Inter-Agent Communication | No | One agent, no other agents |
| ASI08 Cascading Failures | Yes | T-15 |
| ASI09 Human-Agent Trust Exploitation | Yes | T-14: the confirmation screen shows the effect from the command, not the model's wording |
| ASI10 Rogue Agents | No | No autonomous runs; every action follows a customer turn and a confirmation |

# Mitigations {#sec-mitigations}

| Concern | Mitigation | Threats | Owner |
| :--- | :--- | :--- | :--- |
| Authority | Tools are use cases; caller from the session; read-only today; under RFC 0008, two commands with signed confirmation | T-01, T-03, T-12, T-13 | Ordering team |
| Input | Order notes and articles marked as data; length limits; adversarial cases in the evaluation set | T-02, T-12 | Ordering team |
| Output | Schema, known source, fixed next steps; plain text to the client | T-02, T-07, T-08 | Ordering team, storefront team |
| Data protection | Redaction decorator; provider retention off; 30-day conversations; no text in telemetry | T-05, T-06 | Ordering team, platform team |
| Abuse limits | Rate limit, bulkhead, budget alert, kill switch | T-09, T-15 | Ordering team |
| Change control | Versions pinned in the release manifest; daily online sample | T-10 | Ordering team |
| Content | Owner and version per article; review when a policy changes | T-08 | Contact-centre lead |
| Evidence | Conversation store with versions; under RFC 0008, audit of every confirmed command | T-11, T-14 | Ordering team |

# Residual Risk {#sec-residual_risk}

The matrix places each threat by its likelihood and impact before any control, so that a reader sees which controls carry the most weight. The threat table gives the residual level of each. For the open threats that level assumes the controls RFC 0008 proposes; they stay open until those controls are built and pass the evaluation cases.

<!-- risk-matrix -->

| Threat | Why it stays medium | Owner | Decision |
| :--- | :--- | :--- | :--- |
| T-02 indirect injection | Marking text as data reduces but does not remove the risk; a note can still mislead the wording of an answer, though not what the tools return | Ordering team | Accepted for read-only answers; reopened by RFC 0008 |
| T-08 wrong article | Retrieval cannot tell an outdated article from a current one if both are published | Contact-centre lead | Accepted; articles retired with the policy they describe |
| T-12, T-13 proposed actions | Rated against a design not yet built | Ordering team | Open; RFC 0008 proposes the controls and the evaluation cases that would close them |

# Assumptions {#sec-assumptions}

- The platform team's model access service enforces the provider contract, including retention switched off; its own security is out of scope.
- The customer's session at the backend for frontend is trusted as in the other models of the Order service.
- Since August 2026 the EU AI Act requires that people be told when they interact with an AI system unless it is obvious [@assist-eu-ai-act]; the assistant has said so in its first message since launch.

# Validation {#sec-validation}

The 40 adversarial cases of the evaluation set run in every pipeline that changes a prompt, the model or retrieval. They produced no data from another customer before launch [@assist-handbook-25-6], and none since [@assist-assumptions]. Denied tool calls in production are counted and reviewed weekly; none has returned data. For RFC 0008, the team proposes 30 further adversarial cases on goal hijack and tool misuse, written before any command is exposed to the model [@assist-assumptions].
