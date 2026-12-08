---
title: "Incident Postmortem: Duplicate order-confirmation emails"
subtitle: "INC-2026-231, Notification, 17 November 2026 (illustrative)"
doc_type: postmortem
incident_id: "INC-2026-231"
service: "Notification (order-confirmation emails)"
severity: sev3
status: final
authors:
  - "On-call engineer"
  - "Notification owner"
  - "Platform team lead"
date: "2026-11-24"
started: "2026-11-17T02:12:00+00:00"
detected: "2026-11-17T08:20:00+00:00"
mitigated: "2026-11-17T08:35:00+00:00"
resolved: "2026-11-17T11:15:00+00:00"
language: en
data:
  timeline: "data/timeline.csv"
  actions: "data/actions.csv"
document_control:
  version: "1.1.0"
  status: "Final"
  owner: "Notification owner"
  reviewers:
    - "Head of engineering"
    - "Architecture forum"
  history:
    - version: "1.0.0"
      date: "2026-11-19"
      author: "On-call engineer"
      changes: "Timeline, impact and the fix, for the blameless review"
    - version: "1.1.0"
      date: "2026-11-24"
      author: "Notification owner"
      changes: "Contributing factors, detection gap, the trade-off in the fix, actions from the review with owners and dates"
---

# Summary {#sec-summary}

After a broker maintenance window, about two thousand customers received two or three order-confirmation emails. The consumer group rebalanced three times after the window, and at-least-once delivery redelivered `OrderConfirmed` messages, as it is allowed to [@evo-handbook-a4]. Loyalty, which keeps an inbox, ignored the repeats; Notification, written before the inbox convention, sent an email for every delivery. No order or payment was affected. Detection took six hours because the warning that fired at 02:30 had no runbook and no owner.

<!-- postmortem-metrics -->

<!-- standards -->

# Impact {#sec-impact}

Customers received repeated confirmation emails for orders confirmed during and shortly after the rebalancing. Orders, payments, loyalty points and fulfilment were unaffected: every other consumer of `OrderConfirmed` was idempotent [@evo-handbook-a4].

| Measure | Value |
| :--- | :--- |
| Customers who received duplicates | 2,100 [@evo-handbook-a4] |
| Emails per affected order | Two or three |
| Orders or payments affected | None |
| Confirmations held while the consumer was stopped | 640, all sent within ten minutes of the restart [@evo-handbook-a4] |
| Time to detect | About six hours, from 02:12 to 08:20 |
| Contact-centre contacts about the duplicates | About 90 [@evo-assumptions] |

Affected customers received an apology the same day.

# Contributing Factors {#sec-contributing_factors}

Asking why at each step leads from the duplicate emails to the design:

1. Customers received two or three emails because Notification sent one for every delivery of `OrderConfirmed`.
2. Messages were delivered more than once because the consumer group rebalanced three times after maintenance, and at-least-once delivery redelivers what was not acknowledged [@evo-handbook-14-6].
3. Notification did not ignore the repeats because it was written before the convention that every consumer keeps an inbox.
4. The convention did not reach Notification because nothing checked it: it lived in a document, not in a build [@evo-handbook-6-3].
5. The team learned of it from customers because the warning that fired at 02:30 had no runbook and nobody owned it.

The fourth and fifth answers are why the actions include a fitness function and an owned page, not only the fix.

# Root Causes {#sec-root_causes}

- **A consumer that was not idempotent.** At-least-once delivery means every consumer must tolerate a repeated message [@evo-handbook-14-6]. Notification did not.
- **A convention not checked by a machine.** The inbox convention existed, and Loyalty followed it; nothing in Notification's build tested it.
- **An unowned warning.** The sending-volume warning fired on time but led nowhere.

# Trigger {#sec-trigger}

Three consumer-group rebalances in the twenty minutes after the broker maintenance window ended at 02:10.

# Resolution {#sec-resolution}

The on-call engineer stopped the Notification consumer at 08:35. Confirmations waited on the broker; orders were unaffected. The team applied the idempotent consumer pattern: Notification now records the message identifier with the notification in one transaction and ignores a repeated identifier [@evo-handbook-a4]. The consumer restarted with the fix at 11:05, and the held confirmations were sent within ten minutes.

The fix contains a trade-off the team recorded as a decision. An email cannot be unsent, so the record is written before the send and marked complete after it. A crash between the two can lose one email; it cannot send two. The team judged one lost confirmation, which the customer can see in the order history, preferable to duplicates [@evo-handbook-a4].

# Detection {#sec-detection}

The sending-volume warning fired at 02:30, eighteen minutes after the first duplicate, but it was a warning with no runbook and no owner, so nobody acted on it. The first complaint reached the contact centre at 07:45, and the on-call engineer linked it to the warning at 08:20 [@evo-handbook-a4]. The warning is now owned by Notification's team and pages with a runbook.

# Action Items {#sec-action_items}

<!-- postmortem-actions -->

# Lessons Learned {#sec-lessons_learned}

The review was blameless: the defect was not in the broker but in an assumption that a design convention had already ruled out [@evo-handbook-a4].

## What went well {#sec-went_well}

- Loyalty's inbox ignored the repeats, so no customer received double points.
- Stopping one consumer paused confirmations without touching orders, because the saga does not wait for Notification.
- Traces showed the repeated message identifier in minutes once someone looked.

## What went wrong {#sec-went_wrong}

- A convention lived in a document, and one consumer predated it.
- A warning fired on time and nobody owned it.
- Customers told us before our own alerting did.

## Where we got lucky {#sec-got_lucky}

- The maintenance ran at night, when few orders were confirmed.
- The repeated message was an email, not a refund or a capture.

# Timeline {#sec-timeline}

<!-- postmortem-timeline -->

# Supporting Information {#sec-supporting_information}

The lesson the handbook draws from this incident: conventions that are not checked by a machine are eventually broken [@evo-handbook-6-3]. Action AI-03 turns the convention into a fitness function, a shared test fixture that delivers each message twice and asserts a single effect, run in every consumer's build [@evo-handbook-3-7]. Action AI-04 adds "every consumer is idempotent" to the design review checklist and to the service template, so a new consumer starts with an inbox.

What the team chose not to do: moving the broker to exactly-once delivery would not remove duplicates at the email provider, which is outside any transaction, and would tie the design to one broker's features. The inbox works with any broker.

The review of these actions is set for 2027-02-28, after AI-05 and AI-06 are due. An action closes with evidence: the fixture failing a non-idempotent consumer in a test build, the page firing in a drill.
