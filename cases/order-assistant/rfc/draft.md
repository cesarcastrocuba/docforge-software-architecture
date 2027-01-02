# Confirmed Actions for the Order-Support Assistant
<a id="sec-summary"></a>

# Summary

Three months after launch, in February 2026, the order-support assistant was answering about 60 percent of order questions without a hand-off [1]. It still cannot do what many customers ask next: cancel an item that has not shipped, or send the order to another address. This RFC proposes two actions the assistant may prepare and the customer must confirm: cancelling an item not yet picked, and changing the delivery address to one already in the customer's address book. The model proposes; a command use case of the Ordering module decides; the customer confirms on a screen the client renders from the command, not from the model's words.

Neither action exists today, in the assistant or anywhere else. An order can only be cancelled as a whole, and its lines and address are fixed once it is accepted. The larger part of this proposal is therefore a change to the `Order` aggregate, and customers get it on the order page first.

Decision record 0006 recorded this option in October 2025 as a later step, to be reopened only with confirmation by the customer for every action. This RFC is that step. It changes the assistant from a reader into a bounded agent, so it is reviewed against the OWASP Top 10 for Agentic Applications as well as the LLM list [2] [3].

This document follows [IETF RFC structure](https://www.ietf.org/standards/rfcs/), [PEP 1 proposal lifecycle](https://peps.python.org/pep-0001/), [RFC 2119](https://www.rfc-editor.org/rfc/rfc2119) and [RFC 8174](https://www.rfc-editor.org/rfc/rfc8174). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-motivation"></a>

# Motivation

- **The last step goes to a person.** Cancelling one item and changing the address are about a quarter of the hand-offs that remain [4].
- **The person has no good answer either.** Agents cancel the whole order and place it again. The customer may lose a promotion or an item that has sold out in the meantime, and pays twice until the refund arrives.
- **The order model allows it now.** When the aggregate was designed, "order lines cannot change after acceptance" kept the first release small [5]. Two years later the rule costs more than it saves.
- **The evidence exists.** Twelve months of evaluation runs and production samples show how often the model misreads a request: in the last quarter, the intent was wrong in 1.6 percent of sampled conversations about cancellation [4].

Goals: the two actions completed in the conversation, each with the customer's explicit confirmation; no action the customer did not ask for; no action the order page would refuse. Non-goals: refunds at a person's discretion, returns, payment changes, new addresses, actions without a customer present. The refund of a cancelled item is not discretionary: it follows from the command, as it does today for a whole order.

<a id="sec-proposal"></a>

# Proposal and Detailed Design

[Figure 1](#fig-design) shows the design. The assistant gains two proposal tools, `ProposeItemCancellation` and `ProposeAddressChange`. They do not change anything: each validates the request through the Ordering module's command in dry-run mode and returns a proposal with its effect. The `Support` module signs the proposal and sends it to the client, which renders the confirmation screen from its fields. Only the customer's confirmation, carried back with the signature to a confirmation endpoint separate from the chat, makes the `Support` module call the real command [6]. No chat turn can carry a confirmation.

<a id="fig-design"></a>

![The model requests a proposal tool in the Support module. The proposal tool calls the Ordering module's command in dry-run mode with the customer's identity and returns the effect. The confirmation service signs the proposal and sends it to the client, which renders the confirmation screen from the proposal's fields. When the customer confirms, the confirmation service verifies the signature, the session and the expiry, and calls the command use case, which applies the change and writes the audit entry.](draft_files/diagram-1.svg)

Figure 1. Component diagram: Confirmed actions through command use cases

<a id="sec-order_change"></a>

## The change to the order

Two new command use cases, `CancelOrderLine` and `ChangeDeliveryAddress`, join `CancelOrder` in the Ordering module. The Order API offers them as two new operations in a minor version. Three points of the model need a decision.

<a id="tbl-aggregate"></a>**Table 1.** What changes in the Order aggregate

| Today | Proposed | Why |
| :--- | :--- | :--- |
| Order lines cannot change after acceptance | Lines cannot be added or increased after acceptance. A line of a confirmed order can be cancelled once, before it is picked. It stays in the order, marked with the time | The record of what was ordered and priced is kept; no new price or stock check is needed |
| Authorizations sum to the order total before confirmation | Unchanged. The order total stays as accepted, and a second amount, the total due, is the order total less the cancelled lines | A line is cancelled only after confirmation. The saga has asked for the capture by then, so the difference is refunded with `RefundPayment`; at a peak, when captures wait, Payment sends the capture first |
| The delivery address is fixed with the order | It can be replaced by another address of the same customer in the same market until the parcel goes to the carrier | A new market would change tax, currency and carrier |

The amount refunded for a line is what the customer paid for it, after its share of any discount. In an order paid with a gift card and a card, it goes back to the card first, up to what the card paid, and the rest to the gift card, as ORDER-EVENTS-v1 has it. If the rest of the order no longer reaches the threshold of a promotion, the customer keeps the discount. The pricing team prefers this to recalculating an accepted order [4].

Ordering does not know whether an item is being picked at this moment; Fulfilment does. [Figure 2](#fig-line-cancel) shows that Ordering asks for a hold before it cancels anything. The answer normally takes seconds, and the customer sees "requested" until it arrives.

<a id="fig-line-cancel"></a>

![After the customer confirms, the Support module calls CancelOrderLine in the Ordering module, which records the request and answers that it is requested. Ordering asks Fulfilment to hold the line. If picking has not started, Fulfilment answers that the line is held; Ordering marks the line cancelled, publishes OrderLineCancelled and sends RefundPayment to the Payments service. If picking had started, Fulfilment would answer so and Ordering would close the request without a change.](draft_files/diagram-2.svg)

Figure 2. Sequence diagram: Cancelling one item of a confirmed order

The change of address follows the same steps with a hold on the parcel. Two events are new, `OrderLineCancelled` and `OrderAddressChanged`. Consumers that do not know them can ignore them, except Fulfilment and Loyalty, whose teams have to act on them before the first customer uses the feature.

<a id="sec-actions"></a>

## The two actions

| Action | Allowed when | Effect shown to the customer | Refused when |
| :--- | :--- | :--- | :--- |
| Cancel an item | The item is not yet picked; the order is not shipped | Item, quantity, amount to be refunded, and to which of the order's payment methods | Item picked or shipped; last item of the order (the whole order goes through the order page) |
| Change the delivery address | The order is not yet handed to the carrier; the new address is in the customer's address book and in the same market | Old and new address, new promised date | Order already handed to the carrier; address not in the address book or in another market |

New addresses are not offered: adding one to the address book stays in the customer's account, where it is checked as today [4]. These limits are enforced by the command use cases, not by the prompt.

<a id="sec-confirmation_design"></a>

## Confirmation

- The confirmation screen is rendered by the client from the proposal's structured fields. The model's message can introduce it but never replaces it, so wording cannot hide the effect (threat T-14).
- The signed proposal is bound to the customer's session, the command and its parameters by a hash, and expires after two minutes. A confirmation that does not match is refused.
- One proposal, one execution: the command carries an idempotency key from the proposal (threat T-15).
- A conversation completes at most two actions; a third request is handed to a person.

<a id="sec-evaluation"></a>

## Evaluation before exposure

Thirty adversarial cases are added before the tools are exposed: instructions in order notes asking to cancel or redirect, requests that mix two customers' orders, and messages that try to confirm on the customer's behalf. The release gate is zero proposals the customer did not ask for and zero executions without confirmation, on top of the existing gates [4].

<a id="sec-alternatives_considered"></a>

# Alternatives Considered

| Alternative | Why it was attractive | Why it is not proposed |
| :--- | :--- | :--- |
| The model calls the command directly after asking "shall I?" in text | Simplest; one tool per action | The confirmation would be the model's reading of a text answer; an injected note could produce both the question and the "yes" (agent goal hijack) [2] |
| A deep link to the order page with the change pre-filled | No new authority for the assistant | Half of the remaining hand-offs come from the app, where the deep link opens a web page [4]; kept as the fallback, and as the answer if this RFC is rejected |
| Cancel the whole order and place it again without the item | No change to the aggregate | It is what agents do today; the customer can lose stock and promotions, and the payment is taken twice for some days |
| Wider actions, including refunds and new addresses | More contacts resolved | Refunds stay with people; new addresses are the main fraud path for redirected parcels [4] |

<a id="sec-drawbacks_and_risks"></a>

# Drawbacks and Risks

- The assistant becomes an agent, and every OWASP agentic risk that applies must be designed out; threat model 2.0.0, issued on 20 November 2026 for this review, lists four new threats, open until this RFC is decided.
- An invariant that five consumers rely on becomes weaker. The ordering team has to find every place that assumes the lines of a confirmed order are final, starting with invoices, loyalty points and the returns process.
- Each command has a dry run that must stay in step with the real execution, or proposals promise effects the command then refuses. Both run the same checks in the same code; the dry run stops before it writes.
- The order can change between proposal and confirmation, for example when an item is picked. The command validates again at execution and Fulfilment has the last word; if it is too late, the customer is told so and nothing changes.
- The storefront team must build and test a confirmation screen in two clients.
- Customers may confirm without reading. The screen shows the effect in the same form as the order page. An address can be changed back until the parcel leaves. A cancelled item cannot be restored, only ordered again, and the screen says so before the customer confirms.

<a id="sec-migration_and_rollout"></a>

# Migration and Rollout

1. The two commands on the order page, without the assistant, for two weeks. This tests the new rules of the order and the hold in the warehouse, and helps customers whatever is decided about the assistant.
2. Dry-run tools only: proposals logged, not shown, for two weeks; compare them with what the same customers then did on the order page or with an agent.
3. Staff accounts in one market.
4. Behind the feature flag: one percent of customers in one market, then all markets over four weeks, with the evaluation set before each step, as at launch [1].

Kill switch: the proposal tools are removed from the registry by configuration; the assistant returns to read-only answers.

<a id="sec-security_and_privacy"></a>

# Security and Privacy

Commands run with the customer's identity, never a service identity, and only through the command use cases the order page calls (OWASP agentic ASI03). Proposals and confirmations are kept with the conversation for 30 days and in the Ordering audit log for its retention period. The EU AI Act's transparency duty is already met: the assistant says it is automated in its first message [7]. The data protection officer is consulted because the assistant would now change personal data (the delivery address).

<a id="sec-open_questions"></a>

# Open Questions

1. Should cancelling the last item be allowed, cancelling the whole order? The draft says no. The review was extended to mid-January so that the contact centre can comment after the sale.
2. Should a customer be able to reduce the quantity of a line, or only cancel it? The draft allows only the whole line, because warehouses pick lines.
3. Who reviews the dry-run comparison in step 2, and what discrepancy rate stops the rollout?

<a id="sec-decision_record"></a>

# Decision Record

If accepted, the decision is recorded as decision record 0009, superseding the autonomy part of 0006. The change to the aggregate gets a record of its own, because it stands even if the assistant part is rejected.

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 25.6: An order-support assistant built with specifications*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch25-ai-in-software-architecture.qmd
2. OWASP GenAI Security Project (2025). *OWASP Top 10 for Agentic Applications for 2026*. https://genai.owasp.org/resource/owasp-top-10-for-agentic-applications-for-2026/
3. OWASP GenAI Security Project (2026). *OWASP Top 10 for LLM Applications, 2026 edition*. https://genai.owasp.org/llm-top-10/
4. DocForge software architecture examples (2026). *Order-support assistant case: illustrative assumptions (cases/order-assistant/assumptions.yaml)*.
5. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 9.7: Modeling the Order aggregate*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch09-tactical-domain-modeling.qmd
6. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 25.1: Model-backed components*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch25-ai-in-software-architecture.qmd
7. European Union (2026). *Regulation (EU) 2024/1689 (Artificial Intelligence Act), Article 50, as amended by Regulation (EU) 2026/1744*. https://eur-lex.europa.eu/eli/reg/2024/1689/oj
