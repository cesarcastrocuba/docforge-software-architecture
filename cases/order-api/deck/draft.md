# Contracts five kinds of consumer can build on

*The Order API, its events and the saved-card relaunch*

Ordering team · 2024-07-08
# Contracts five kinds of consumer can build on

<sub>CONTRACT REVIEW · ORDERING</sub>

The Order API, its events and the saved-card relaunch

<details>
<summary>Speaker notes</summary>

Three parts: what is wrong with the edge of the service today, the two contracts that replace it, and how saved cards come back without the flaw that withdrew them.

</details>

<sub>WHY NOW</sub>

## The old API has grown for eight years without a contract

### Requests

- Up to six calls for one goal
- A partner loop of 40,000 calls a night
- Retries can create a second order

### Confirmation

- Ordering calls three systems in turn
- A slow warehouse delays every order
- A Loyalty failure rolls the order back

### Saved cards

- Partial card data was stored
- Ownership was checked only in the storefront
- Withdrawn after a penetration test

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 12.7: Designing the Order API*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch12-api-design.qmd

<details>
<summary>Speaker notes</summary>

The confirmation chain and the saved-card flaw are described in the handbook's messaging and security chapters. The common cause is the same: behaviour nobody wrote down, so nothing checked it.

</details>

## The Order API

Requests as resources, with promises written down

<sub>API STYLE</sub>

## Resources for everyone, a query API only for mobile screens

| Criterion | Resources + mobile query API | One query API | Remote procedures |
|:--- |:--- |:--- |:--- |
| Partners can page and cache | Yes | Hard | No standard |
| Evolves inside a version | Yes, diffed in the build | Yes | Grows by new operations |
| Verdict | Chosen | Rejected | Rejected |

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 12.7: Designing the Order API*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch12-api-design.qmd

<details>
<summary>Speaker notes</summary>

ADR-0003. Placement is a long-running operation: 202 Accepted with the order and its status, a Location header and a Retry-After hint of two seconds. Every POST needs an Idempotency-Key, stored for 24 hours. The major version is in the path, and a version is retired with six months' notice.

</details>

<sub>WHAT CONSUMERS GET</sub>

## Every goal in at most two calls, with promises written down

### Placement

- 99% within 2 seconds at 500 per second

### Reads

- 99% of single-order reads within 300 ms

### Partners

- 500 tracking updates in one call
- 50 requests per second each

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 12.7: Designing the Order API*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch12-api-design.qmd

<details>
<summary>Speaker notes</summary>

Each consumer team prototyped against the mock server before implementation. The partner team found that tracking numbers were missing from the shipped-orders representation, and they were added before any code was written. The partner whose loop makes 40,000 calls a night will need about eighty.

</details>

## Order events

Changes as events that carry the order's state

<sub>EVENTS</sub>

## Events carry state, so nobody calls back at peak

| Criterion | Event-carried state | Thin events + callbacks | Synchronous chain (today) |
|:--- |:--- |:--- |:--- |
| Extra reads at peak | None | About 2,000/s | None |
| Replay reads | Order as confirmed | Today's order | No replay |
| Subscriber down | Confirmed | Confirmed | Delayed or rolled back |
| Verdict | Chosen | Rejected | Replaced |

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 14.7: Event design for order confirmation*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch14-messaging-events.qmd

<details>
<summary>Speaker notes</summary>

OrderConfirmed carries the customer reference, never the e-mail address, the lines, totals and address, and no payment details. Schemas are Avro with full compatibility, checked in the producer's build. Delivery is at least once, so every consumer keeps an inbox or a version check and is tested with a fixture that delivers each message twice.

</details>

## Saved cards, safely

The feature that failed a penetration test, redesigned

<sub>THREAT MODEL</sub>

## Eleven threats, each a test; card numbers never enter our systems

### Design

- Hosted fields: tokens only
- Ownership check in every use case
- Audit log of every add, use and removal

### Verification

- Generated access-control tests
- Token redaction tested in the pipeline
- Penetration test will target the old flaw

### Still open

- Egress restriction for the provider SDK
- Owned by the platform team

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 18.8: Securing saved payment methods*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch18-secure-software-design.qmd

<details>
<summary>Speaker notes</summary>

STRIDE per element on a data-flow diagram with four trust boundaries. Four abuse cases go into the backlog with negative tests. One of them replays the token of a removed method; the team works through it before the relaunch. Storing encrypted card numbers ourselves was rejected because it would bring the Payment component into card-data obligations far beyond the benefit.

</details>

<sub>DECISION</sub>

## We ask you to endorse three things today

### The contracts

- ORDER-API-v1 and ORDER-EVENTS-v1, approved on 5 July, as the only way in
- Breaking changes only with a new version

### The retirement notice

- Six months for partners
- Two versions in parallel when needed

### The relaunch

- Saved cards return after the penetration test
- Egress restriction closed before launch

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 12.7: Designing the Order API*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch12-api-design.qmd

<details>
<summary>Speaker notes</summary>

The six-month notice is a promise to partners that costs us running two versions in parallel. Saved cards are not part of the release on 15 July. They follow in the autumn, once the penetration test has passed and the one open item of the threat model, the egress restriction, is closed.

</details>

## Both contracts take effect with the first release

Next: consumer contract tests in every build; penetration test of saved cards in October
