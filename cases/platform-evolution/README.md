# Two years of evolution

This is the brief the head of engineering gives the architecture forum in
November 2026, a little more than two years after the rebuilt checkout went
live. Requirements marked *(handbook)* come
from the source sections named in the provenance; figures marked *(assumed)*
are illustrative and listed in `assumptions.yaml`.

The earlier cases designed, extended, split, stressed and reviewed the Order
service. This one asks how it stays that way.

## 1. Client and background

Harbourline Outfitters' checkout is built by five stream-aligned teams, a
pricing team and a platform team, organized around the checkout's bounded
contexts *(handbook)*. Decisions follow an advice process with decision
records and a fortnightly architecture forum *(handbook)*. The Order service
deploys daily with trunk-based development and automatic canaries *(handbook)*.

## 2. Business context and drivers

- **New business.** Gift orders, marketplace sellers and a second payment
  provider for two markets with poor acceptance rates *(handbook)*.
- **Slowing delivery.** Lead time has crept up from one day to three
  *(handbook)*.
- **An incident.** In November, a consumer written before the inbox
  convention sent about two thousand customers two or three confirmation
  emails after broker maintenance *(handbook)*.

## 3. Current state

| Area | Today |
| --- | --- |
| Lead time | Three days, up from one *(handbook)* |
| Debt | Forty items, nine high-interest *(handbook)* |
| Returns | Legacy code, top of the hotspot report *(handbook)* |
| Retirements | Internal HTTP client and order events version 1 overdue *(handbook)* |
| Conventions | Inbox, ownership and contract rules partly in documents only |
| Components | Each new one copied from an existing one |

## 4. The problem

The architecture's rules exist, but some live only in documents, and each new
component copies whichever existing one its author knew. Meanwhile the
business needs three significant changes on the same core. The question is
how to deliver them without a rewrite and without the next incident.

The head of engineering's question: *what keeps the checkout changeable for
the next two years, and what do we do in the next nine months?*

## 5. Objectives and success measures

| Objective | Measure | Target |
| --- | --- | --- |
| Delivery restored | Lead time | About one day *(handbook)* |
| Debt under control | High-interest items older than a quarter | None *(handbook)* |
| Rules enforced | Principles with a fitness function | All *(assumed)* |
| No repeat of the incident | Consumers without the double-delivery fixture | None |
| Returns safe to change | Share of the returns module covered by characterization tests, and share replaced | 60 percent and a third, the rules sellers need first *(handbook)* |
| New business delivered | Gift orders and marketplace sellers without a rewrite | Yes *(handbook)* |

## 6. Scope

**In scope**

- Learning from the November incident.
- Principles for the checkout codebase and how each is checked.
- A reference architecture for new components.
- The evolution roadmap for the next nine months.

**Out of scope**

- Team structure, already redesigned *(handbook)*.
- The storefront client's architecture.

## 7. Stakeholders

| Role | Interest | Decision rights |
| --- | --- | --- |
| Head of engineering (sponsor) | Lead time back; no repeat incidents | Approves the principles and the roadmap (A) |
| Architecture forum | Rules that teams can check themselves | Writes the principles and the reference architecture (R) |
| Ordering team's software architect | The evolution of the core | Writes the roadmap (R) |
| Platform team | The template and the fitness functions | Consulted; builds them (C) |
| Product leadership | Marketplace returns and gift orders | Agrees the capacity (C) |

## 8. Requirements

**Architecturally significant quality requirements, ranked**

| Rank | Quality | Requirement | Source |
| --- | --- | --- | --- |
| 1 | Modifiability | Lead time back to about one day | Handbook 23.6 |
| 2 | Reliability | Every consumer has a single effect per message | Handbook A.4, 14.6 |
| 3 | Maintainability | Architecture rules checked in every build | Handbook 3.7, 6.3 |
| 4 | Deployability | Every component on the same pipeline template | Handbook 21.6 |

## 9. Constraints

- No rewrite of returns: marketplace sellers are waiting *(handbook)*.
- Fifteen percent of each iteration for debt *(handbook)*.
- Technology neutrality: the handbook names no products *(handbook)*.

## 10. Assumptions and open questions

Every assumption is listed in `assumptions.yaml`. Open questions:

1. Should automatic failover between payment providers follow routing by
   market?
2. When should the debt register itself be reviewed for items nobody pays?

## 11. What is asked of the forum

| Deliverable | Audience | Decision it supports |
| --- | --- | --- |
| Postmortem of the duplicate-notifications incident | All teams | What changes so it cannot recur |
| Architecture principles with fitness functions | All teams | The rules every change is checked against |
| Reference architecture for a checkout component | New components and their reviewers | The shape to start from |
| Evolution roadmap | Head of engineering, product leadership | What the next nine months deliver |
| Forum deck | Head of engineering, team leads | Endorse the three |

## How the documents answer the brief

1. **An incident turned into a rule.** The postmortem finds a convention no
   build checked; the principles add "every consumer is idempotent" with a
   fitness function.
2. **A template, not copies.** The reference architecture names eight building
   blocks with a conformance check each.
3. **Evolution by evidence.** The roadmap starts with guardrails and invests
   where the hotspot report and lead time point. New business does not wait for
   the whole of returns: gift orders come out in the second quarter, and
   sellers wait only for the three groups of rules they use.
4. **Debt ranked by interest.** The technical debt register records the items
   the programme repays first, with principal and interest, and maps each to a
   work package of the roadmap.

## Trade-offs accepted

- Fifteen percent of each iteration goes to debt, not features.
- Notification may lose one email in a crash; it never sends two.
- Returns is replaced rule by rule. After nine months two thirds of the old
  code is still there, behind tests.

## What happened

The handbook follows the programme to the end of its nine months.

| Measure | December 2026 | September 2027 |
| --- | --- | --- |
| Lead time | Three days | About one day |
| Debt register | Forty items, nine high-interest | Twenty-two items, none of high interest older than a quarter |
| Returns | Legacy code | 60 percent of its behaviour covered by tests, a third replaced |
| Retirements | Two overdue | Both complete |
| New business | Planned | Gift orders and marketplace sellers delivered without a rewrite |

Fitness functions caught six regressions at the change that caused them. New
debt kept arriving at about two items a month, so the eighteen items fewer mean
that about thirty-six were repaid *(the figures are the handbook's; the last one
is calculated from them)*.

## Views

| View | Diagram | Where |
| --- | --- | --- |
| Investment by capability | Capability map | Roadmap, deck |
| Component template | Component diagram | Reference architecture |
| Runtime | Deployment in the cloud style | Reference architecture |
| One message, delivered twice | Sequence diagram | Reference architecture |

## Tech stack of the design

| Concern | Choice in the illustration | Decided in |
| --- | --- | --- |
| Messaging | Outbox with change data capture; inbox per consumer *(handbook)* | Reference architecture |
| Telemetry | Open-standard instrumentation and collector *(handbook)* | Reference architecture |
| Checks | Architecture tests, contract diffs, schema compatibility, double-delivery fixture *(handbook)* | Principles |

## Provenance

Derived from Sections 23.6, 24.6, 21.6, 22.6, 14.6, 6.3 and 3.7 and Appendix
A.4 of the *Software Architecture Handbook* by Franz César Castro Cuba,
release v1.11.0, under CC BY-SA 4.0. Harbourline Outfitters, its people and
every figure marked *(assumed)* are fictitious.

## Related cases in the library

These cases of other handbooks take up a related subject.

- *AI software engineering cases*: [Very likely dead](https://cesarcastrocuba.github.io/docforge-ai-software-engineering/site/old-pricing-module/index.html)

## Documents

- [A change now takes three days; nine months will bring it back to one](deck/draft.md)
- [Incident Postmortem: Duplicate order-confirmation emails](postmortem/draft.md)
- [Architecture Principles: The Checkout Codebase](principles/draft.md)
- [Reference Architecture: A Checkout Service or Consumer](reference-arch/draft.md)
- [Architecture Roadmap: Evolving the Order Service](roadmap/draft.md)
- [Technical Debt Register: The Order Service](tech-debt-register/draft.md)

Source: [Software Architecture Handbook (release v1.11.0)](https://cesarcastrocuba.github.io/handbook-software-architecture/manuscript/chapters/ch23-evolving-architecture.html), section 23.6.
