# Technical Debt Register: The Order Service

*The items the evolution programme repays first, with principal and interest*

2026-12-09
<a id="sec-context"></a>

# Context and Scope

Two years after the rebuild, lead time on the Order service had crept up from one to three days and the debt register held forty items [1]. The evolution programme asked for the register to be classified by kind, cause and interest, so that hotspots are paid down before features land in them [1].

Of the forty items, fourteen are architectural, eighteen are code-level, concentrated in returns and pricing, and eight are in tests and tooling [1]. This document records the twelve items the programme acts on: the nine rated high-interest, because they slow changes the roadmap needs within two quarters, and three that the teams pay down as capacity allows. The remaining twenty-eight items stay in the team backlogs with the same fields.

Debt is found in retrospectives, architecture reviews, incident postmortems and the quarterly hotspot report. Principal is the effort to repay an item now and interest the extra effort it costs each month while it stays, both in person-days estimated by the team that owns the item [2].

This document follows [Philippe Kruchten, Robert Nord and Ipek Ozkaya, Managing Technical Debt: Reducing Friction in Software Development (2019)](https://www.sei.cmu.edu/library/managing-technical-debt-reducing-friction-in-software-development), Zengyang Li, Paris Avgeriou and Peng Liang, A systematic mapping study on technical debt and its management, Journal of Systems and Software 101 (2015) and [Martin Fowler, Technical Debt Quadrant (2009)](https://martinfowler.com/bliki/TechnicalDebtQuadrant.html). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-summary"></a>

# Debt Summary

The nine high-interest items cost the teams between two and four person-days a month each. Three of them sit in the code that marketplace returns will touch, TD-02, TD-03 and TD-04, and work on them starts first [1]. The audit of old consumers, TD-09, ends before them because it is small and already under way.

<a id="tbl-debt-summary"></a>**Table 1.** Open technical debt by type

| Debt type | Open items | Principal (person-days) | Interest (person-days per month) |
| :--- | ---: | ---: | ---: |
| Architectural | 2 | 32 | 7 |
| Design | 2 | 11 | 5 |
| Code | 3 | 24 | 10 |
| Test | 1 | 8 | 1 |
| Build | 1 | 5 | 1 |
| Documentation | 1 | 2 | 0.5 |
| Infrastructure | 1 | 6 | 2 |
| Versioning | 1 | 4 | 2 |
| **Total** | **12** | **92** | **28.5** |

Most of the deliberate debt was prudent: shortcuts taken knowingly for the first release, such as the single-provider payment settings. The reckless items were not noticed until they hurt, and all of them are in the legacy returns module or in records nobody wrote.

<a id="tbl-debt-quadrant"></a>**Table 2.** Technical debt quadrant (Fowler)

|  | Reckless | Prudent |
| :--- | :--- | :--- |
| **Deliberate** |   | TD-01, TD-06, TD-07, TD-08, TD-11 |
| **Inadvertent** | TD-02, TD-03, TD-04, TD-12 | TD-05, TD-09, TD-10 |

<a id="sec-register"></a>

# Debt Register

The register is ranked by interest, highest first, because the debt that costs most to keep is considered first. The order of the work also depends on the roadmap, as the repayment plan shows.

<a id="tbl-debt-register"></a>**Table 3.** Technical debt register (principal and interest in person-days)

| ID | Name | Type | Principal | Interest per month | Status |
| :--- | :--- | :--- | ---: | ---: | :--- |
| TD-05 | Pricing interface leaks promotion internals | Architectural | 20 | 4 | In progress |
| TD-02 | Returns eligibility rules in controllers | Code | 10 | 4 | Open |
| TD-01 | Synchronous call from Fulfilment to Ordering | Architectural | 12 | 3 | In progress |
| TD-04 | Return status set from several code paths | Code | 8 | 3 | Open |
| TD-03 | Refund amount computed twice | Code | 6 | 3 | Open |
| TD-09 | Consumers written before the inbox convention | Design | 6 | 3 | In progress |
| TD-07 | Deprecated internal HTTP client | Infrastructure | 6 | 2 | Open |
| TD-06 | Single-provider settings in the Payments service | Design | 5 | 2 | Open |
| TD-08 | Order events version 1 still published | Versioning | 4 | 2 | Open |
| TD-10 | Flaky end-to-end checkout suite | Test | 8 | 1 | Open |
| TD-11 | Hand-maintained deployment manifests | Build | 5 | 1 | Open |
| TD-12 | Early decisions without records | Documentation | 2 | 0.5 | Open |

<a id="sec-items"></a>

# Technical Debt Items

Each item follows the technical debt item template: name, description, consequences, remediation approach and reporter or assignee.

## TD-05: Pricing interface leaks promotion internals

<a id="tbl-debt-td-05"></a>**Table 4.** Technical debt item TD-05

| Field | Content |
| :--- | :--- |
| Name | Pricing interface leaks promotion internals |
| Description | Callers of Pricing read promotion objects directly instead of a quote, so a change to the promotion model breaks Ordering and the storefront. |
| Consequences | A new promotion type takes three to four weeks instead of one to two, because callers must change with it. |
| Remediation approach | Introduce a pricing port that returns quotes only, move callers by branch by abstraction, add a rule against new dependencies and delete the old interface. |
| Reporter / assignee | Pricing team |
| Principal / interest | 20 person-days / 4 person-days per month |

## TD-02: Returns eligibility rules in controllers

<a id="tbl-debt-td-02"></a>**Table 5.** Technical debt item TD-02

| Field | Content |
| :--- | :--- |
| Name | Returns eligibility rules in controllers |
| Description | The rules that decide whether an item can be returned live in the HTTP controllers of the legacy returns module, mixed with request handling. |
| Consequences | Each new return rule needs changes in three controllers, and marketplace returns cannot reuse the rules. |
| Remediation approach | Pin the behaviour with characterization tests, then sprout the rules into a domain policy behind a flag and compare it with the old code on real returns. |
| Reporter / assignee | Fulfilment team |
| Principal / interest | 10 person-days / 4 person-days per month |

## TD-01: Synchronous call from Fulfilment to Ordering

<a id="tbl-debt-td-01"></a>**Table 6.** Technical debt item TD-01

| Field | Content |
| :--- | :--- |
| Name | Synchronous call from Fulfilment to Ordering |
| Description | Fulfilment calls the Order API synchronously before it creates a shipment, to read the delivery instructions that the order events do not carry. |
| Consequences | A slow Ordering slows the warehouse, and every change to the order representation needs a joint release with the fulfilment team. |
| Remediation approach | Add the delivery instructions to the OrderConfirmed event as an optional field and keep a local copy in Fulfilment; remove the call once the fitness function for synchronous calls passes. |
| Reporter / assignee | Ordering team's software architect / Fulfilment team |
| Principal / interest | 12 person-days / 3 person-days per month |

## TD-04: Return status set from several code paths

<a id="tbl-debt-td-04"></a>**Table 7.** Technical debt item TD-04

| Field | Content |
| :--- | :--- |
| Name | Return status set from several code paths |
| Description | Four code paths update the return status directly in the database, each with its own idea of a valid transition. |
| Consequences | Returns get stuck in states customer care cannot change, and every new status needs all four paths checked. |
| Remediation approach | Introduce a Return aggregate with its state machine and route every change through it, as was done for orders. |
| Reporter / assignee | Customer care systems team / Fulfilment team |
| Principal / interest | 8 person-days / 3 person-days per month |

## TD-03: Refund amount computed twice

<a id="tbl-debt-td-03"></a>**Table 8.** Technical debt item TD-03

| Field | Content |
| :--- | :--- |
| Name | Refund amount computed twice |
| Description | The returns module and the Payment component each compute the refund amount, with different rounding for partial returns. |
| Consequences | Finance reconciles a few mismatched refunds by hand every week, and marketplace returns would add a third calculation. |
| Remediation approach | Make Payment the only owner of the refund amount and have returns request it through the payment port. |
| Reporter / assignee | Finance systems team / Payment team |
| Principal / interest | 6 person-days / 3 person-days per month |

## TD-09: Consumers written before the inbox convention

<a id="tbl-debt-td-09"></a>**Table 9.** Technical debt item TD-09

| Field | Content |
| :--- | :--- |
| Name | Consumers written before the inbox convention |
| Description | Some event consumers were written before the convention that every consumer keeps an inbox, so a redelivered message can repeat its effect. Notification is fixed; the reporting-store loader and the analytics export are known to be affected. |
| Consequences | Notification sent about two thousand customers repeated confirmation emails in incident INC-2026-231; the same can happen in any consumer not yet audited. |
| Remediation approach | Audit every consumer (action AI-05), add an inbox where it is missing and keep the shared redelivery fixture in each consumer's build. |
| Reporter / assignee | Postmortem of INC-2026-231 / Platform team |
| Principal / interest | 6 person-days / 3 person-days per month |

## TD-07: Deprecated internal HTTP client

<a id="tbl-debt-td-07"></a>**Table 10.** Technical debt item TD-07

| Field | Content |
| :--- | :--- |
| Name | Deprecated internal HTTP client |
| Description | Several modules still use the old internal HTTP client, which lacks the timeouts and tracing headers of the platform's current client. |
| Consequences | Calls through it have no deadline propagation, and each module patches security fixes by hand. |
| Remediation approach | Migrate all callers centrally with an automated rewrite owned by the platform team, then remove the old client. |
| Reporter / assignee | Platform team |
| Principal / interest | 6 person-days / 2 person-days per month |

## TD-06: Single-provider settings in the Payments service

<a id="tbl-debt-td-06"></a>**Table 11.** Technical debt item TD-06

| Field | Content |
| :--- | :--- |
| Name | Single-provider settings in the Payments service |
| Description | The Payments service reads one provider's credentials, endpoints and time limits from one global group of settings, a shortcut taken for the first release and kept when Payment left the core. |
| Consequences | A second provider has nowhere to put its settings, and every adapter test has to replace the global ones. |
| Remediation approach | Give each provider its own group of settings and choose the group by market, behind the existing port. |
| Reporter / assignee | Payment team |
| Principal / interest | 5 person-days / 2 person-days per month |

## TD-08: Order events version 1 still published

<a id="tbl-debt-td-08"></a>**Table 12.** Technical debt item TD-08

| Field | Content |
| :--- | :--- |
| Name | Order events version 1 still published |
| Description | The Order service publishes order events in versions 1 and 2, because two consumers have not moved to version 2, which can describe an order with several deliveries. |
| Consequences | Every change to an order event is implemented and tested twice, and an order with several deliveries, as marketplace sellers will create, cannot be expressed in version 1. |
| Remediation approach | Set a sunset date with the consumers' owners, track their move with the event-compatibility fitness function and stop version 1. |
| Reporter / assignee | Ordering team |
| Principal / interest | 4 person-days / 2 person-days per month |

## TD-10: Flaky end-to-end checkout suite

<a id="tbl-debt-td-10"></a>**Table 13.** Technical debt item TD-10

| Field | Content |
| :--- | :--- |
| Name | Flaky end-to-end checkout suite |
| Description | About one run in ten of the end-to-end checkout suite fails for timing reasons, not for defects. |
| Consequences | Developers re-run the pipeline and stop trusting red builds. |
| Remediation approach | Move the covered behaviour into contract and component tests and keep a small smoke suite. |
| Reporter / assignee | Ordering team |
| Principal / interest | 8 person-days / 1 person-days per month |

## TD-11: Hand-maintained deployment manifests

<a id="tbl-debt-td-11"></a>**Table 14.** Technical debt item TD-11

| Field | Content |
| :--- | :--- |
| Name | Hand-maintained deployment manifests |
| Description | Deployment manifests are copied per environment and edited by hand instead of generated from one template. |
| Consequences | Settings drift between environments; one drift a quarter is found during a release. |
| Remediation approach | Generate manifests from the platform's template and check drift in the pipeline. |
| Reporter / assignee | Platform team |
| Principal / interest | 5 person-days / 1 person-days per month |

## TD-12: Early decisions without records

<a id="tbl-debt-td-12"></a>**Table 15.** Technical debt item TD-12

| Field | Content |
| :--- | :--- |
| Name | Early decisions without records |
| Description | Four structural decisions of the first release, such as the partition key of the order topic, were never written as decision records. |
| Consequences | New developers ask the same questions, and one reversal was proposed without knowing the original reasons. |
| Remediation approach | Write retrospective decision records for the four decisions and link them from the architecture description. |
| Reporter / assignee | Ordering team's software architect / Ordering team |
| Principal / interest | 2 person-days / 0.5 person-days per month |

<a id="sec-repayment"></a>

# Repayment Plan

Fifteen percent of each iteration goes to debt, and the pricing cycle has a dedicated initiative [1]. The items map to the work packages of the roadmap in this case:

<a id="tbl-repayment"></a>**Table 16.** Debt items and the roadmap work packages that repay them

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

Returns are replaced incrementally, not rewritten. A rewrite was estimated at five months with a freeze on returns features while marketplace sellers waited, and with the risk of losing rules known only to the old code [1].

<a id="sec-governance"></a>

# Governance and Review

The architecture forum accepts new deliberate debt and reviews the register each month with lead time, change failure rate and fitness-function results [1]. New items arrive at about two a month, which the team treats as normal: the register makes the cost of shortcuts visible; it is not meant to reach zero [1]. The programme's exit measure is no high-interest item older than a quarter.

The nine high-interest items hold 77 person-days of principal and cost 26 person-days a month. If all nine were repaid today, they would pay for themselves in about three months, which is the argument the forum used for the fifteen percent. Interest is an estimate by the owning team, so the forum compares it once a quarter with the lead time of the changes that touched the item, and corrects it where the two disagree.

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 23.6: Two years of evolving the Order service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch23-evolving-architecture.qmd
2. DocForge software architecture examples (2026). *Platform evolution case: illustrative assumptions (cases/platform-evolution/assumptions.yaml)*.
