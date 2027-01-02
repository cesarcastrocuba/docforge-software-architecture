# Incident Postmortem: Duplicate order-confirmation emails

*INC-2026-231, Notification, 17 November 2026 (illustrative)*

2026-12-14
<a id="sec-summary"></a>

# Summary

After a broker maintenance window, about two thousand customers received two or three order-confirmation emails. The consumer group rebalanced three times after the window, and at-least-once delivery redelivered `OrderConfirmed` messages, as it is allowed to [1]. Loyalty, which keeps an inbox, ignored the repeats; Notification, written before the inbox convention, sent an email for every delivery. No order or payment was affected. Detection took six hours because the warning that fired at 02:30 had no runbook and no owner.

<a id="tbl-postmortem-metrics"></a>**Table 1.** Incident metrics

| Metric | Interval | Duration |
| :--- | :--- | ---: |
| Time to detect | Started → Detected | 6h 8m |
| Time to mitigate | Detected → Mitigated | 15m |
| Time to resolve | Mitigated → Resolved | 2h 40m |
| Total duration | Started → Resolved | 9h 3m |
| Impact duration | Started → Mitigated | 6h 23m |

This document follows [Google SRE book, chapter 15 and appendix D](https://sre.google/sre-book/postmortem-culture/) and [The Site Reliability Workbook, chapter 10](https://sre.google/workbook/postmortem-culture/). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-impact"></a>

# Impact

Customers received repeated confirmation emails, nearly all for orders placed during the maintenance window and a few for orders of the night after it. Orders, payments, loyalty points and shipments were unaffected. Loyalty received repeated messages too and ignored them, because it keeps an inbox [1].

| Measure | Value |
| :--- | :--- |
| Customers who received duplicates | 2,100 [1] |
| Emails per affected order | Two or three |
| Orders or payments affected | None |
| Confirmations held while the consumer was stopped | 640, all sent within ten minutes of the restart [1]; the stop covered two of the topic's 24 partitions |
| Time to detect | About six hours, from 02:12 to 08:20 |
| Contact-centre contacts about the duplicates | About 90 [2] |

The two-hour maintenance window explains nearly all of the 2,100 customers. About 2,160 orders are placed in two hours of an ordinary night. Their confirmations were waiting when the brokers returned, and the three rebalances delivered about 2,050 of them again, once or twice each. The other 50 or so belong to three batches of later orders on the two partitions that stayed unstable ([Resolution](#sec-resolution)). Each of these batches was acknowledged at the second delivery, so their customers got two emails [2].

The number itself comes from the email provider's send log, not from the complaints. The team looked for orders with more than one confirmation sent between 02:10 and 08:35 [2]. All of them received an apology the same day.

<a id="sec-contributing_factors"></a>

# Contributing Factors

Asking why at each step leads from the duplicate emails to the design:

1. Customers received two or three emails because Notification sent one for every delivery of `OrderConfirmed`.
2. Messages were delivered more than once because the consumer group rebalanced three times after maintenance, and at-least-once delivery redelivers what was not acknowledged [3].
3. Notification did not ignore the repeats because it was written before the convention that every consumer keeps an inbox.
4. The convention did not reach Notification because nothing checked it: it lived in a document, not in a build [4].
5. The team learned of it from customers because the warning that fired at 02:30 had no runbook and nobody owned it.

The fourth and fifth answers are why the actions include a fitness function and an owned page, not only the fix.

<a id="sec-root_causes"></a>

# Root Causes

- **A consumer that was not idempotent.** At-least-once delivery means every consumer must tolerate a repeated message [3]. Notification did not.
- **A convention not checked by a machine.** The inbox convention existed, and Loyalty followed it; nothing in Notification's build tested it.
- **An unowned warning.** The sending-volume warning fired on time but led nowhere.

<a id="sec-trigger"></a>

# Trigger

Three consumer-group rebalances in the twenty minutes after the broker maintenance window ended at 02:10.

<a id="sec-resolution"></a>

# Resolution

By 02:32 the group was stable again on 22 of the topic's 24 partitions. On the other two, one instance was sometimes slower to send a batch than the broker allowed for an acknowledgment. About 970 orders reached these partitions between 02:32 and 08:35, and three batches of them, some 50 orders, were delivered a second time. The on-call engineer stopped the consumer of these two partitions at 08:35; the other 22 went on. The confirmations of the two partitions waited on the broker: 640 in two and a half hours, a twelfth of the 7,700 or so orders of such a morning [2]. Orders were unaffected. The team applied the idempotent consumer pattern: Notification now records the message identifier with the notification in one transaction and ignores a repeated identifier [1]. The fix went to every instance, the stopped consumer restarted at 11:05, and the held confirmations were sent within ten minutes.

The fix contains a trade-off the team recorded as a decision. An email cannot be unsent, so the record is written before the send and marked complete after it. A crash between the two can lose one email; it cannot send two. The team judged one lost confirmation, which the customer can see in the order history, preferable to duplicates [1].

<a id="tbl-crash"></a>**Table 3.** What a crash does to one confirmation after the fix

| If the process stops | What the restart finds | What the customer gets |
| :--- | :--- | :--- |
| Before the record is written | No record; the message is delivered again | One email |
| After the record, before the send | A record that is not marked complete; the message is ignored | No email; the confirmation is in the order history |
| After the send, before the mark | A record that is not marked complete; the message is ignored | One email |
| After the mark | A complete record; the message is ignored | One email |

The second and third rows look the same to Notification, which is why it does not try to send again. A daily report lists the records that were never marked complete, so the team can see how many confirmations may have been lost.

<a id="sec-detection"></a>

# Detection

The sending-volume warning fired at 02:30, eighteen minutes after the first duplicate, but it was a warning with no runbook and no owner, so nobody acted on it. The first complaint reached the contact centre at 07:45, and the on-call engineer linked it to the warning at 08:20 [1]. The warning is now owned by the fulfilment team, which runs Notification, and pages with a runbook.

<a id="tbl-intervals"></a>**Table 4.** Where the time went

| Interval | Duration | What would have shortened it |
| :--- | :--- | :--- |
| First duplicate to warning, 02:12 to 02:30 | 18 minutes | Nothing needed |
| Warning to first complaint, 02:30 to 07:45 | 5 h 15 min | A page with an owner (AI-02) |
| Complaint to detection, 07:45 to 08:20 | 35 minutes | A link from contact-centre categories to on-call |
| Detection to containment, 08:20 to 08:35 | 15 minutes | Nothing needed; the traces showed the repeated identifier |

With the page in place, the consumer could have been stopped before 03:00. Most of the duplicates were sent in the first twenty minutes, so faster detection would have saved the team a bad morning but not most of the customers. Only an idempotent consumer does that, which is why AI-01 and AI-03 matter more than AI-02.

<a id="sec-action_items"></a>

# Action Items

<a id="tbl-postmortem-actions"></a>**Table 5.** Action items

| ID and action | Priority and type |
| :--- | :--- |
| AI-01 · Record the message identifier with the notification in one transaction, before the send, and ignore a repeated identifier | P0 · Prevent |
| AI-02 · Give the sending-volume warning an owner and a runbook and make it a page | P0 · Detect |
| AI-03 · Run a shared fixture in every consumer's build that delivers each message twice and asserts a single effect | P0 · Prevent |
| AI-04 · Add every consumer is idempotent to the design review checklist and to the service template | P1 · Process |
| AI-05 · Audit consumers written before the inbox convention and add an inbox where missing; the fixture has already found two, the reporting-store loader and the analytics export | P1 · Prevent |
| AI-06 · Run a consumer rebalance in the pre-production game day after each broker maintenance plan change | P2 · Detect |

<a id="tbl-postmortem-action-owners"></a>**Table 6.** Action ownership

| ID | Owner | Due | Status | Ticket |
| :--- | :--- | :--- | :--- | :--- |
| AI-01 | Notification owner | 2026-11-17 | Done | ORD-412 |
| AI-02 | Notification owner | 2026-11-21 | Done | ORD-413 |
| AI-03 | Platform team lead | 2026-12-05 | Done | PLT-207 |
| AI-04 | Architecture forum | 2026-12-12 | Done | ARCH-31 |
| AI-05 | Platform team lead | 2027-01-31 | Open | PLT-208 |
| AI-06 | Platform team lead | 2027-02-28 | Open | PLT-209 |

<a id="sec-lessons_learned"></a>

# Lessons Learned

The review was blameless: the defect was not in the broker but in an assumption that a design convention had already ruled out [1].

<a id="sec-went_well"></a>

## What went well

- Loyalty's inbox ignored the repeats, so no customer received double points.
- Stopping the consumer of two partitions held back 640 confirmations without touching orders, because the saga does not wait for Notification. Most customers of that morning noticed nothing.
- Traces showed the repeated message identifier in minutes once someone looked.

<a id="sec-went_wrong"></a>

## What went wrong

- A convention lived in a document, and one consumer predated it.
- A warning fired on time and nobody owned it.
- Customers told us before our own alerting did.

<a id="sec-got_lucky"></a>

## Where we got lucky

- The maintenance ran at night, when few orders were confirmed.
- The repeated message was an email, not a refund or a capture.

<a id="sec-timeline"></a>

# Timeline

<a id="tbl-postmortem-timeline"></a>**Table 7.** Incident timeline

| Offset and time | Event | Source |
| :--- | :--- | :--- |
| -2:02 00:10Z | Planned broker maintenance window starts; consumers pause as designed | change calendar |
| -0:02 02:10Z | Maintenance window ends; brokers return to service | change calendar |
| +0:00 02:12Z | Notification consumer group rebalances for the first of three times in twenty minutes; OrderConfirmed messages from the backlog of the window are redelivered | broker logs |
| +0:18 02:30Z | Warning fires on the email provider's sending volume; it has no runbook and no owner | alerting history |
| +5:33 07:45Z | First customer complaint about repeated confirmation emails reaches the contact centre | contact centre log |
| +6:08 08:20Z | On-call engineer links the complaints to the 02:30 sending-volume warning | incident channel |
| +6:18 08:30Z | Traces show the same OrderConfirmed message identifier delivered several times to Notification | tracing |
| +6:23 08:35Z | Notification consumer stopped on the two partitions that still repeat a batch now and then; their confirmations wait on the broker; orders unaffected | incident channel |
| +8:28 10:40Z | Idempotent-consumer fix merged with a test that delivers each message twice | pipeline |
| +8:53 11:05Z | Fix deployed to every Notification instance; stopped consumer restarted | deployment log |
| +9:03 11:15Z | The 640 confirmations held during the pause have all been sent | email provider dashboard |
| +13:48 16:00Z | Apology sent to the 2100 affected customers | customer communications |

<a id="sec-supporting_information"></a>

# Supporting Information

The lesson the handbook draws from this incident: conventions that are not checked by a machine are eventually broken [4]. Action AI-03 turns the convention into a fitness function, a shared test fixture that delivers each message twice and asserts a single effect, run in every consumer's build [5]. Action AI-04 adds "every consumer is idempotent" to the design review checklist and to the service template, so a new consumer starts with an inbox.

The fixture was in every consumer's build by 5 December. It failed in two of them, the reporting-store loader and the analytics export, which had also been written before the convention. A repeated message there counts an order twice in a report; it does not reach a customer. The reports for 17 November were calculated again. Both have a waiver until the audit in AI-05 closes on 31 January [2].

What the team chose not to do: moving the broker to exactly-once delivery would not remove duplicates at the email provider, which is outside any transaction, and would tie the design to one broker's features. The inbox works with any broker.

The review of these actions is set for 2027-02-28, after AI-05 and AI-06 are due. An action closes with evidence: the fixture failing a non-idempotent consumer in a test build, the page firing in a drill.

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.4: Responding to an incident, duplicate notifications*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
2. DocForge software architecture examples (2026). *Platform evolution case: illustrative assumptions (cases/platform-evolution/assumptions.yaml)*.
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 14.6: Delivery semantics, ordering and idempotent consumers*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch14-messaging-events.qmd
4. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 6.3: Enforcing boundaries*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch06-modularity.qmd
5. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 3.7: Fitness functions in the codebase*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch03-quality-attribute-tactics.qmd
