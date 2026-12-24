---
title: "Checkout is ready for three times last year's peak, on five conditions"
subtitle: "Readiness for the annual sale: what changed, what was tested, what is left"
author: "Ordering team"
doc_type: "presentation"
language: "en"
template: "modern"
date: "2025-12-15"
topic: "Readiness of checkout for the annual sale"
variants: [full, condensed]
---

<!-- layout: title -->
Kicker: Sale readiness · checkout
# Checkout is ready for three times last year's peak, on five conditions
Readiness for the annual sale: what changed, what was tested, what is left

Note:
Three parts: what went wrong last year, what we changed and how we tested it, and the five conditions that must close before the sale opens.

---

<!-- layout: cards -->
Kicker: Last year
# Last year, checkout slowed eightfold in ten minutes

## The symptom
- Under 1 s to 8 s [@sale-handbook-19-6]
- Errors reached 12% [@sale-handbook-19-6]

## The diagnosis
- Took three hours
- Logs were free text
- Traces stopped at the broker

## The cause
- Lock waits, not CPU
- One order-number sequence
- A few hot stock rows

Source: [@sale-handbook-19-6]

Note:
We replayed that hour with the real orders. Placement spent most of its time waiting for locks while the database had spare CPU, so a larger server would not have helped. The nightly test at the same rate had passed because it spread the orders evenly over the catalogue.

---

<!-- layout: section -->
# What we changed
Contention, budgets, capacity and telemetry

---

<!-- layout: comparison -->
Kicker: Contention
# Partitioned numbers and sharded stock rows remove the limit where it arises

| Criterion | Larger server | Asynchronous placement | Cached stock | Partitions and shards |
| :--- | :--- | :--- | :--- | :--- |
| Removes lock waits | No | Partly | Partly | Yes |
| Order number at once | Yes | No | Yes | Yes |
| No overselling | Yes | Later | No | Yes, with rebalancing |
| Verdict {.highlight} | Rejected | Rejected | Rejected | Chosen |

Source: [@sale-handbook-19-6]

Note:
The technology evaluation scores the four options. Asynchronous placement would absorb any burst but delays the order number and breaks the acknowledgment objective. Cached stock risks overselling scarce campaign items, the outcome the business most wants to avoid.

---

<!-- layout: cards -->
Kicker: Budgets and capacity
# Every millisecond of the objective has an owner

## Budgets
- The p99 objective, split by component
- Each checked on every merge

## Capacity
- 25 ms of database time per order [@sale-handbook-19-1-5]
- 12 instances, 6 connections each [@sale-handbook-19-1-5]

## Telemetry
- Traces sampled to fit a budget
- Slow and failed requests always kept

Source: [@sale-handbook-19-1-5]

Note:
The budgets: backend for frontend, API adapter, price quote, order transaction, and a margin for network and queueing. The capacity model predicted the connection need within ten percent of what the stress test measured.

---

<!-- layout: section -->
# How we tested it
Stress, soak, faults and a game day

---

<!-- layout: cards -->
Kicker: Evidence
# The stress test reached the sale target with room to spare

## Stress
- 1,500 placements per second [@sale-handbook-19-6]
- p99 of 640 ms [@sale-handbook-19-6]
- Saved carts and the assistant in the mix

## Soak and shedding
- Eight hours, no memory growth [@sale-handbook-19-6]
- History shed at the threshold

## Game day
- Faults injected unannounced
- Each found by an alert, then a trace

Source: [@sale-handbook-19-6]

Note:
The mix included the two features that are new in the core since last year: open cart pages that read the cart every three seconds, and the order assistant with a stand-in for the model. The game day injected a slow Pricing rule, a stalled broker partition and an exhausted pool without telling the on-call engineer which. Each was found by a burn-rate or freshness alert.

---

<!-- layout: section -->
# What is left
Five conditions before the sale

---

<!-- layout: comparison -->
<!-- condensed: keep -->
Kicker: Payment provider
# At the provider's normal limit, customers would wait 15 minutes for a confirmation

| Opening ten minutes at the sale target | Normal limit | Temporary limit |
| :--- | :--- | :--- |
| Authorizations per second | 600 | 1,600 |
| Orders waiting at the end | 540,000 | None |
| Longest wait for confirmation | 15 minutes | Seconds |
| Queue empty again | 30 minutes later | At once |

Source: [@sale-assumptions]

Note:
The stress test ran with the simulated provider's limit switched off, to measure placement alone, so it could not show this. Order placement itself is not affected, because the customer gets the order number before the payment is authorized. Finance has asked the provider for the higher limit. The condition closes in one of two ways: the provider confirms it in writing, or the fallback is ready and signed by the head of engineering. The fallback is a longer confirmation time announced on the order page and in the e-mail, a 30-minute alert and a support briefing.

---

<!-- layout: cards -->
Kicker: Decision
# We ask for go with five conditions

## By 22 December [@sale-assumptions]
- Provider's higher limit, or the signed fallback: finance
- Final best-seller list: ordering team
- Approver for history limits: storefront team

## By 29 December [@sale-assumptions]
- Rate limits raised to the sale target: storefront team

## On 7 January [@sale-assumptions]
- Instance counts set: platform team
- Panel checks all five at 16:00

Source: [@sale-assumptions]

Note:
The rate limits are still set for one and a half times last year's traffic and would turn away about half of the customers we expect. If one condition has no evidence on 7 January, the answer is no-go. The head of engineering then moves the start of the sale or opens it with traffic capped at the gateway.

---

<!-- layout: closing -->
# The panel meets again on the eve of the sale
Each condition needs evidence attached by then
