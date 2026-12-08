---
title: "Checkout is ready for three times last year's peak, on three conditions"
subtitle: "Readiness for the annual sale: what changed, what was tested, what is left"
author: "Ordering team"
doc_type: "presentation"
language: "en"
template: "modern"
date: "2026-12-15"
topic: "Readiness of checkout for the annual sale"
variants: [full, condensed]
---

<!-- layout: title -->
Kicker: Sale readiness · checkout
# Checkout is ready for three times last year's peak, on three conditions
Readiness for the annual sale: what changed, what was tested, what is left

Note:
Three parts: what went wrong last year, what we changed and how we tested it, and the three conditions that must close before the sale opens.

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
The profile, read afterwards, showed that placement spent most of its time waiting for locks at the peak minute while the database had spare CPU. That is why a larger server was never the answer.

---

<!-- layout: section -->
# What we changed
Contention, budgets, capacity and telemetry

---

<!-- layout: comparison -->
Kicker: 1 · Contention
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
Kicker: 1 · Budgets and capacity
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
Kicker: 2 · Evidence
# The stress test reached the sale target with room to spare

## Stress
- 1,500 placements per second [@sale-handbook-19-6]
- p99 of 640 ms [@sale-handbook-19-6]

## Soak and shedding
- Eight hours, no memory growth [@sale-handbook-19-6]
- History shed at the threshold

## Game day
- Faults injected unannounced
- Each found by an alert, then a trace

Source: [@sale-handbook-19-6]

Note:
The game day injected a slow Pricing rule, a stalled broker partition and an exhausted pool without telling the on-call engineer which. Each was found by a burn-rate or freshness alert.

---

<!-- layout: section -->
# What is left
Three conditions before the sale

---

<!-- layout: cards -->
Kicker: 3 · Decision
# We ask for go with three conditions

## Switches
- Named approver for history limits
- Storefront team, by 22 December [@sale-assumptions]

## Hot items
- Final best-seller list from merchandising
- Catalogue team, by 22 December [@sale-assumptions]

## Capacity
- Instances set the day before
- Platform team, on 7 January [@sale-assumptions]

Source: [@sale-assumptions]

Note:
The panel meets again on 6 January [@sale-assumptions]. If a condition is still open, the head of engineering decides whether to cap traffic at the gateway or to move the start of the sale.

---

<!-- layout: closing -->
# Measured limits removed, every switch with an owner
Questions and next steps
