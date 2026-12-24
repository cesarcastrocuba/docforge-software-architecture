---
title: "Payment leaves the core in six weeks, reversible until the last step"
subtitle: "Extracting Payment from the Order service to meet a regulatory audit"
author: "Payment team"
doc_type: "presentation"
language: "en"
template: "modern"
date: "2025-12-15"
topic: "Extracting Payment from the Order service core"
variants: [full, condensed]
---

<!-- layout: title -->
Kicker: Decision review · payment
# Payment leaves the core in six weeks, reversible until the last step
Extracting Payment from the Order service to meet a regulatory audit

Note:
Three parts: why the audit reopens the decision to keep Payment in the core, how four steps move it, and what we ask you to endorse today.

---

<!-- layout: cards -->
Kicker: Why now
# Two of the core's own revisit triggers are met for Payment

## The audit
- Own access controls
- Own deployment approvals
- Own audit trail [@pay-handbook-a5]

## The cadence
- Payment follows the provider and approvals
- Ordering and Pricing ship for campaigns
- The gap has held for two quarters

## Not the reason
- Team size alone
- Load: the sale review deals with it

Source: [@pay-handbook-a5]

Note:
The record that chose the modular monolith named the triggers that would reopen it. A different release cadence over two quarters and a regulatory requirement for separate controls are both met for Payment [@pay-handbook-a5]. These are measured reasons, as the handbook asks; team size alone would not justify a network boundary. The annual sale is planned right at the limit of the load trigger, and its own review deals with it.

---

<!-- layout: section -->
# The decision
Three answers to the audit

---

<!-- layout: comparison -->
Kicker: Options
# Extraction is the only answer that leaves the other teams alone

| Criterion | Extract Payment | Controls on the whole core | Hosted orchestration |
| :--- | :--- | :--- | :--- |
| Meets the audit | Yes | Yes | Partly, through the vendor |
| Other teams' releases | Unchanged | Wait for payment approvals | Unchanged |
| Ledger and reconciliation | Kept | Kept | Rebuilt around the product |
| Verdict {.highlight} | Chosen | Fallback | Rejected |

Source: [@pay-handbook-a5]

Note:
See the decision record in this case. Applying the controls to the whole core would put every Ordering and Pricing developer under them. The hosted product was rejected because the gift-card ledger and the reconciliation process were already built. Extraction is cheap because Payment already had its own schema and its own transaction boundary, and orders are paid only through commands.

---

<!-- layout: section -->
# How it moves
Run, switch, move the data, then delete

---

<!-- layout: content -->
<!-- condensed: keep -->
Kicker: Steps
# Each step until the last can be reversed by configuration

```diagram
type: units
id: fig-steps
title: "Payment workloads per place after each step"
alt: "Before step 1 seven payment workloads are in the core: credentials, consumers, HTTP endpoints, schema, saved methods, projections and the module's code. After step 1 the new service and the credentials are in the payment namespace and six workloads remain in the core. After step 2 the consumers and the endpoints have moved, so each side has four. After step 3 the schema, the saved methods and the projections have moved: seven are in the payment namespace and only the module's code is left in the core. After step 4 that code is retired."
unit: "one workload"
note: "from the migration plan's inventory"
steps: ["Today", "Step 1", "Step 2", "Step 3", "Step 4"]
series:
  - {label: "In the core", counts: [7, 6, 4, 1, 0]}
  - {label: "Payment namespace", counts: [0, 2, 4, 7, 7]}
  - {label: "Retired", counts: [0, 0, 0, 0, 1]}
```

Note:
The steps follow the handbook's incremental pattern. First, deploy the Payments service on the existing schema and run a shadow comparison for a week [@pay-handbook-a5]. The eighth workload is the new service itself; the core's other modules stay where they are. Next, move the command consumers, a configuration change because the orchestrator already sends commands through the broker [@pay-handbook-a5], and the routes of the endpoints for saved cards and provider callbacks. Then move the schema with change data capture during a short dual-run [@pay-handbook-a5]. Last, delete Payment's code from the core [@pay-handbook-a5].

---

<!-- layout: content -->
<!-- condensed: omit -->
Kicker: Target
# In the target, Payment has its own namespace and database

```diagram
type: deployment
id: fig-deck-target
title: "Order service core and Payments service target"
alt: "In the target the Order service core runs in the ordering namespace without the Payment module, and the Payments service runs in its own payment namespace. The core sends payment commands through the broker to the Payments service, which writes its own payment database and calls the provider through an ambassador beside it. The provider sends it signed callbacks."
orientation: landscape
spacing: compact
relation_labels: technology
model: ../model/estate.yaml
view: {as_of: target, exclude: [cdc, clients], at: {core: [0, 0], broker: [0, 1], payment-svc: [0, 2], payment-ambassador: [0, 3], provider: [0, 4], core-db: [1, 0], payment-db: [1, 2]}}
```

Note:
The view is drawn from the same model as the migration plan's today, transition and target views. It leaves out the backends for frontend and the support screen, which call the service for saved cards.

---

<!-- layout: cards -->
Kicker: Evidence
# No step goes live without evidence from the step before

## Before the switch
- Contract tests on both adapters
- A week of shadow comparison [@pay-handbook-a5]

## After the switch
- Daily reconciliation with the provider
- Authorization latency within the saga's timeout

## At the schema move
- Pause and drain, not a live switch
- Counts, sequences and hashes per stream
- Copy back to the old schema running before payments resume

Source: [@pay-handbook-a5]

Note:
The shadow does not call the provider, so a difference in the provider's answer would not show; the daily reconciliation after the switch catches that, and the risk register retains that risk. The ledger is event-sourced, so a row count alone would not detect a reordered stream.

---

<!-- layout: section -->
# What it costs
And when we would undo it

---

<!-- layout: cards -->
Kicker: Cost
# The cost is real, and we record it

## We add
- One pipeline and one database
- A network hop with its own timeouts
- A second on-call rotation [@pay-handbook-a5]

## We accept
- No rollback after the code is deleted
- Payment shares the core's broker

## We would merge back if
- The audit requirement is withdrawn
- Cadences align for two quarters

Source: [@pay-handbook-a5]

Note:
The merge-back condition is written into the decision record as its review trigger. The broker is shared on purpose: the audit does not cover it, and a second cluster would add cost without adding a control.

---

<!-- layout: cards -->
Kicker: Decision
# We ask you to endorse three things today

## The extraction
- The decision record as accepted
- Four steps from 12 January [@payment-assumptions]

## The freezes
- Core deployments frozen in two windows
- Three hours each, on Tuesdays

## The on-call
- Payment team on call from the switch
- Core rotation as backup for a month

Source: [@payment-assumptions]

Note:
Each freeze starts an hour before its two-hour window. During the second one, customers cannot add or remove a saved card for about 25 minutes from six in the morning [@payment-assumptions]. Deleting the code from the core can wait until after the spring campaign. When the schema move is accepted, the core's payment database user is locked and its provider certificate revoked, so the audit's controls hold from then on.

---

<!-- layout: closing -->
# Step 1 starts on Monday 12 January, after the sale
Next: the auditor confirms the boundary before the holidays
