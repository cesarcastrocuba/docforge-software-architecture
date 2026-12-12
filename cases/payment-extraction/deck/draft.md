# Payment leaves the core in six weeks, reversible until the last step

*Extracting Payment from the Order service to meet a regulatory audit*

Payment team · 2026-12-14
# Payment leaves the core in six weeks, reversible until the last step

<sub>DECISION REVIEW · PAYMENT</sub>

Extracting Payment from the Order service to meet a regulatory audit

<details>
<summary>Speaker notes</summary>

Three parts: why the audit reopens the decision to keep Payment in the core, how four steps move it, and what we ask you to endorse today.

</details>

<sub>WHY NOW</sub>

## Two of the core's own revisit triggers are met for Payment

### The audit

- Own access controls
- Own deployment approvals
- Own audit trail

### The cadence

- Payment follows the provider and approvals
- Ordering and Pricing ship for campaigns
- The gap has held for two quarters

### Not the reason

- Team size alone
- Load, far below three times the peak

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.5: Extracting Payment into a separate service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/appendices/appendix-a-worked-cases.qmd

<details>
<summary>Speaker notes</summary>

The record that chose the modular monolith named the triggers that would reopen it. A different release cadence over two quarters and a regulatory requirement for separate controls are both met for Payment. These are the measured disintegrators the handbook asks for; team size alone would not justify a network boundary.

</details>

## The decision

Three answers to the audit

<sub>OPTIONS</sub>

## Extraction is the only answer that leaves the other teams alone

| Criterion | Extract Payment | Controls on the whole core | Hosted orchestration |
|:--- |:--- |:--- |:--- |
| Meets the audit | Yes | Yes | Partly, through the vendor |
| Other teams' releases | Unchanged | Wait for payment approvals | Unchanged |
| Ledger and reconciliation | Kept | Kept | Rebuilt around the product |
| Verdict | Chosen | Fallback | Rejected |

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.5: Extracting Payment into a separate service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/appendices/appendix-a-worked-cases.qmd

<details>
<summary>Speaker notes</summary>

See the decision record in this case. Applying the controls to the whole core would put every Ordering and Pricing developer under them. The hosted product was rejected because the gift-card ledger and the reconciliation process were already built. Extraction is cheap because Payment already had its own schema, its own transaction boundary and an interface reached only through commands.

</details>

## How it moves

Run, switch, move the data, then delete

<sub>STEPS</sub>

## Each step until the last can be reversed by configuration

<a id="fig-steps"></a>

![Before step 1 four payment workloads run in the core. After step 1 the service runs beside the module, two in the core and two in the payment namespace. After step 2 the consumers have moved too. After step 3 the schema and projections have moved, so five run outside the core. After step 4 the module's code is retired.](draft_files/diagram-1.svg)

Figure 1. Units diagram: Payment workloads per place after each step

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.5: Extracting Payment into a separate service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/appendices/appendix-a-worked-cases.qmd

<details>
<summary>Speaker notes</summary>

The steps follow the handbook's incremental pattern. First, deploy the Payments service on the existing schema and run a shadow comparison for a week. Next, move the command consumers, a configuration change because the orchestrator already sends commands through the broker. Then move the schema with change data capture during a short dual-run. Last, delete Payment's code from the core.

</details>

<sub>TARGET</sub>

## In the target, Payment has its own namespace and database

<a id="fig-deck-target"></a>

![In the target the Order service core runs in the ordering namespace without the Payment module, and the Payments service runs in its own payment namespace. The core sends payment commands through the broker to the Payments service, which writes its own payment database and calls the provider through the ambassador.](draft_files/diagram-2.svg)

Figure 2. Deployment diagram: Order service core and Payments service target

<details>
<summary>Speaker notes</summary>

The view is drawn from the same model as the migration plan's today, transition and target views.

</details>

<sub>EVIDENCE</sub>

## No step goes live without evidence from the step before

### Before the switch

- Contract tests on both adapters
- A week of shadow comparison

### After the switch

- Daily reconciliation with the provider
- Authorization latency within the saga's timeout

### At the schema move

- Pause and drain, not a live switch
- Counts, sequences and hashes per stream

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.5: Extracting Payment into a separate service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/appendices/appendix-a-worked-cases.qmd

<details>
<summary>Speaker notes</summary>

The shadow does not call the provider, so a difference in the provider's answer would not show; the daily reconciliation after the switch catches that, and the risk register retains that risk. The ledger is event-sourced, so a row count alone would not detect a reordered stream.

</details>

## What it costs

And when we would undo it

<sub>COST</sub>

## The cost is real, and we record it

### We add

- One pipeline and one database
- A network hop with its own timeouts
- A second on-call rotation

### We accept

- No rollback after the code is deleted
- Payment shares the core's broker

### We would merge back if

- The audit requirement is withdrawn
- Cadences align for two quarters

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.5: Extracting Payment into a separate service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/appendices/appendix-a-worked-cases.qmd

<details>
<summary>Speaker notes</summary>

The merge-back condition is written into the decision record as its review trigger. The broker is shared on purpose: the audit does not cover it, and a second cluster would add cost without adding a control.

</details>

<sub>DECISION</sub>

## We ask you to endorse three things today

### The extraction

- The decision record as accepted
- Four steps from 11 January

### The freezes

- Core deployments frozen in two windows
- Two hours each, on Tuesdays

### The on-call

- Payment team on call from the switch
- Core rotation as backup for a month

Source: DocForge software architecture examples (2026). *Payment extraction case: illustrative assumptions (cases/payment-extraction/assumptions.yaml)*.

<details>
<summary>Speaker notes</summary>

Deleting the code from the core can wait until after the spring campaign without harm, because the earlier steps already meet the audit.

</details>

## Own controls for Payment, unchanged releases for everyone else

Questions and next steps
