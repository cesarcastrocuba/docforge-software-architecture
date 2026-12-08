---
title: "Technology Evaluation: Removing Contention in Order Placement"
doc_type: tech-eval
question: "How should order placement remove the contention that limited it at last year's sale, so that it reaches 1,500 placements per second within its objective?"
options:
  - "Larger database server"
  - "Asynchronous placement"
  - "Cached stock levels"
  - "Partitioned numbers and sharded stock rows"
scale: "1-5"
recommendation: "Partitioned numbers and sharded stock rows"
language: en
date: "2026-11-06"
data:
  scores: "data/scores.csv"
document_control:
  version: "1.1.0"
  status: "Approved"
  owner: "Ordering team's software architect"
  reviewers:
    - "Catalogue team lead"
    - "Platform team lead"
    - "Merchandising lead"
  approvers:
    - "Head of engineering"
  history:
    - version: "1.0.0"
      date: "2026-10-30"
      author: "Ordering team's software architect"
      changes: "Four options scored against the profile of last year's sale"
    - version: "1.1.0"
      date: "2026-11-06"
      author: "Ordering team's software architect"
      changes: "Profiling evidence, prototype results, sensitivity analysis, risks and the merchandising condition"
---

# Context and Question {#sec-context_and_question}

During last year's annual sale, checkout latency rose from under a second to eight seconds within ten minutes of opening, and errors reached twelve percent [@sale-handbook-19-6]. Last year's peak was about 500 placements per second; the business plans for three times that, about 1,500, with a placement p99 of 800 milliseconds [@sale-handbook-19-6]. The question is how order placement removes the limit it hit, before the sale in January.

The evaluation is written for the head of engineering, who decides, and for the ordering, catalogue and platform teams, who will build and run the result. It compares design options, not products. It follows the handbook's rule for performance work: measure first, then change the largest contributor [@sale-handbook-19-1-5].

<!-- standards -->

# Evaluated Options {#sec-options}

- **Larger database server.** Move the ordering database to a server with more cores and memory. No code changes.
- **Asynchronous placement.** Accept each order into a queue and place it later, answering the customer before the order exists [@sale-handbook-19-6].
- **Cached stock levels.** Read and decrement stock in a cache for the length of the sale, and reconcile with the database afterwards.
- **Partitioned numbers and sharded stock rows.** Replace the global order-number sequence with per-partition generation, and split each popular item's stock row into several rows that are decremented independently [@sale-handbook-19-6].

# Criteria and Weights {#sec-criteria_and_weights}

The weights and scores are a judgement for this example, following the handbook's trade-offs; they are illustrative [@sale-assumptions].

- **Removes the measured contention (30%, performance efficiency):** whether the option removes the limit the profile found, rather than moving it.
- **Order number in the acknowledgment (20%, functional suitability):** whether the customer still receives an order number at once, as the acknowledgment objective requires [@swa-handbook-a7].
- **No overselling of scarce items (25%, functional suitability):** whether a campaign item can be sold more times than it is in stock. The business named this the outcome it most wanted to avoid [@sale-handbook-19-6].
- **Change effort before the sale (15%, maintainability):** the work to build, test and stress the option in the weeks available.
- **Run cost at the sale (10%, cost):** the extra infrastructure cost on the day.

# Scoring Matrix {#sec-scoring_matrix}

<!-- tech-eval-matrix -->

## Why each option scored as it did {#sec-score_rationale}

| Criterion | Larger server | Asynchronous placement | Cached stock | Partitions and shards |
| :--- | :--- | :--- | :--- | :--- |
| Removes the contention | 1: a faster machine does not remove lock waits on one row | 3: absorbs bursts, but the consumers still contend on the same rows | 2: removes stock contention, not the sequence | 5: removes both where they arise |
| Order number at once | 5: unchanged | 1: the order and its number come later | 5: unchanged | 5: a number per partition, still unique |
| No overselling | 5: unchanged | 3: stock checked later; customers learn of a failure afterwards | 1: the cache and the database disagree under load | 4: a shard can run out while another has stock; handled by rebalancing |
| Change effort | 5: an infrastructure change | 2: new flow, new customer messages, new failure modes | 4: a cache and a reconciliation job | 3: two focused code changes and a rebalancing job |
| Run cost | 2: the largest server class for the whole year | 4: a queue and consumers | 4: a cache cluster for the sale | 4: no new infrastructure |

## Evidence {#sec-evidence}

The scores rest on two pieces of evidence. The first is the profile of last year's sale, read from the traces and database statistics that the observability work made available [@sale-handbook-20-6]. The second is a prototype of the recommended option in the performance environment. The figures are illustrative [@sale-assumptions].

| Measure | Last year's sale profile | Prototype at 1,500 per second |
| :--- | :--- | :--- |
| Share of placement time spent waiting for locks | About 60% at the peak minute | Under 5% |
| Hottest lock | The order-number sequence | None above 1% of placement time |
| Second hottest | Stock rows of the ten best-selling items | Spread across shards |
| Database CPU at the peak minute | About 45% | About 55% |
| Placement p99 | 8 seconds | 610 milliseconds |

The database CPU was below half at the worst minute. The limit was lock contention on the order-number sequence and on popular stock rows, which a faster machine does not remove [@sale-handbook-19-6].

# Sensitivity Analysis {#sec-sensitivity_analysis}

Partitioned numbers and sharded stock rows lead because they are the only option that removes the measured contention while keeping the order number in the acknowledgment and protecting scarce items. A larger server would lead only if change effort carried about 40% of the weight or more, which would mean choosing the easiest change over one that reaches the target.

| Weighting | Larger server | Asynchronous | Cached stock | Partitions and shards |
| :--- | ---: | ---: | ---: | ---: |
| Base weights | 3.50 | 2.55 | 2.85 | 4.35 |
| Equal weights | 3.60 | 2.60 | 3.20 | 4.20 |
| Change effort doubled to 30% | 3.76 | 2.45 | 3.05 | 4.11 |
| Change effort at 40% | 3.99 | 2.34 | 3.14 | 3.98 |
| Overselling given no weight | 3.00 | 2.40 | 3.47 | 4.47 |

Even where a larger server ties on score, it does not reach the target: its score for the contention criterion is the lowest on the scale, and the prototype shows that the database was not short of CPU. A score does not overrule a measured limit.

# Recommendation {#sec-recommendation}

Adopt **partitioned order numbers and sharded stock rows**. Order numbers are generated per partition, with the partition in the number so that numbers stay unique and cannot be enumerated in order. The stock row of each item on the sale's best-seller list is split into several rows; a placement decrements one shard chosen by the order identifier and moves to another shard when one runs out, and a job rebalances the shards every minute. The other items keep one stock row.

Asynchronous placement is rejected for the reason the handbook gives: it would delay the order number and break the acknowledgment objective [@sale-handbook-19-6]. Cached stock is rejected because overselling scarce items is the outcome the business most wants to avoid.

# Risks and Mitigations {#sec-risks}

| Risk | Mitigation |
| :--- | :--- |
| An item not on the best-seller list becomes hot during the sale | Merchandising gives the final list two weeks before; the runbook can shard one more item in minutes |
| A shard runs out while others have stock, and a customer is refused | The placement tries the next shard before refusing; the rebalancing job runs every minute |
| Order numbers no longer increase in time across partitions | Support and finance sort by placement time, not by number; agreed with both before the change |
| The change introduces a defect close to the sale | Both changes go live six weeks before the sale and run through the nightly peak mix |
| Contention moves to another resource | The stress test at three times peak profiles locks again; the capacity model is updated from it |

# Decision and Next Steps {#sec-decision}

The head of engineering is asked to approve partitioned order numbers and sharded stock rows. Next: the ordering team implements per-partition numbers, the catalogue team implements stock shards and the rebalancing job, merchandising confirms the best-seller list, and the readiness review checks both changes in the stress test at three times last year's peak [@sale-handbook-19-6]. The evaluation is reopened if a sale's target needs more than one database can serve after contention is removed, which the capacity model will show first.

# References {#sec-references}

The handbook passages cited above. The readiness review checks the result before the sale.
