# Checkout is ready for three times last year's peak, on five conditions

*Readiness for the annual sale: what changed, what was tested, what is left*

Ordering team · 2025-12-15
# Checkout is ready for three times last year's peak, on five conditions

<sub>SALE READINESS · CHECKOUT</sub>

Readiness for the annual sale: what changed, what was tested, what is left

<details>
<summary>Speaker notes</summary>

Three parts: what went wrong last year, what we changed and how we tested it, and the five conditions that must close before the sale opens.

</details>

<sub>LAST YEAR</sub>

## Last year, checkout slowed eightfold in ten minutes

### The symptom

- Under 1 s to 8 s
- Errors reached 12%

### The diagnosis

- Took three hours
- Logs were free text
- Traces stopped at the broker

### The cause

- Lock waits, not CPU
- One order-number sequence
- A few hot stock rows

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 19.6: Preparing checkout for the annual sale*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch19-performance-concurrency.qmd

<details>
<summary>Speaker notes</summary>

We replayed that hour with the real orders. Placement spent most of its time waiting for locks while the database had spare CPU, so a larger server would not have helped. The nightly test at the same rate had passed because it spread the orders evenly over the catalogue.

</details>

## What we changed

Contention, budgets, capacity and telemetry

<sub>CONTENTION</sub>

## Partitioned numbers and sharded stock rows remove the limit where it arises

| Criterion | Larger server | Asynchronous placement | Cached stock | Partitions and shards |
|:--- |:--- |:--- |:--- |:--- |
| Removes lock waits | No | Partly | Partly | Yes |
| Order number at once | Yes | No | Yes | Yes |
| No overselling | Yes | Later | No | Yes, with rebalancing |
| Verdict | Rejected | Rejected | Rejected | Chosen |

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 19.6: Preparing checkout for the annual sale*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch19-performance-concurrency.qmd

<details>
<summary>Speaker notes</summary>

The technology evaluation scores the four options. Asynchronous placement would absorb any burst but delays the order number and breaks the acknowledgment objective. Cached stock risks overselling scarce campaign items, the outcome the business most wants to avoid.

</details>

<sub>BUDGETS AND CAPACITY</sub>

## Every millisecond of the objective has an owner

### Budgets

- The p99 objective, split by component
- Each checked on every merge

### Capacity

- 25 ms of database time per order
- 12 instances, 6 connections each

### Telemetry

- Traces sampled to fit a budget
- Slow and failed requests always kept

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 19.1.5: Capacity models*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch19-performance-concurrency.qmd

<details>
<summary>Speaker notes</summary>

The budgets: backend for frontend, API adapter, price quote, order transaction, and a margin for network and queueing. The capacity model predicted the connection need within ten percent of what the stress test measured.

</details>

## How we tested it

Stress, soak, faults and a game day

<sub>EVIDENCE</sub>

## The stress test reached the sale target with room to spare

### Stress

- 1,500 placements per second
- p99 of 640 ms
- Saved carts and the assistant in the mix

### Soak and shedding

- Eight hours, no memory growth
- History shed at the threshold

### Game day

- Faults injected unannounced
- Each found by an alert, then a trace

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 19.6: Preparing checkout for the annual sale*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch19-performance-concurrency.qmd

<details>
<summary>Speaker notes</summary>

The mix included the two features that are new in the core since last year: open cart pages that read the cart every three seconds, and the order assistant with a stand-in for the model. The game day injected a slow Pricing rule, a stalled broker partition and an exhausted pool without telling the on-call engineer which. Each was found by a burn-rate or freshness alert.

</details>

## What is left

Five conditions before the sale

<sub>PAYMENT PROVIDER</sub>

## At the provider's normal limit, customers would wait 15 minutes for a confirmation

| Opening ten minutes at the sale target | Normal limit | Temporary limit |
|:--- |:--- |:--- |
| Authorizations per second | 600 | 1,600 |
| Orders waiting at the end | 540,000 | None |
| Longest wait for confirmation | 15 minutes | Seconds |
| Queue empty again | 30 minutes later | At once |

Source: DocForge software architecture examples (2026). *Annual sale case: illustrative assumptions (cases/annual-sale/assumptions.yaml)*.

<details>
<summary>Speaker notes</summary>

The stress test ran with the simulated provider's limit switched off, to measure placement alone, so it could not show this. Order placement itself is not affected, because the customer gets the order number before the payment is authorized. Finance has asked the provider for the higher limit. The condition closes in one of two ways: the provider confirms it in writing, or the fallback is ready and signed by the head of engineering. The fallback is a longer confirmation time announced on the order page and in the e-mail, a 30-minute alert and a support briefing.

</details>

<sub>DECISION</sub>

## We ask for go with five conditions

### By 22 December

- Provider's higher limit, or the signed fallback: finance
- Final best-seller list: ordering team
- Approver for history limits: storefront team

### By 29 December

- Rate limits raised to the sale target: storefront team

### On 7 January

- Instance counts set: platform team
- Panel checks all five at 16:00

Source: DocForge software architecture examples (2026). *Annual sale case: illustrative assumptions (cases/annual-sale/assumptions.yaml)*.

<details>
<summary>Speaker notes</summary>

The rate limits are still set for one and a half times last year's traffic and would turn away about half of the customers we expect. If one condition has no evidence on 7 January, the answer is no-go. The head of engineering then moves the start of the sale or opens it with traffic capped at the gateway.

</details>

## The panel meets again on the eve of the sale

Each condition needs evidence attached by then
