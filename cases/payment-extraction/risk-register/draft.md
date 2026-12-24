---
title: "Risk Register: Payment Extraction"
doc_type: risk-register
subtitle: "Risks, assumptions, dependencies and technical debt of moving Payment out of the core"
initiative: "Payment extraction"
version: "1.1.0"
status: active
owner: "Payment team's software architect"
review_date: "2025-12-15"
scale: 5
language: en
date: "2025-12-15"
data:
  items: "data/items.csv"
document_control:
  version: "1.1.0"
  status: "Review"
  owner: "Payment team's software architect"
  reviewers:
    - "Payment team lead"
    - "Ordering team lead"
    - "Security engineering lead"
  approvers:
    - "Head of engineering"
  history:
    - version: "1.0.0"
      date: "2025-12-08"
      author: "Payment team's software architect"
      changes: "Register for the four steps, ready for review"
    - version: "1.1.0"
      date: "2025-12-15"
      author: "Payment team's software architect"
      changes: "Risks written as cause, event and consequence; triggers, dated actions and residual scores; categories; assumptions on the audit and the provider; two dependencies"
---

# Context and Scope {#sec-context_and_scope}

The register covers the extraction of Payment from the Order service core into a separate Payments service, in four steps from 12 January to 20 February 2026, as the migration plan describes [@payment-assumptions]. It records what could charge a customer twice, lose a ledger event, leave the audit's finding open, or push the work into the spring campaign. The decision to extract and the alternatives are in decision record 0004; the cost it accepts, one more pipeline, a network hop and a second on-call rotation, is the source of several risks below [@pay-handbook-a5].

It is written for the head of engineering, who decides which risks the extraction accepts, and for the owners named against each entry. Each risk is written as cause, event and consequence, so the treatment can aim at the cause and the trigger can watch for the event.

<!-- standards -->

# Risk Criteria {#sec-risk_criteria}

Risks and technical debt are scored from 1 to 5 on two dimensions. **Likelihood** runs from 1, remote, to 5, expected unless something changes. **Impact** runs from 1, absorbed without anyone outside the teams noticing, to 5, a customer charged wrongly or a ledger that no longer agrees with the provider. The score is their product; DocForge's bands are high from 15, medium from 6 to 14 and low up to 5. Assumptions and dependencies are not scored; they carry an owner, a due date and a status.

Every score is a judgement for this example, not a measurement [@payment-assumptions].

The appetite, agreed with the head of engineering: no residual risk with impact 5 may stay above likelihood 1 when its step starts, and nothing changes in production during a campaign or in the last seven days of a month [@payment-assumptions].

# Register Summary {#sec-register_summary}

<!-- risk-summary -->

<!-- raid-log -->

# Risks {#sec-risks}

<!-- risk-matrix -->

<!-- risk-register -->

The two risks with impact 5, R-01 and R-03, are both about payment integrity at a switch. The handbook's core already designed for them: commands carry a `payment_attempt_id`, consumers keep an inbox, and payment and ordering run in separate transactions [@pay-handbook-6-6]. The treatments below rely on those mechanisms and add checks at each switch rather than new code.

## Categories {#sec-categories}

| Category | Risks |
| :--- | :--- |
| Payment integrity | R-01, R-03, R-10 |
| Performance | R-02 |
| Verification | R-04, R-08 |
| Compliance | R-05 |
| Schedule | R-06 |
| Operational | R-07, R-09 |

# Assumptions {#sec-assumptions}

- **A-01** The audit accepts separate access, approvals and audit trail on a namespace, a pipeline and a database, without a separate cluster. Security engineering confirms it with the auditor before step 1; if not, the plan adds a cluster and R-06 grows.
- **A-02** The provider keeps the format and timing of its settlement file during the six weeks, so the nightly reconciliation stays comparable before and after each step.

# Dependencies {#sec-dependencies}

- **D-01** The platform team builds the payment namespace, its access group and its pipeline from the core's templates by 19 December, because it is busy with the annual sale from then until 9 January. The tooling built for the checkout's first extraction is reused [@pay-handbook-11-7].
- **D-02** Finance agrees a two-hour window after the schema move in which its ledger projections are being rebuilt.

# Technical Debt {#sec-technical_debt}

- **T-01** The Payments service keeps using the core's broker cluster. The debt is retained: the audit does not cover the broker, and a second cluster would add operating cost without adding a control. It is looked at again by the end of 2026, or earlier if a broker change has to wait for the other team.

# Treatment Plan {#sec-treatment_plan}

Each treatment names its actions with dates, the trigger that says the risk is materialising, and the residual score expected once the actions are done (likelihood × impact).

| Item | Actions and dates | Trigger | Residual |
| :--- | :--- | :--- | :--- |
| R-01 | Pause and drain instead of a live switch; compare event counts, last sequence numbers and stream hashes before resuming; start the reverse copy before consumers resume and keep it until step 4; rehearse the move and its reversal by 2026-02-06 | Any stream differs at T 0:10 of the step 3 window, or the test row does not arrive in the old schema at T 0:22 | 1 × 5 = 5 |
| R-02 | Keep the ambassador's timeouts and breaker; load test the Payments service at 500 orders per second in pre-production by 2026-01-16; watch authorization p99 from step 2 | Authorization p99 above 1 second in the load test, or above 1.2 seconds in production | 2 × 3 = 6 |
| R-03 | Switch consumers with one configuration change that disables the core's consumers before enabling the service's; rely on the inbox and the unique `payment_attempt_id` at the provider; rehearse the switch and its reversal by 2026-01-16 | Two consumers active on one queue in the rehearsal, or two ledger events for one command | 1 × 5 = 5 |
| R-04 | Retained: the daily reconciliation with the provider from step 2 catches what the shadow cannot see | A reconciliation difference in the first week after the switch | 2 × 3 = 6 |
| R-05 | Security engineering lists the evidence for each control by 2025-12-19 and checks it at each decision date | Evidence for a control missing at a decision date | 1 × 4 = 4 |
| R-06 | Decision date per step; step 4 may wait until after the campaign, since the core loses its payment database user and provider certificate when step 3 is accepted | A decision date passes undecided | 2 × 2 = 4 |
| R-07 | Runbooks written and followed once by someone other than their author before step 2; the core's rotation backs up the Payment team for the first month | More than two out-of-hours pages a week in the first month | 2 × 2 = 4 |
| R-08 | Read the database audit log for the payment schema for seven days before step 4; name an owner for any reader found | A read of the old schema after step 3 by anything but the reverse copy and the step 3 comparison | 1 × 3 = 3 |
| R-09 | Retained: step 4 starts only after seven days without other reads of the old schema; fix forward with the contract tests | A defect traced to the extraction after step 4 | 2 × 3 = 6 |
| R-10 | Include routes, endpoints and the read-only setting in both rehearsals, by 2026-01-16 and 2026-02-06; compare every saved method and the audit log before writes resume | A request or callback still reaching the core after step 2, or a saved method that differs at T 0:10 of the step 3 window | 1 × 3 = 3 |

# Monitoring and Review {#sec-monitoring_and_review}

The Payment team's software architect reviews the register at every decision date and every day during steps 2 and 3, and reports any risk with impact 5 to the head of engineering the same day. An item closes only with the evidence named in its trigger or action. A risk whose trigger fires becomes an issue the same day, with the same owner, and the step it belongs to stops until the issue is resolved or the step is reversed.
