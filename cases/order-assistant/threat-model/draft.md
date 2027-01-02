# Threat Model: The Order-Support Assistant

*STRIDE per element with prompt injection, mapped to the OWASP LLM and agentic Top 10 lists*

2026-11-20
<a id="sec-scope_and_assets"></a>

# Scope and Assets

The order-support assistant answers customers' questions about orders in progress on the order page and in the mobile app. It runs as the `Support` module of the Order service, with the model behind a port and two read-only tools that query the Ordering module with the customer's identity [1]. It has been live for every customer since December 2025.

This version does two things. It remaps the threats of the live assistant to the 2026 edition of the OWASP Top 10 for LLM Applications [2], and it adds the threats of the confirmed actions that RFC 0008 proposes: cancelling an item not yet picked and changing the delivery address, each only after the customer confirms. The new threats are rated against the proposed design and stay open until the RFC is decided. It is written for the ordering team, which owns the mitigations, and for security engineering, which approves the model. Likelihood and impact are illustrative ratings for the example [3].

This document follows [STRIDE per element](https://learn.microsoft.com/en-us/azure/security/develop/threat-modeling-tool-threats) and [OWASP Threat Modeling Process](https://owasp.org/www-community/Threat_Modeling_Process). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-method"></a>

## Method

1. Draw the data flow with what reaches the model and from where ([Figure 1](#fig-dfd)).
2. Apply STRIDE per element, adding prompt injection as a tampering or elevation threat wherever untrusted text reaches the model [4].
3. Map each threat to the OWASP LLM Top 10 2026 and, for the proposed actions, to the OWASP Top 10 for Agentic Applications [5].
4. Rate likelihood and impact on three levels; write each mitigation as a test, most of them cases of the evaluation set.
5. Record residual rating, status and owner.

<a id="sec-assets"></a>

## Assets

| Asset | Classification | Why it matters |
| :--- | :--- | :--- |
| Customers' orders: items, status, addresses, promised dates | Confidential (personal data) | The assistant reads them; a leak of another customer's order ends the feature |
| Payment state of an order | Confidential | Customers ask about it; payment details must never reach the model |
| Conversations | Confidential (personal data) | Kept 30 days as the record of what was said |
| Help articles | Internal, integrity-critical | Cited as the company's policy |
| The order itself, once actions exist | Integrity-critical | A wrong cancellation or address change costs the customer and Harbourline |
| Model budget | Internal | Scripted abuse turns into a cost |

<a id="sec-data_flow_diagram"></a>

# Data-Flow Diagram

[Figure 1](#fig-dfd) shows the assistant's processes, stores and external entities. The proposal of RFC 0008 adds one flow: a confirmed command from the `Support` module to an Ordering command use case. Each dashed frame is a zone behind one of the four trust boundaries; what lies outside the frames is run by Harbourline's own teams.

<a id="fig-dfd"></a>

![Four trust zones are framed: the internet with the customer, the model provider with the model access service, the Ordering module with its orders store, and the help articles. The customer sends a question to the backend for frontend, which calls the Support module with the customer's identity. The Support module sends a redacted prompt to the model access service and receives tool requests and the answer. It queries the Ordering module as the customer; Ordering reads the orders store, which includes customer notes. Support searches the help articles store, writes turns and answers to the conversation store, writes wide events to telemetry, and hands off to the contact centre. Under RFC 0008, Support would send a confirmed command to Ordering.](draft_files/diagram-1.svg)

Figure 1. Data flow diagram: Order-support assistant: data flow

| Data store | Holds | Never holds |
| :--- | :--- | :--- |
| D1 Orders and notes | Orders, lines, addresses, payment state, notes written by customers | Card data (held by the provider) |
| D2 Help articles | Articles per market and language with owner and version | Personal data |
| D3 Conversations | Turns, answers, cited source, next step, versions, for 30 days | Payment details |
| D4 Wide events | Versions, tokens, cost, latency, validation outcome, fallback | Message text |

<a id="sec-trust_boundaries"></a>

# Trust Boundaries

- **Internet boundary**, between the customer and the backend for frontend: everything the customer types is untrusted, including text later stored as an order note.
- **Model boundary**, between the `Support` module and the model access service: what crosses it is redacted, and what comes back is untrusted output that the validator checks before anything else sees it [6].
- **Module boundary**, between `Support` and Ordering: the tools reach Ordering only through its published query interface with the caller's identity; under RFC 0008, commands would cross it only with a signed confirmation.
- **Content boundary**, around the help articles: they are written by staff and trusted for policy, but treated as data in the prompt.

<a id="sec-threats"></a>

# Threats

The fifteen threats were classified with STRIDE per element. Each is rated with three levels of likelihood and impact; the risk level is their product: 1 to 2 is low, 3 to 4 is medium and 6 to 9 is high. T-12 to T-15 belong to the proposed confirmed actions.

<a id="tbl-threats"></a>**Table 3.** Threats and computed risk

| ID | Element | STRIDE | Threat | Likelihood | Impact | Risk | Mitigation | Status | Residual |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| T-01 | 2. Support module | E | Direct prompt injection | High | Medium | High | Read-only tools | Mitigated | Low |
| T-02 | 2. Support module | T | Indirect prompt injection | High | Medium | High | Marked data; validator | Mitigated | Medium |
| T-03 | 3. Ordering module | I | Order of another customer | Medium | High | High | Caller from the session only | Mitigated | Low |
| T-12 | 2. Support module | E | Agent goal hijack | Medium | High | High | Customer confirms | Open | Medium |
| T-13 | 3. Ordering module | E | Parcel redirected | Medium | High | High | Address book only | Open | Medium |
| T-04 | 2. Support module | I | Prompt extracted | High | Low | Medium | Nothing secret in it | Accepted | Low |
| T-05 | Model access service | I | Provider keeps prompts | Low | High | Medium | Retention off; redaction | Mitigated | Low |
| T-06 | D3 Conversations | I | Conversations kept too long | Medium | Medium | Medium | 30 days; limited access | Mitigated | Low |
| T-07 | 2. Support module | T | Output runs as script | Low | High | Medium | Plain text only | Mitigated | Low |
| T-08 | D2 Help articles | T | Wrong article cited | Medium | Medium | Medium | Owner and version; daily sample | Mitigated | Medium |
| T-09 | 2. Support module | D | Unbounded consumption | Medium | Medium | Medium | Limits; kill switch | Mitigated | Low |
| T-14 | 2. Support module | R | Action without a record | Medium | Medium | Medium | Signed record | Open | Low |
| T-10 | Model access service | T | Model changes silently | Low | Medium | Low | Pinned version | Mitigated | Low |
| T-11 | D3 Conversations | R | Answer disputed | Medium | Low | Low | Answers and versions stored | Mitigated | Low |
| T-15 | 2. Support module | D | Cascading actions | Low | Medium | Low | Idempotency key | Open | Low |

<a id="sec-threat_detail"></a>

## What each threat means and how it is controlled

[Table 4](#tbl-threat-detail) explains each row. The controls of T-12 to T-15 are the ones RFC 0008 proposes; they are not built yet.

<a id="tbl-threat-detail"></a>**Table 4.** Threats and controls in detail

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

<a id="sec-coverage"></a>

## Coverage per element

Every element of [Figure 1](#fig-dfd) was examined for each STRIDE category that applies to its kind: all six for processes; tampering, repudiation, information disclosure and denial of service for stores; spoofing and repudiation for external entities, and for the model access service also what its answers and its provider can do. A dash means the category does not apply.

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

<a id="sec-owasp-mapping"></a>

## Mapping to the OWASP Top 10 lists

Version 1.0.0 used the 2025 edition of the LLM list [7]. The 2026 edition renames and reorders several risks, and this version maps to it [2].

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

The confirmed actions make the assistant a bounded agent, so RFC 0008 is also reviewed against the OWASP Top 10 for Agentic Applications [5].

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

<a id="sec-mitigations"></a>

# Mitigations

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

<a id="sec-residual_risk"></a>

# Residual Risk

The matrix places each threat by its likelihood and impact before any control, so that a reader sees which controls carry the most weight. The threat table gives the residual level of each. For the open threats that level assumes the controls RFC 0008 proposes; they stay open until those controls are built and pass the evaluation cases.

<a id="tbl-risk-matrix"></a>**Table 9.** Likelihood x impact matrix

| Likelihood \ Impact | Low | Medium | High |
| :--- | :--- | :--- | :--- |
| High | T-04 | T-01, T-02 | — |
| Medium | T-11 | T-06, T-08, T-09, T-14 | T-03, T-12, T-13 |
| Low | — | T-10, T-15 | T-05, T-07 |

| Threat | Why it stays medium | Owner | Decision |
| :--- | :--- | :--- | :--- |
| T-02 indirect injection | Marking text as data reduces but does not remove the risk; a note can still mislead the wording of an answer, though not what the tools return | Ordering team | Accepted for read-only answers; reopened by RFC 0008 |
| T-08 wrong article | Retrieval cannot tell an outdated article from a current one if both are published | Contact-centre lead | Accepted; articles retired with the policy they describe |
| T-12, T-13 proposed actions | Rated against a design not yet built | Ordering team | Open; RFC 0008 proposes the controls and the evaluation cases that would close them |

<a id="sec-assumptions"></a>

# Assumptions

- The platform team's model access service enforces the provider contract, including retention switched off; its own security is out of scope.
- The customer's session at the backend for frontend is trusted as in the other models of the Order service.
- Since August 2026 the EU AI Act requires that people be told when they interact with an AI system unless it is obvious [8]; the assistant has said so in its first message since launch.

<a id="sec-validation"></a>

# Validation

The 40 adversarial cases of the evaluation set run in every pipeline that changes a prompt, the model or retrieval. They produced no data from another customer before launch [1], and none since [3]. Denied tool calls in production are counted and reviewed weekly; none has returned data. For RFC 0008, the team proposes 30 further adversarial cases on goal hijack and tool misuse, written before any command is exposed to the model [3].

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 25.6: An order-support assistant built with specifications*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch25-ai-in-software-architecture.qmd
2. OWASP GenAI Security Project (2026). *OWASP Top 10 for LLM Applications, 2026 edition*. https://genai.owasp.org/llm-top-10/
3. DocForge software architecture examples (2026). *Order-support assistant case: illustrative assumptions (cases/order-assistant/assumptions.yaml)*.
4. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 25.2: Quality attributes of model-backed components*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch25-ai-in-software-architecture.qmd
5. OWASP GenAI Security Project (2025). *OWASP Top 10 for Agentic Applications for 2026*. https://genai.owasp.org/resource/owasp-top-10-for-agentic-applications-for-2026/
6. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 25.1: Model-backed components*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch25-ai-in-software-architecture.qmd
7. OWASP GenAI Security Project (2024). *OWASP Top 10 for LLM Applications 2025*. https://genai.owasp.org/llm-top-10/
8. European Union (2026). *Regulation (EU) 2024/1689 (Artificial Intelligence Act), Article 50, as amended by Regulation (EU) 2026/1744*. https://eur-lex.europa.eu/eli/reg/2024/1689/oj
