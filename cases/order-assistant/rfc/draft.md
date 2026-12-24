---
title: "Confirmed Actions for the Order-Support Assistant"
doc_type: rfc
rfc_id: 8
status: "review"
authors:
  - "Ordering team"
reviewers:
  - "Ordering team's software architect"
  - "Security engineering"
  - "Contact-centre lead"
  - "Storefront team lead"
created: "2026-11-16"
review_until: "2027-01-15"
language: en
---

# Summary {#sec-summary}

Three months after launch, in February 2026, the order-support assistant was answering about 60 percent of order questions without a hand-off [@assist-handbook-25-6]. It still cannot do what many customers ask next: cancel an item that has not shipped, or send the order to another address. This RFC proposes two actions the assistant may prepare and the customer must confirm: cancelling an item not yet picked, and changing the delivery address to one already in the customer's address book. The model proposes; a command use case of the Ordering module decides; the customer confirms on a screen the client renders from the command, not from the model's words.

Neither action exists today, in the assistant or anywhere else. An order can only be cancelled as a whole, and its lines and address are fixed once it is accepted. The larger part of this proposal is therefore a change to the `Order` aggregate, and customers get it on the order page first.

Decision record 0006 recorded this option in October 2025 as a later step, to be reopened only with confirmation by the customer for every action. This RFC is that step. It changes the assistant from a reader into a bounded agent, so it is reviewed against the OWASP Top 10 for Agentic Applications as well as the LLM list [@assist-owasp-agentic] [@assist-owasp-llm-2026].

<!-- standards -->

# Motivation {#sec-motivation}

- **The last step goes to a person.** Cancelling one item and changing the address are about a quarter of the hand-offs that remain [@assist-assumptions].
- **The person has no good answer either.** Agents cancel the whole order and place it again. The customer may lose a promotion or an item that has sold out in the meantime, and pays twice until the refund arrives.
- **The order model allows it now.** When the aggregate was designed, "order lines cannot change after acceptance" kept the first release small [@order-handbook-9-7]. Two years later the rule costs more than it saves.
- **The evidence exists.** Twelve months of evaluation runs and production samples show how often the model misreads a request: in the last quarter, the intent was wrong in 1.6 percent of sampled conversations about cancellation [@assist-assumptions].

Goals: the two actions completed in the conversation, each with the customer's explicit confirmation; no action the customer did not ask for; no action the order page would refuse. Non-goals: refunds at a person's discretion, returns, payment changes, new addresses, actions without a customer present. The refund of a cancelled item is not discretionary: it follows from the command, as it does today for a whole order.

# Proposal and Detailed Design {#sec-proposal}

@fig-design shows the design. The assistant gains two proposal tools, `ProposeItemCancellation` and `ProposeAddressChange`. They do not change anything: each validates the request through the Ordering module's command in dry-run mode and returns a proposal with its effect. The `Support` module signs the proposal and sends it to the client, which renders the confirmation screen from its fields. Only the customer's confirmation, carried back with the signature to a confirmation endpoint separate from the chat, makes the `Support` module call the real command [@assist-handbook-25-1]. No chat turn can carry a confirmation.

```diagram
type: c4-component
id: fig-design
title: "Confirmed actions through command use cases"
orientation: landscape
legend: auto
alt: "The model requests a proposal tool in the Support module. The proposal tool calls the Ordering module's command in dry-run mode with the customer's identity and returns the effect. The confirmation service signs the proposal and sends it to the client, which renders the confirmation screen from the proposal's fields. When the customer confirms, the confirmation service verifies the signature, the session and the expiry, and calls the command use case, which applies the change and writes the audit entry."
boundaries:
  - {id: support, label: "Support module", kind: container, contains: [tools, confirm]}
  - {id: ordering, label: "Ordering module", kind: container, contains: [command, audit]}
elements:
  - {id: client, kind: component, external: true, label: "Order page and app", technology: "Storefront", description: "Renders the proposal's fields", at: [0, 0]}
  - {id: tools, kind: component, label: "Proposal tools", technology: "Dry-run only", description: "Cancel item, change address", at: [0, 1]}
  - {id: confirm, kind: component, label: "Confirmation service", technology: "Signed, 2-minute expiry", description: "Bound to session and command hash", at: [1, 1]}
  - {id: command, kind: component, label: "Command use cases", technology: "New, with dry run", description: "Invariants and authorization", at: [0, 2]}
  - {id: audit, kind: component, label: "Audit entry", technology: "Existing", description: "Who confirmed what", at: [1, 2]}
relations:
  - {from: tools, to: command, label: "Dry run as customer"}
  - {from: tools, to: confirm, label: "Proposal"}
  - {from: confirm, to: client, label: "Proposal to confirm"}
  - {from: client, to: confirm, label: "Confirmation"}
  - {from: confirm, to: command, label: "Execute once"}
  - {from: command, to: audit, label: "Record"}
```

## The change to the order {#sec-order_change}

Two new command use cases, `CancelOrderLine` and `ChangeDeliveryAddress`, join `CancelOrder` in the Ordering module. The Order API offers them as two new operations in a minor version. Three points of the model need a decision.

| Today | Proposed | Why |
| :--- | :--- | :--- |
| Order lines cannot change after acceptance | Lines cannot be added or increased after acceptance. A line of a confirmed order can be cancelled once, before it is picked. It stays in the order, marked with the time | The record of what was ordered and priced is kept; no new price or stock check is needed |
| Authorizations sum to the order total before confirmation | Unchanged. The order total stays as accepted, and a second amount, the total due, is the order total less the cancelled lines | A line is cancelled only after confirmation. The saga has asked for the capture by then, so the difference is refunded with `RefundPayment`; at a peak, when captures wait, Payment sends the capture first |
| The delivery address is fixed with the order | It can be replaced by another address of the same customer in the same market until the parcel goes to the carrier | A new market would change tax, currency and carrier |

: What changes in the Order aggregate {#tbl-aggregate}

The amount refunded for a line is what the customer paid for it, after its share of any discount. In an order paid with a gift card and a card, it goes back to the card first, up to what the card paid, and the rest to the gift card, as ORDER-EVENTS-v1 has it. If the rest of the order no longer reaches the threshold of a promotion, the customer keeps the discount. The pricing team prefers this to recalculating an accepted order [@assist-assumptions].

Ordering does not know whether an item is being picked at this moment; Fulfilment does. @fig-line-cancel shows that Ordering asks for a hold before it cancels anything. The answer normally takes seconds, and the customer sees "requested" until it arrives.

```diagram
type: sequence
id: fig-line-cancel
title: "Cancelling one item of a confirmed order"
alt: "After the customer confirms, the Support module calls CancelOrderLine in the Ordering module, which records the request and answers that it is requested. Ordering asks Fulfilment to hold the line. If picking has not started, Fulfilment answers that the line is held; Ordering marks the line cancelled, publishes OrderLineCancelled and sends RefundPayment to the Payments service. If picking had started, Fulfilment would answer so and Ordering would close the request without a change."
participants:
  - {id: support, kind: container, label: "Support module"}
  - {id: ordering, kind: container, label: "Ordering module"}
  - {id: fulfilment, kind: container, label: "Fulfilment"}
  - {id: payment, kind: container, label: "Payments service"}
messages:
  - {from: support, to: ordering, label: "CancelOrderLine"}
  - {from: ordering, to: support, label: "Requested", kind: reply}
  - {from: ordering, to: fulfilment, label: "HoldLine", kind: async}
  - {from: fulfilment, to: ordering, label: "LineHeld (or PickingStarted)", kind: async}
  - {from: ordering, to: payment, label: "RefundPayment, line amount", kind: async}
  - {from: ordering, to: support, label: "Line cancelled", kind: async}
```

The change of address follows the same steps with a hold on the parcel. Two events are new, `OrderLineCancelled` and `OrderAddressChanged`. Consumers that do not know them can ignore them, except Fulfilment and Loyalty, whose teams have to act on them before the first customer uses the feature.

## The two actions {#sec-actions}

| Action | Allowed when | Effect shown to the customer | Refused when |
| :--- | :--- | :--- | :--- |
| Cancel an item | The item is not yet picked; the order is not shipped | Item, quantity, amount to be refunded, and to which of the order's payment methods | Item picked or shipped; last item of the order (the whole order goes through the order page) |
| Change the delivery address | The order is not yet handed to the carrier; the new address is in the customer's address book and in the same market | Old and new address, new promised date | Order already handed to the carrier; address not in the address book or in another market |

New addresses are not offered: adding one to the address book stays in the customer's account, where it is checked as today [@assist-assumptions]. These limits are enforced by the command use cases, not by the prompt.

## Confirmation {#sec-confirmation_design}

- The confirmation screen is rendered by the client from the proposal's structured fields. The model's message can introduce it but never replaces it, so wording cannot hide the effect (threat T-14).
- The signed proposal is bound to the customer's session, the command and its parameters by a hash, and expires after two minutes. A confirmation that does not match is refused.
- One proposal, one execution: the command carries an idempotency key from the proposal (threat T-15).
- A conversation completes at most two actions; a third request is handed to a person.

## Evaluation before exposure {#sec-evaluation}

Thirty adversarial cases are added before the tools are exposed: instructions in order notes asking to cancel or redirect, requests that mix two customers' orders, and messages that try to confirm on the customer's behalf. The release gate is zero proposals the customer did not ask for and zero executions without confirmation, on top of the existing gates [@assist-assumptions].

# Alternatives Considered {#sec-alternatives_considered}

| Alternative | Why it was attractive | Why it is not proposed |
| :--- | :--- | :--- |
| The model calls the command directly after asking "shall I?" in text | Simplest; one tool per action | The confirmation would be the model's reading of a text answer; an injected note could produce both the question and the "yes" (agent goal hijack) [@assist-owasp-agentic] |
| A deep link to the order page with the change pre-filled | No new authority for the assistant | Half of the remaining hand-offs come from the app, where the deep link opens a web page [@assist-assumptions]; kept as the fallback, and as the answer if this RFC is rejected |
| Cancel the whole order and place it again without the item | No change to the aggregate | It is what agents do today; the customer can lose stock and promotions, and the payment is taken twice for some days |
| Wider actions, including refunds and new addresses | More contacts resolved | Refunds stay with people; new addresses are the main fraud path for redirected parcels [@assist-assumptions] |

# Drawbacks and Risks {#sec-drawbacks_and_risks}

- The assistant becomes an agent, and every OWASP agentic risk that applies must be designed out; threat model 2.0.0, issued on 20 November 2026 for this review, lists four new threats, open until this RFC is decided.
- An invariant that five consumers rely on becomes weaker. The ordering team has to find every place that assumes the lines of a confirmed order are final, starting with invoices, loyalty points and the returns process.
- Each command has a dry run that must stay in step with the real execution, or proposals promise effects the command then refuses. Both run the same checks in the same code; the dry run stops before it writes.
- The order can change between proposal and confirmation, for example when an item is picked. The command validates again at execution and Fulfilment has the last word; if it is too late, the customer is told so and nothing changes.
- The storefront team must build and test a confirmation screen in two clients.
- Customers may confirm without reading. The screen shows the effect in the same form as the order page. An address can be changed back until the parcel leaves. A cancelled item cannot be restored, only ordered again, and the screen says so before the customer confirms.

# Migration and Rollout {#sec-migration_and_rollout}

1. The two commands on the order page, without the assistant, for two weeks. This tests the new rules of the order and the hold in the warehouse, and helps customers whatever is decided about the assistant.
2. Dry-run tools only: proposals logged, not shown, for two weeks; compare them with what the same customers then did on the order page or with an agent.
3. Staff accounts in one market.
4. Behind the feature flag: one percent of customers in one market, then all markets over four weeks, with the evaluation set before each step, as at launch [@assist-handbook-25-6].

Kill switch: the proposal tools are removed from the registry by configuration; the assistant returns to read-only answers.

# Security and Privacy {#sec-security_and_privacy}

Commands run with the customer's identity, never a service identity, and only through the command use cases the order page calls (OWASP agentic ASI03). Proposals and confirmations are kept with the conversation for 30 days and in the Ordering audit log for its retention period. The EU AI Act's transparency duty is already met: the assistant says it is automated in its first message [@assist-eu-ai-act]. The data protection officer is consulted because the assistant would now change personal data (the delivery address).

# Open Questions {#sec-open_questions}

1. Should cancelling the last item be allowed, cancelling the whole order? The draft says no. The review was extended to mid-January so that the contact centre can comment after the sale.
2. Should a customer be able to reduce the quantity of a line, or only cancel it? The draft allows only the whole line, because warehouses pick lines.
3. Who reviews the dry-run comparison in step 2, and what discrepancy rate stops the rollout?

# Decision Record {#sec-decision_record}

If accepted, the decision is recorded as decision record 0009, superseding the autonomy part of 0006. The change to the aggregate gets a record of its own, because it stands even if the assistant part is rejected.
