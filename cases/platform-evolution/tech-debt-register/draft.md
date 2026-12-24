---
title: "Technical Debt Register: The Order Service"
subtitle: "The items the evolution programme repays first, with principal and interest"
doc_type: "tech-debt-register"
system: "Order service and its returns module"
unit: "person-days"
period: "month"
version: "1.0.0"
status: "Approved"
owner: "Ordering team's software architect"
language: "en"
date: "2026-12-09"
data:
  items: "data/items.yaml"
document_control:
  version: "1.0.0"
  status: "Approved"
  owner: "Ordering team's software architect"
  reviewers:
    - "Pricing team lead"
    - "Fulfilment team lead"
    - "Platform team lead"
  approvers:
    - "Architecture forum"
  history:
    - version: "1.0.0"
      date: "2026-12-09"
      author: "Ordering team's software architect"
      changes: "Register classified by kind, cause and interest at the start of the evolution programme"
---

# Context and Scope {#sec-context}

Two years after the rebuild, lead time on the Order service had crept up from one to three days and the debt register held forty items [@evo-handbook-23-6]. The evolution programme asked for the register to be classified by kind, cause and interest, so that hotspots are paid down before features land in them [@evo-handbook-23-6].

Of the forty items, fourteen are architectural, eighteen are code-level, concentrated in returns and pricing, and eight are in tests and tooling [@evo-handbook-23-6]. This document records the twelve items the programme acts on: the nine rated high-interest, because they slow changes the roadmap needs within two quarters, and three that the teams pay down as capacity allows. The remaining twenty-eight items stay in the team backlogs with the same fields.

Debt is found in retrospectives, architecture reviews, incident postmortems and the quarterly hotspot report. Principal is the effort to repay an item now and interest the extra effort it costs each month while it stays, both in person-days estimated by the team that owns the item [@evo-assumptions].

<!-- standards -->

# Debt Summary {#sec-summary}

The nine high-interest items cost the teams between two and four person-days a month each. Three of them sit in the code that marketplace returns will touch, TD-02, TD-03 and TD-04, and work on them starts first [@evo-handbook-23-6]. The audit of old consumers, TD-09, ends before them because it is small and already under way.

<!-- debt-summary -->

Most of the deliberate debt was prudent: shortcuts taken knowingly for the first release, such as the single-provider payment settings. The reckless items were not noticed until they hurt, and all of them are in the legacy returns module or in records nobody wrote.

<!-- debt-quadrant -->

# Debt Register {#sec-register}

The register is ranked by interest, highest first, because the debt that costs most to keep is considered first. The order of the work also depends on the roadmap, as the repayment plan shows.

<!-- debt-register -->

# Technical Debt Items {#sec-items}

Each item follows the technical debt item template: name, description, consequences, remediation approach and reporter or assignee.

<!-- debt-items -->

# Repayment Plan {#sec-repayment}

Fifteen percent of each iteration goes to debt, and the pricing cycle has a dedicated initiative [@evo-handbook-23-6]. The items map to the work packages of the roadmap in this case:

| Items | Work package | Approach |
| --- | --- | --- |
| TD-02, TD-03, TD-04 | WP-07, WP-08 | Characterization tests for eligibility, refund and status rules, then replacement behind flags with a parallel run |
| TD-05 | WP-05 | Pricing port by branch by abstraction; old interface removed |
| TD-06 | WP-04 | Second provider behind the payment port, routed by market |
| TD-07 | WP-09 | Central migration off the internal HTTP client |
| TD-08 | WP-10 | Sunset of order events version 1 |
| TD-01 | WP-02 | The missing field in the event, then a fitness function that forbids the call |
| TD-09 | Action AI-05 of the postmortem | Audit, and an inbox where it is missing |
| TD-10, TD-11, TD-12 | None | Repaid by the owning team from the fifteen percent when an iteration has room |

: Debt items and the roadmap work packages that repay them {#tbl-repayment}

Returns are replaced incrementally, not rewritten. A rewrite was estimated at five months with a freeze on returns features while marketplace sellers waited, and with the risk of losing rules known only to the old code [@evo-handbook-23-6].

# Governance and Review {#sec-governance}

The architecture forum accepts new deliberate debt and reviews the register each month with lead time, change failure rate and fitness-function results [@evo-handbook-23-6]. New items arrive at about two a month, which the team treats as normal: the register makes the cost of shortcuts visible; it is not meant to reach zero [@evo-handbook-23-6]. The programme's exit measure is no high-interest item older than a quarter.

The nine high-interest items hold 77 person-days of principal and cost 26 person-days a month. If all nine were repaid today, they would pay for themselves in about three months, which is the argument the forum used for the fifteen percent. Interest is an estimate by the owning team, so the forum compares it once a quarter with the lead time of the changes that touched the item, and corrects it where the two disagree.
