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
date: "2026-12-14"
started: "2026-11-17T02:12:00+00:00"
detected: "2026-11-17T08:20:00+00:00"
mitigated: "2026-11-17T08:35:00+00:00"
resolved: "2026-11-17T11:15:00+00:00"
language: en
data:
  timeline: "data/timeline.csv"
  actions: "data/actions.csv"
document_control:
  version: "1.2.0"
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
    - version: "1.2.0"
      date: "2026-12-14"
      author: "Platform team lead"
      changes: "AI-03 and AI-04 done; the shared fixture found two more consumers without an inbox, added to AI-05"
---

# Summary {#sec-summary}

After a broker maintenance window, about two thousand customers received two or three order-confirmation emails. The consumer group rebalanced three times after the window, and at-least-once delivery redelivered `OrderConfirmed` messages, as it is allowed to [@evo-handbook-a4]. Loyalty, which keeps an inbox, ignored the repeats; Notification, written before the inbox convention, sent an email for every delivery. No order or payment was affected. Detection took six hours because the warning that fired at 02:30 had no runbook and no owner.

<!-- postmortem-metrics -->

<!-- standards -->

# Impact {#sec-impact}

Customers received repeated confirmation emails, nearly all for orders placed during the maintenance window and a few for orders of the night after it. Orders, payments, loyalty points and shipments were unaffected. Loyalty received repeated messages too and ignored them, because it keeps an inbox [@evo-handbook-a4].

| Measure | Value |
| :--- | :--- |
| Customers who received duplicates | 2,100 [@evo-handbook-a4] |
| Emails per affected order | Two or three |
| Orders or payments affected | None |
| Confirmations held while the consumer was stopped | 640, all sent within ten minutes of the restart [@evo-handbook-a4]; the stop covered two of the topic's 24 partitions |
| Time to detect | About six hours, from 02:12 to 08:20 |
| Contact-centre contacts about the duplicates | About 90 [@evo-assumptions] |

The two-hour maintenance window explains nearly all of the 2,100 customers. About 2,160 orders are placed in two hours of an ordinary night. Their confirmations were waiting when the brokers returned, and the three rebalances delivered about 2,050 of them again, once or twice each. The other 50 or so belong to three batches of later orders on the two partitions that stayed unstable (@sec-resolution). Each of these batches was acknowledged at the second delivery, so their customers got two emails [@evo-assumptions].

The number itself comes from the email provider's send log, not from the complaints. The team looked for orders with more than one confirmation sent between 02:10 and 08:35 [@evo-assumptions]. All of them received an apology the same day.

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

By 02:32 the group was stable again on 22 of the topic's 24 partitions. On the other two, one instance was sometimes slower to send a batch than the broker allowed for an acknowledgment. About 970 orders reached these partitions between 02:32 and 08:35, and three batches of them, some 50 orders, were delivered a second time. The on-call engineer stopped the consumer of these two partitions at 08:35; the other 22 went on. The confirmations of the two partitions waited on the broker: 640 in two and a half hours, a twelfth of the 7,700 or so orders of such a morning [@evo-assumptions]. Orders were unaffected. The team applied the idempotent consumer pattern: Notification now records the message identifier with the notification in one transaction and ignores a repeated identifier [@evo-handbook-a4]. The fix went to every instance, the stopped consumer restarted at 11:05, and the held confirmations were sent within ten minutes.

The fix contains a trade-off the team recorded as a decision. An email cannot be unsent, so the record is written before the send and marked complete after it. A crash between the two can lose one email; it cannot send two. The team judged one lost confirmation, which the customer can see in the order history, preferable to duplicates [@evo-handbook-a4].

| If the process stops | What the restart finds | What the customer gets |
| :--- | :--- | :--- |
| Before the record is written | No record; the message is delivered again | One email |
| After the record, before the send | A record that is not marked complete; the message is ignored | No email; the confirmation is in the order history |
| After the send, before the mark | A record that is not marked complete; the message is ignored | One email |
| After the mark | A complete record; the message is ignored | One email |

: What a crash does to one confirmation after the fix {#tbl-crash}

The second and third rows look the same to Notification, which is why it does not try to send again. A daily report lists the records that were never marked complete, so the team can see how many confirmations may have been lost.

# Detection {#sec-detection}

The sending-volume warning fired at 02:30, eighteen minutes after the first duplicate, but it was a warning with no runbook and no owner, so nobody acted on it. The first complaint reached the contact centre at 07:45, and the on-call engineer linked it to the warning at 08:20 [@evo-handbook-a4]. The warning is now owned by the fulfilment team, which runs Notification, and pages with a runbook.

| Interval | Duration | What would have shortened it |
| :--- | :--- | :--- |
| First duplicate to warning, 02:12 to 02:30 | 18 minutes | Nothing needed |
| Warning to first complaint, 02:30 to 07:45 | 5 h 15 min | A page with an owner (AI-02) |
| Complaint to detection, 07:45 to 08:20 | 35 minutes | A link from contact-centre categories to on-call |
| Detection to containment, 08:20 to 08:35 | 15 minutes | Nothing needed; the traces showed the repeated identifier |

: Where the time went {#tbl-intervals}

With the page in place, the consumer could have been stopped before 03:00. Most of the duplicates were sent in the first twenty minutes, so faster detection would have saved the team a bad morning but not most of the customers. Only an idempotent consumer does that, which is why AI-01 and AI-03 matter more than AI-02.

# Action Items {#sec-action_items}

<!-- postmortem-actions -->

# Lessons Learned {#sec-lessons_learned}

The review was blameless: the defect was not in the broker but in an assumption that a design convention had already ruled out [@evo-handbook-a4].

## What went well {#sec-went_well}

- Loyalty's inbox ignored the repeats, so no customer received double points.
- Stopping the consumer of two partitions held back 640 confirmations without touching orders, because the saga does not wait for Notification. Most customers of that morning noticed nothing.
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

The fixture was in every consumer's build by 5 December. It failed in two of them, the reporting-store loader and the analytics export, which had also been written before the convention. A repeated message there counts an order twice in a report; it does not reach a customer. The reports for 17 November were calculated again. Both have a waiver until the audit in AI-05 closes on 31 January [@evo-assumptions].

What the team chose not to do: moving the broker to exactly-once delivery would not remove duplicates at the email provider, which is outside any transaction, and would tie the design to one broker's features. The inbox works with any broker.

The review of these actions is set for 2027-02-28, after AI-05 and AI-06 are due. An action closes with evidence: the fixture failing a non-idempotent consumer in a test build, the page firing in a drill.
