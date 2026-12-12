# Checkout is ready for three times last year's peak, on three conditions

*Readiness for the annual sale: what changed, what was tested, what is left*

Ordering team · 2026-12-15
# Checkout is ready for three times last year's peak, on three conditions

<sub>SALE READINESS · CHECKOUT</sub>

Readiness for the annual sale: what changed, what was tested, what is left

<details>
<summary>Speaker notes</summary>

Three parts: what went wrong last year, what we changed and how we tested it, and the three conditions that must close before the sale opens.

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

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 19.6: Preparing checkout for the annual sale*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch19-performance-concurrency.qmd

<details>
<summary>Speaker notes</summary>

The profile, read afterwards, showed that placement spent most of its time waiting for locks at the peak minute while the database had spare CPU. That is why a larger server was never the answer.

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

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 19.6: Preparing checkout for the annual sale*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch19-performance-concurrency.qmd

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

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 19.1.5: Capacity models*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch19-performance-concurrency.qmd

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

### Soak and shedding

- Eight hours, no memory growth
- History shed at the threshold

### Game day

- Faults injected unannounced
- Each found by an alert, then a trace

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 19.6: Preparing checkout for the annual sale*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch19-performance-concurrency.qmd

<details>
<summary>Speaker notes</summary>

The game day injected a slow Pricing rule, a stalled broker partition and an exhausted pool without telling the on-call engineer which. Each was found by a burn-rate or freshness alert.

</details>

## What is left

Three conditions before the sale

<sub>DECISION</sub>

## We ask for go with three conditions

### Switches

- Named approver for history limits
- Storefront team, by 22 December

### Hot items

- Final best-seller list from merchandising
- Catalogue team, by 22 December

### Capacity

- Instances set the day before
- Platform team, on 7 January

Source: DocForge software architecture examples (2026). *Annual sale case: illustrative assumptions (cases/annual-sale/assumptions.yaml)*.

<details>
<summary>Speaker notes</summary>

The panel meets again on 6 January. If a condition is still open, the head of engineering decides whether to cap traffic at the gateway or to move the start of the sale.

</details>

## Measured limits removed, every switch with an owner

Questions and next steps
