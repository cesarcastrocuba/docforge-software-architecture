---
title: "Contracts five kinds of consumer can build on"
subtitle: "The Order API, its events and the saved-card relaunch"
author: "Ordering team"
doc_type: "presentation"
language: "en"
template: "modern"
date: "2026-12-08"
topic: "The Order API and its events"
variants: [full, condensed]
---

<!-- layout: title -->
Kicker: Contract review · ordering
# Contracts five kinds of consumer can build on
The Order API, its events and the saved-card relaunch

Note:
Three parts: what is wrong with the edge of the service today, the two contracts that replace it, and how saved cards come back without the flaw that withdrew them.

---

<!-- layout: cards -->
Kicker: Why now
# The service's edge has grown for eight years without a contract

## Requests
- Up to six calls for one goal
- A partner loop of 40,000 calls a night [@api-handbook-12-7]
- Retries can create a second order

## Confirmation
- Ordering calls three systems in turn
- A slow warehouse delays every order
- A Loyalty failure rolls the order back

## Saved cards
- Partial card data was stored
- Ownership was checked only in the storefront
- Withdrawn after a penetration test

Source: [@api-handbook-12-7]

Note:
The confirmation chain and the saved-card flaw are described in the handbook's messaging and security chapters. The common cause is the same: behaviour nobody wrote down, so nothing checked it.

---

<!-- layout: section -->
# The Order API
Requests as resources, with promises written down

---

<!-- layout: comparison -->
Kicker: 1 · API style
# Resources for everyone, a query API only for mobile screens

| Criterion | Resources + mobile query API | One query API | Remote procedures |
| :--- | :--- | :--- | :--- |
| Partners can page and cache | Yes | Hard | No standard |
| Evolves inside a version | Yes, diffed in the build | Yes | Grows by new operations |
| Verdict {.highlight} | Chosen | Rejected | Rejected |

Source: [@api-handbook-12-7]

Note:
ADR-0003. Placement is a long-running operation: 202 Accepted with the order in PAYMENT_PENDING, a Location header and a Retry-After hint of two seconds [@api-handbook-12-7]. Every POST needs an Idempotency-Key, stored for 24 hours [@api-handbook-12-7]. The major version is in the path, and a version is retired with six months' notice.

---

<!-- layout: cards -->
Kicker: 1 · What consumers get
# Every goal in at most two calls, with promises written down

## Placement
- 99% within 2 seconds at 500 per second [@api-handbook-12-7]

## Reads
- 99% of single-order reads within 300 ms [@api-handbook-12-7]

## Partners
- 500 tracking updates in one call [@api-handbook-12-7]
- 50 requests per second each [@api-handbook-12-7]

Source: [@api-handbook-12-7]

Note:
Each consumer team prototyped against the mock server before implementation. The partner team found that tracking numbers were missing from the shipped-orders representation, and they were added before any code was written. The partner whose loop made 40,000 calls now makes about eighty [@api-handbook-12-7].

---

<!-- layout: section -->
# Order events
Changes as events that carry the order's state

---

<!-- layout: comparison -->
Kicker: 2 · Events
# Events carry state, so nobody calls back at peak

| Criterion | Event-carried state | Thin events + callbacks | Synchronous chain (today) |
| :--- | :--- | :--- | :--- |
| Extra reads at peak | None | About 2,000/s [@api-handbook-14-7] | None |
| Replay reads | Order as confirmed | Today's order | No replay |
| Subscriber down | Confirmed | Confirmed | Delayed or rolled back |
| Verdict {.highlight} | Chosen | Rejected | Replaced |

Source: [@api-handbook-14-7]

Note:
OrderConfirmed carries the customer reference, never the e-mail address, the lines, totals and address, and no payment details. Schemas are Avro with full compatibility, checked in the producer's build. Delivery is at least once, so every consumer keeps an inbox or a version check and is tested with a fixture that delivers each message twice.

---

<!-- layout: section -->
# Saved cards, safely
The feature that failed a penetration test, redesigned

---

<!-- layout: cards -->
Kicker: 3 · Threat model
# Eleven threats, each a test; card numbers never enter our systems

## Design
- Hosted fields: tokens only
- Ownership check in every use case
- Removal deletes the token at the provider

## Verification
- Generated access-control tests
- Token redaction tested in the pipeline
- Penetration test targets the old flaw

## Still open
- Egress restriction for the provider SDK
- Owned by the platform team

Source: [@api-handbook-18-8]

Note:
STRIDE per element on a data-flow diagram with four trust boundaries. The token-replay abuse case changed the design: removing a saved method now deletes the token at the provider too. Storing encrypted card numbers ourselves was rejected because it would bring the Payment component into card-data obligations far beyond the benefit.

---

<!-- layout: cards -->
Kicker: 4 · Decision
# We ask you to endorse three things today

## The contracts
- ORDER-API-v1 and ORDER-EVENTS-v1 as published
- Breaking changes only with a new version

## The retirement notice
- Six months for partners
- Two versions in parallel when needed

## The relaunch
- Saved cards return after the penetration test
- Egress restriction closed before launch

Source: [@api-handbook-12-7]

Note:
The six-month notice is a promise to partners that costs us running two versions in parallel. The relaunch condition is the one open item of the threat model, tracked by the readiness review.

---

<!-- layout: closing -->
# Written contracts, safe retries, no card data
Questions and next steps
