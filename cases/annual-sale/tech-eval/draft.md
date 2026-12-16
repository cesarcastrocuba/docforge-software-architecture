# Technology Evaluation: Removing Contention in Order Placement

2026-11-06
<a id="sec-context_and_question"></a>

# Context and Question

During last year's annual sale, checkout latency rose from under a second to eight seconds within ten minutes of opening, and errors reached twelve percent [1]. Last year's peak was about 500 placements per second; the business plans for three times that, about 1,500, with a placement p99 of 800 milliseconds [1]. The question is how order placement removes the limit it hit, before the sale in January.

The evaluation is written for the head of engineering, who decides, and for the ordering, catalogue and platform teams, who will build and run the result. It compares design options, not products. It follows the handbook's rule for performance work: measure first, then change the largest contributor [2].

This document follows Multi-criteria decision analysis (MCDA) and [ISO/IEC 25010:2023](https://www.iso.org/standard/78176.html). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-options"></a>

# Evaluated Options

- **Larger database server.** Move the ordering database to a server with more cores and memory. No code changes.
- **Asynchronous placement.** Accept each order into a queue and place it later, answering the customer before the order exists [1].
- **Cached stock levels.** Read and decrement stock in a cache for the length of the sale, and reconcile with the database afterwards.
- **Partitioned numbers and sharded stock rows.** Replace the global order-number sequence with per-partition generation, and split each popular item's stock row into several rows that are decremented independently [1].

<a id="sec-criteria_and_weights"></a>

# Criteria and Weights

The weights and scores are a judgement for this example, following the handbook's trade-offs; they are illustrative [3].

- **Removes the measured contention (30%, performance efficiency):** whether the option removes the limit the profile found, rather than moving it.
- **Order number in the acknowledgment (20%, functional suitability):** whether the customer still receives an order number at once, as the acknowledgment objective requires [4].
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
| Run cost | 2: the largest server class for the whole year | 4: a queue and consumers | 4: a cache cluster for the sale | 4: no new infrastructure |

<a id="sec-evidence"></a>

## Evidence

The scores rest on two pieces of evidence. The first is the profile of last year's sale, read from the traces and database statistics that the observability work made available [5]. The second is a prototype of the recommended option in the performance environment. The figures are illustrative [3].

| Measure | Last year's sale profile | Prototype at 1,500 per second |
| :--- | :--- | :--- |
| Share of placement time spent waiting for locks | About 60% at the peak minute | Under 5% |
| Hottest lock | The order-number sequence | None above 1% of placement time |
| Second hottest | Stock rows of the ten best-selling items | Spread across shards |
| Database CPU at the peak minute | About 45% | About 55% |
| Placement p99 | 8 seconds | 610 milliseconds |

The database CPU was below half at the worst minute. The limit was lock contention on the order-number sequence and on popular stock rows, which a faster machine does not remove [1].

<a id="sec-sensitivity_analysis"></a>

# Sensitivity Analysis

Partitioned numbers and sharded stock rows lead because they are the only option that removes the measured contention while keeping the order number in the acknowledgment and protecting scarce items. A larger server would lead only if change effort carried about 40% of the weight or more, which would mean choosing the easiest change over one that reaches the target.

| Weighting | Larger server | Asynchronous | Cached stock | Partitions and shards |
| :--- | ---: | ---: | ---: | ---: |
| Base weights | 3.50 | 2.55 | 2.85 | 4.35 |
| Equal weights | 3.60 | 2.60 | 3.20 | 4.20 |
| Change effort doubled to 30% | 3.76 | 2.45 | 3.05 | 4.11 |
| Change effort at 40% | 3.99 | 2.34 | 3.14 | 3.98 |
| Overselling given no weight | 3.00 | 2.40 | 3.47 | 4.47 |

Even where a larger server ties on score, it does not reach the target: its score for the contention criterion is the lowest on the scale, and the prototype shows that the database was not short of CPU. A score does not overrule a measured limit.

<a id="sec-recommendation"></a>

# Recommendation

Adopt **partitioned order numbers and sharded stock rows**. Order numbers are generated per partition, with the partition in the number so that numbers stay unique and cannot be enumerated in order. The stock row of each item on the sale's best-seller list is split into several rows; a placement decrements one shard chosen by the order identifier and moves to another shard when one runs out, and a job rebalances the shards every minute. The other items keep one stock row.

Asynchronous placement is rejected for the reason the handbook gives: it would delay the order number and break the acknowledgment objective [1]. Cached stock is rejected because overselling scarce items is the outcome the business most wants to avoid.

<a id="sec-risks"></a>

# Risks and Mitigations

| Risk | Mitigation |
| :--- | :--- |
| An item not on the best-seller list becomes hot during the sale | Merchandising gives the final list two weeks before; the runbook can shard one more item in minutes |
| A shard runs out while others have stock, and a customer is refused | The placement tries the next shard before refusing; the rebalancing job runs every minute |
| Order numbers no longer increase in time across partitions | Support and finance sort by placement time, not by number; agreed with both before the change |
| The change introduces a defect close to the sale | Both changes go live six weeks before the sale and run through the nightly peak mix |
| Contention moves to another resource | The stress test at three times peak profiles locks again; the capacity model is updated from it |

<a id="sec-decision"></a>

# Decision and Next Steps

The head of engineering is asked to approve partitioned order numbers and sharded stock rows. Next: the ordering team implements per-partition numbers, the catalogue team implements stock shards and the rebalancing job, merchandising confirms the best-seller list, and the readiness review checks both changes in the stress test at three times last year's peak [1]. The evaluation is reopened if a sale's target needs more than one database can serve after contention is removed, which the capacity model will show first.

<a id="sec-references"></a>

# References

The handbook passages cited above. The readiness review checks the result before the sale.

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 19.6: Preparing checkout for the annual sale*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch19-performance-concurrency.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 19.1.5: Capacity models*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch19-performance-concurrency.qmd
3. DocForge software architecture examples (2026). *Annual sale case: illustrative assumptions (cases/annual-sale/assumptions.yaml)*.
4. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.7: Reference figures and case index*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/appendices/appendix-a-worked-cases.qmd
5. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 20.6: Making order placement observable*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch20-observability-operability.qmd
