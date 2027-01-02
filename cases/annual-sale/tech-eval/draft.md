# Technology Evaluation: Removing Contention in Order Placement

2025-11-06
<a id="sec-context_and_question"></a>

# Context and Question

During last year's annual sale, checkout latency rose from under a second to eight seconds within ten minutes of opening, and errors reached twelve percent [1]. Last year's peak was about 500 placements per second; the business plans for three times that, about 1,500, with a placement p99 of 800 milliseconds [1]. The question is how order placement removes the limit it hit, before the sale on 8 January.

The evaluation is written for the head of engineering, who decides, and for the ordering, catalogue and platform teams, who will build and run the result. It compares design options, not products. It follows the handbook's rule for performance work: measure first, then change the largest contributor [2].

Only the contention inside order placement is in scope. The payment provider authorizes fewer payments per second than the sale's target [3]. Authorization happens after the customer has the order number, so that limit does not slow placement; the readiness review deals with it.

This document follows Multi-criteria decision analysis (MCDA) and [ISO/IEC 25010:2023](https://www.iso.org/standard/78176.html). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-options"></a>

# Evaluated Options

- **Larger database server.** Move the ordering database to a server with more cores and memory. The code stays as it is.
- **Asynchronous placement.** Accept each order into a queue and place it later, answering the customer before the order exists [1].
- **Cached stock levels.** Read and decrement stock in a cache for the length of the sale, and reconcile with the database afterwards.
- **Partitioned numbers and sharded stock rows.** Replace the global order-number sequence with per-partition generation, and split each popular item's stock row into several rows that are decremented independently [1].

<a id="sec-criteria_and_weights"></a>

# Criteria and Weights

The weights and scores are a judgement for this example, following the handbook's trade-offs; they are illustrative [4].

- **Removes the measured contention (30%, performance efficiency):** whether the option removes the limit the profile found, rather than moving it.
- **Order number in the acknowledgment (20%, functional suitability):** whether the customer still receives an order number at once, as the acknowledgment objective requires [5].
- **No overselling of scarce items (25%, functional suitability):** whether a campaign item can be sold more times than it is in stock. The business named this the outcome it most wanted to avoid [1].
- **Change effort before the sale (15%, maintainability):** the work to build, test and stress the option in the weeks available.
- **Run cost at the sale (10%, cost):** the extra infrastructure cost on the day.

<a id="sec-scoring_matrix"></a>

# Scoring Matrix

| Criterion | Group | Weight | Larger database server | Asynchronous placement | Cached stock levels | Partitioned numbers and sharded stock rows |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| Removes the measured contention | Performance Efficiency | 30% | 1 | 3 | 2 | 5 |
| Order number in the acknowledgment | Functional Suitability | 20% | 5 | 1 | 5 | 5 |
| No overselling of scarce items | Functional Suitability | 25% | 5 | 3 | 1 | 4 |
| Change effort before the sale | Maintainability | 15% | 5 | 2 | 4 | 3 |
| Run cost at the sale | Cost | 10% | 2 | 4 | 4 | 4 |
| **Weighted Total** |  |  | 3.50 | 2.55 | 2.85 | **4.35** |
| **Rank** |  |  | 2 | 4 | 3 | **1** |

<a id="sec-score_rationale"></a>

## Why each option scored as it did

| Criterion | Larger server | Asynchronous placement | Cached stock | Partitions and shards |
| :--- | :--- | :--- | :--- | :--- |
| Removes the contention | 1: a faster machine does not remove lock waits on one row | 3: absorbs bursts, but the consumers still contend on the same rows | 2: removes stock contention, not the sequence | 5: removes both where they arise |
| Order number at once | 5: unchanged | 1: the order and its number come later | 5: unchanged | 5: a number per partition, still unique |
| No overselling | 5: unchanged | 3: stock checked later; customers learn of a failure afterwards | 1: the cache and the database disagree under load | 4: a shard can run out while another has stock; handled by rebalancing |
| Change effort | 5: an infrastructure change | 2: new flow, new customer messages, new failure modes | 4: a cache and a reconciliation job | 3: two focused code changes and a rebalancing job |
| Run cost | 2: the largest server class for the whole year | 4: a queue and consumers | 4: a cache cluster for the sale | 4: more application instances for the day, as in every option |

<a id="sec-evidence"></a>

## Evidence

The scores rest on two pieces of evidence. The first is a replay of last year's peak hour. The traces of that day stopped at the broker and the logs were unstructured [1], so they could not show where the time went. The orders themselves were in the database, with their items and times. The team replayed them against last year's version of the code in the performance environment, with today's instrumentation. The second is a prototype of the recommended option in the same environment. The figures are illustrative [4].

| Measure | Replay of last year's peak, 500 per second | Prototype at 1,500 per second |
| :--- | :--- | :--- |
| Share of placement time spent waiting for locks | About 60% at the peak minute | Under 5% |
| Hottest lock | The counter row of the order-number sequence | None above 1% of placement time |
| Second hottest | Stock rows of the ten best-selling items | Spread across shards |
| Database CPU at the peak minute | About 25% | About 55% |
| Placement p99 | 8 seconds | 610 milliseconds |

The database had three quarters of its CPU free at the worst minute. The limit was lock contention on the order-number sequence and on popular stock rows, which a faster machine does not remove [1].

<a id="sec-nightly_test"></a>

## Why the nightly test had passed

The nightly test had run at 500 placements per second without trouble until the day before the sale. The replay explains the difference, which was the mix of items and not the rate [4].

1. Each placement locks the stock rows of its items, then the counter row that gives order numbers without gaps, and holds both until it commits. The counter is held for about 1.5 milliseconds, so it can serve about 650 orders per second. A stock row is held for about 8 milliseconds, so it can serve about 125. At an even 500 orders per second both keep up.
2. The nightly test drew items evenly from the whole catalogue, so two orders rarely wanted the same stock row.
3. The real orders were not even. Arrivals averaged 500 per second over the peak minute but reached 700 in its worst seconds, more than the counter can serve. Every order then queued for the counter, up to 60 at a time, the size of the connection pool. That is a wait of up to 90 milliseconds.
4. An order waiting for the counter already holds its stock rows. The hold of a stock row grew from 8 to about 100 milliseconds, and the row could then serve about 10 orders per second. One order in five contained one of the same ten items, and the hottest was in 8% of orders: 56 per second at that moment.
5. The queue for that row grew by more than 40 orders per second, each with a database connection. Within about two seconds the pool was full of them, and orders for any other item had to wait as well. Customers and clients tried again after a timeout, which kept the load up when the burst was over. Checkout as a whole slowed to eight seconds.

Two limits that each looked safe alone had failed together. The nightly test now draws its items from the distribution of last year's sale and its arrivals from the same recording, bursts included.

<a id="sec-sensitivity_analysis"></a>

# Sensitivity Analysis

Partitioned numbers and sharded stock rows lead because they are the only option that removes the measured contention while keeping the order number in the acknowledgment and protecting scarce items. A larger server would lead only if change effort carried a little more than 40% of the weight, which would mean choosing the easiest change over one that reaches the target.

| Weighting | Larger server | Asynchronous | Cached stock | Partitions and shards |
| :--- | ---: | ---: | ---: | ---: |
| Base weights | 3.50 | 2.55 | 2.85 | 4.35 |
| Equal weights | 3.60 | 2.60 | 3.20 | 4.20 |
| Change effort doubled to 30% | 3.76 | 2.45 | 3.05 | 4.11 |
| Change effort at 40% | 3.94 | 2.39 | 3.19 | 3.95 |
| Overselling given no weight | 3.00 | 2.40 | 3.47 | 4.47 |

Even where a larger server ties on score, it does not reach the target: its score for the contention criterion is the lowest on the scale, and the replay shows that the database was not short of CPU.

<a id="sec-recommendation"></a>

# Recommendation

Adopt **partitioned order numbers and sharded stock rows**.

**Order numbers.** Each application instance takes a partition when it starts and reserves numbers in blocks. The partition is part of the number, as in `HL-2601-07-48213`, so numbers stay unique without a shared counter. This adds a segment to the present form, `HL-2511-0941207`. The prefix and the month stay in front, and partners and the contact centre's tools treat the number as text, so the longer form needs no change on their side [4]. An instance that stops leaves the rest of its block unused, so the series has gaps. Finance confirmed that this is acceptable, because invoices have their own numbering. A number can still be guessed; what protects an order is the ownership check in the Order API, not its number. A number derived from the order's opaque identifier would need no partitions and could not be guessed; it is postponed, because it would drop the month, by which support searches and finance groups its reports, and changing that before the sale would add work for four other teams.

**Stock rows.** The ordering team owns these rows. They hold Ordering's sellable count, a copy that lets placement refuse a sold-out item at once; the stock itself belongs to Inventory, which reserves the units after the order is placed. The count of each item on the best-seller list is split over eight rows. [Figure 1](#fig-shards) shows a placement that finds its first shard empty. The other items keep one row.

<a id="fig-shards"></a>

![Order placement starts a transaction and inserts the order with number HL-2601-07-48213 from its own partition. It tries to take one unit from shard 5 of the item, chosen from the order identifier; no row is updated because the shard is empty. It takes one unit from shard 6 and one row is updated. It writes the outbox row and commits. Only the row of shard 6 was locked.](draft_files/diagram-1.svg)

Figure 1. Sequence diagram: Placing an order for a best-selling item

- **Number of shards.** A placement holds its stock row for about eight milliseconds, so one row serves about 125 orders per second. The headline item of this year's sale is expected in one order in five, up to 300 per second at the peak, and needs at least three rows; eight leave room for an uneven spread [4].
- **No false refusals.** If no single shard covers the quantity, the placement locks all eight from the first to the last and takes units from several. It refuses the order only when the eight together are not enough. Every placement takes these locks in the same order, items first and then shards, so two placements can never deadlock. They can still wait for each other on a shard, for the few milliseconds that one of them holds it.
- **Rebalancing.** A job evens out the shards every minute, in small transactions, so that few orders need a second attempt.
- **Updates from Inventory.** Inventory's `StockLevelChanged` events correct the sellable count as before; for a sharded item the change is spread over its eight rows in one transaction.
- **No other reader.** The product page and the warehouse feed keep using Inventory's events. They never read the shards, so their number can change without anyone outside Ordering noticing.

Asynchronous placement is rejected for the reason the handbook gives: it would delay the order number and break the acknowledgment objective [1]. Cached stock is rejected because overselling scarce items is the outcome the business most wants to avoid.

<a id="sec-risks"></a>

# Risks and Mitigations

| Risk | Mitigation |
| :--- | :--- |
| An item not on the best-seller list becomes hot during the sale | Merchandising gives the final list two weeks before; the runbook can shard one more item in minutes |
| A shard runs out while others have stock, and a customer is refused | The placement tries every shard before refusing; the rebalancing job runs every minute |
| Order numbers no longer increase in time and have gaps | Support and finance sort by placement time, not by number; agreed with both before the change |
| The change introduces a defect close to the sale | Both changes go live by 4 December, after the November campaign and five weeks before the sale, and run in the nightly mix from then on |
| Contention moves to another resource | The stress test at three times peak profiles locks again; the capacity model is updated from it |

<a id="sec-decision"></a>

# Decision and Next Steps

The head of engineering is asked to approve partitioned order numbers and sharded stock rows. Next: the ordering team implements per-partition numbers, stock shards and the rebalancing job, merchandising confirms the best-seller list, and the readiness review checks both changes in the stress test at three times last year's peak [1]. The evaluation is reopened if a sale's target needs more than one database can serve after contention is removed, which the capacity model will show first.

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 19.6: Preparing checkout for the annual sale*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch19-performance-concurrency.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 19.1.5: Capacity models*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch19-performance-concurrency.qmd
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 1.6: Framing the architecture of the Order service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch01-software-architecture-foundations.qmd
4. DocForge software architecture examples (2026). *Annual sale case: illustrative assumptions (cases/annual-sale/assumptions.yaml)*.
5. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.7: Reference figures and case index*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
