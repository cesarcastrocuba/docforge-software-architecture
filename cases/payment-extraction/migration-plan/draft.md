# Migration Plan: Extracting Payment

*Moving the Payment module out of the Order service core in four reversible steps*

2026-12-14
<a id="sec-context_and_scope"></a>

# Context and Scope

Eighteen months after the modular core of the Order service went live, a regulatory audit requires that the component handling payment data run with its own access controls, its own deployment approvals and its own audit trail [1]. Payment also releases on a different cadence from Ordering. These are the measured reasons to distribute that the handbook asks for before a boundary becomes a network boundary; team size alone would not justify the move [2]. The decision to extract, and the two alternatives it was compared with, are recorded in decision record 0004.

The core was built for this move. Payment has its own schema, its own transaction boundary and an interface that only the orchestrator in Ordering calls, through commands on the broker; there are no joins across the boundary [3]. The extraction therefore changes the deployment topology, not the design [1].

In scope: the Payment module's code, its schema and ledger streams, the finance projections built from the ledger, the ambassador that calls the payment provider, and the removal of Payment from the core. Out of scope: any change to the payment flow, the saga in Ordering, the provider contract or the Order API. A consumer of the Order API sees no change.

This document follows [AWS 7 Rs migration strategies](https://docs.aws.amazon.com/prescriptive-guidance/latest/large-migration-guide/migration-strategies.html) and [TOGAF Standard, 10th Edition, ADM phase F](https://www.opengroup.org/togaf). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-baseline"></a>

# Baseline

[Figure 1](#fig-today) shows the core today. The Order service runs as one deployment in the ordering namespace with four modules: Cart and Pricing, Ordering, Payment and Customer. The orchestrator in Ordering sends `AuthorizePayment` and `CapturePayment` as commands on the broker's queues even though both modules run in the same unit, so that the payment steps are ordered, visible and survive a restart [3]. Payment writes its attempt records and its event-sourced ledger to its own schema with its own database user [3].

<a id="fig-today"></a>

![Today the Order service core and its Payment module run in the ordering namespace of the container platform. The core sends payment commands through the event broker, which delivers them to the Payment module. The core writes orders to the core database; the Payment module writes the payment schema in the same database server with its own user, and calls the payment provider through the ambassador.](draft_files/diagram-1.svg)

Figure 1. Deployment diagram: Order service core today

Extraction is possible because the module boundary already holds in code. [Figure 2](#fig-module-uses) shows the uses relation the architecture tests enforce in the core: Ordering depends on the APIs of Cart and Pricing, Payment and Customer; nothing depends on Ordering's implementation, and Payment depends on no other module [3]. The 117 violations recorded on an allow-list when the modules were introduced were paid down at roughly ten percent of each iteration [3]; when the extraction was planned, the allow-list held no entry that touched Payment [4].

<a id="fig-module-uses"></a>

![Elements: Ordering (module), Cart and Pricing API (module), Payment API (module), Customer API (module). Relations: final quote; payment commands; customer profile.](draft_files/diagram-2.svg)

Figure 2. Module dependencies diagram: Modules of the core and their uses relation

| Area | Baseline | Constraint |
| :--- | :--- | :--- |
| Code | Payment module with its own API and implementation projects; architecture tests forbid other modules from reaching its implementation | The extraction may not change Payment's public interface |
| Data | `payment` schema in the core database; ledger at up to 600 events per second at the design peak [5] | No payment event may be lost, duplicated or reordered within a stream |
| Runtime | One deployment, one pipeline, one on-call rotation for the core | The audit asks for separate approvals and audit trail |
| Load | Design peak of 500 order submissions per second; about 100 on an ordinary day | No step may run during a campaign or in the last week of a month |

<a id="sec-target"></a>

# Target

[Figure 3](#fig-target) shows the target. The Payments service runs in its own namespace, with its own pipeline, approvals and on-call, and owns a separate database [1]. The core keeps Cart and Pricing, Ordering and Customer, unchanged. The orchestrator in Ordering still sends the same commands through the broker; the only difference it sees is which deployment consumes them.

<a id="fig-target"></a>

![In the target the Order service core runs in the ordering namespace without the Payment module, and the Payments service runs in its own payment namespace with the ambassador. The core sends payment commands through the broker to the Payments service, which writes its own payment database and calls the payment provider through the ambassador. The core writes only the core database.](draft_files/diagram-3.svg)

Figure 3. Deployment diagram: Order service core and Payments service target

The extraction is accepted when every payment command is served by the Payments service from its own database, Payment's code is gone from the core, and the audit's three controls are in place: a separate access group for the payment namespace and database, a separate deployment approval, and an audit trail of every change to either [4].

<a id="sec-strategy_by_workload"></a>

# Strategy by Workload

Each workload takes one of the seven migration options. The Payment code is refactored into a service because it gains its own runtime, pipeline and configuration, but its logic and interface do not change. The command consumers and the ambassador are relocated: the same code and settings, run elsewhere. The schema and the ledger projections are replatformed to a separate database. The core is retained, and Payment's code and database user in it are retired.

<a id="tbl-migration-inventory"></a>**Table 2.** Workload inventory

| ID | Workload | Strategy | Wave | Complexity | Owner | Target | Depends on |
| :--- | :--- | :--- | ---: | :--- | :--- | :--- | :--- |
| WL-01 | Payments service deployment | Refactor | 1 | Medium | Payment team | Payment module code as its own service, own namespace, pipeline and on-call, on the existing payment schema | — |
| WL-02 | Provider credentials and egress route | Relocate | 1 | Low | Platform team | Provider certificates and the egress route move under the payment access group; the ambassador keeps its timeouts and breaker | — |
| WL-03 | Payment command consumers | Relocate | 2 | Medium | Payment team | AuthorizePayment, CapturePayment and RefundPayment queues consumed by the Payments service; switched by configuration | WL-01, WL-02 |
| WL-04 | Payment schema and ledger streams | Replatform | 3 | High | Payment team | Separate relational database; copied by change data capture during a short dual-run | WL-03 |
| WL-05 | Finance ledger projections | Replatform | 3 | Medium | Payment team | Rebuilt from the ledger streams in the payment database | WL-04 |
| WL-06 | Order service core (Cart and Pricing; Ordering; Customer) | Retain | 4 | Low | Ordering team | Unchanged except that the Payment module is removed | WL-03 |
| WL-07 | Payment module code and payment database user in the core | Retire | 4 | Low | Ordering team | Deleted from the core's repository, pipeline and database | WL-04, WL-06 |

<a id="tbl-migration-strategies"></a>**Table 3.** Workloads per migration strategy

| Strategy | Workloads | Share |
| :--- | ---: | ---: |
| Retire | 1 | 14.3% |
| Retain | 1 | 14.3% |
| Rehost | 0 | 0.0% |
| Relocate | 2 | 28.6% |
| Repurchase | 0 | 0.0% |
| Replatform | 2 | 28.6% |
| Refactor | 1 | 14.3% |
| **Total** | **7** | **100.0%** |

<a id="sec-waves_and_schedule"></a>

# Waves and Schedule

The handbook's incremental pattern sets the order: run the new service on the existing data first, move the traffic second, move the data third, and delete the old code last, so that each step can be reversed by configuration until the last one [6]. [Figure 4](#fig-transition) shows what moves: the Payment module moves to the Payments service, the payment schema moves to its own database, and the change-data-capture copy exists only during the dual-run.

<a id="fig-transition"></a>

![The transition view shows the Payment module in the ordering namespace with a dotted line to the new Payments service in the payment namespace, and the payment schema in the core database with a dotted line to the new payment database. A change-data-capture copy reads the payment schema's change log and writes the payment database during the dual-run.](draft_files/diagram-4.svg)

Figure 4. Deployment diagram: Payment extraction transition

The four steps run over six weeks, from 11 January to 19 February 2027, between the end of the holiday returns period and the spring campaign [4]. Step 1 deploys the Payments service on the existing schema and runs it in shadow. Step 2 switches the command consumers to it. Step 3 moves the schema to its own database. Step 4 removes Payment from the core.

<a id="tbl-migration-waves"></a>**Table 4.** Migration waves

| Wave | Workloads | Count |
| ---: | :--- | ---: |
| 1 | WL-01 — Payments service deployment; WL-02 — Provider credentials and egress route | 2 |
| 2 | WL-03 — Payment command consumers | 1 |
| 3 | WL-04 — Payment schema and ledger streams; WL-05 — Finance ledger projections | 2 |
| 4 | WL-06 — Order service core (Cart and Pricing; Ordering; Customer); WL-07 — Payment module code and payment database user in the core | 2 |

<a id="sec-wave_criteria"></a>

## Entry and exit criteria

A step starts only when its entry criteria hold, and it is accepted only when its exit criteria do. The dates are the plan; the criteria decide.

| Step | Window | Entry criteria | Exit criteria (acceptance) | Decision date |
| :--- | :--- | :--- | :--- | :--- |
| 1 Deploy and shadow | 2027-01-11 to 2027-01-22 | Payment namespace, access group and pipeline approved by security engineering; contract tests for the payment port pass against both adapters | Seven days of shadow comparison with no unexplained difference; on-call rotation for the Payments service staffed; dashboards and alerts live | 2027-01-22 |
| 2 Switch consumers | Tuesday 2027-01-26, 10:00 to 12:00 | Step 1 accepted; reversal rehearsed in the pre-production environment | Five working days with every command served by the Payments service; daily reconciliation with the provider shows no difference [1] | 2027-02-02 |
| 3 Move the schema | Tuesday 2027-02-09, 06:00 to 08:00 | Step 2 accepted; CDC lag under five seconds for three days; restore of the new database rehearsed | Row counts and ledger checksums equal; three days of dual-run with no difference; finance projections rebuilt and equal | 2027-02-12 |
| 4 Remove from the core | 2027-02-15 to 2027-02-19 | Step 3 accepted; no reads of the old schema for seven days in the database audit log | Core released without Payment; old schema archived and dropped; the core's database user has no payment rights | 2027-02-19 |

<a id="sec-dependencies"></a>

# Dependencies

- The Payments service needs the payment namespace, its access group and its pipeline before step 1. The platform team builds them from the templates used for the core's pipeline, so no new tooling is needed; the tracing, contract tests and on-call practices built for the first extraction of the checkout are reused [7].
- Step 2 depends on the broker: the orchestrator already sends payment commands through it behind the same port, so moving the consumers is a configuration change, not a code change [1].
- Step 3 depends on step 2. Moving the schema while the module in the core still writes it would need writes from two deployments to one schema to be coordinated; after step 2 only the Payments service writes it.
- The finance ledger projections move with the schema in step 3, because they are rebuilt from the ledger streams.
- Step 4 depends on every reader of the old schema having moved. The finance export already reads the reporting store, not the payment schema [3].

<a id="sec-data_migration"></a>

# Data Migration

Only the payment schema moves. It holds two kinds of data whose validation differs.

| Data set | Method | Before the window | In the window | Validation |
| :--- | :--- | :--- | :--- | :--- |
| Payment attempts (relational rows) | Change data capture into the new database | Initial snapshot on 2027-02-03; CDC lag watched daily | Pause consumers, wait for lag zero, point the Payments service at the new database, resume | Row counts per table; checksums of every row changed in the last 30 days; attempts by status and by day equal |
| Ledger streams (event-sourced) | Change data capture of the append-only event table | Same snapshot and stream | Same pause | Event count and last sequence number per stream equal; a hash chain over each stream's events compared end to end |
| Finance ledger projections | Rebuilt from the ledger in the new database | Rebuild rehearsed on a copy | Rebuild started after the switch | Projection totals by day and by method equal to the old projections |

The pause in step 3 is short because the orchestrator in Ordering already tolerates a slow payment: an order whose authorization is not answered in time is held in `PAYMENT_PENDING` and resolved by the status query every five minutes [8]. Commands that arrive during the pause wait on the broker's queue and are consumed after it.

<a id="sec-cutover"></a>

# Cutover

Steps 2 and 3 are the cut-overs. Both run on a Tuesday, away from the weekend peak and outside month-end. Step 3 is the longer one:

| Time | Step | Owner | Go/no-go check |
| :--- | :--- | :--- | :--- |
| T−24 h | Go/no-go: entry criteria, rehearsal result, staffing of both teams | Payment team's software architect | All entry criteria met |
| T−1 h | Freeze deployments of the core and the Payments service; confirm CDC lag under five seconds | Payment team lead | Lag under five seconds |
| T 0:00 | Pause the Payments service's consumers; commands queue on the broker | Payment team | Queue depth rising; no consumer errors |
| T 0:05 | Wait for CDC lag to reach zero; stop CDC | Payment team | Lag zero |
| T 0:10 | Compare row counts, last sequence numbers and stream hashes | Payment team | Every check matches |
| T 0:20 | Switch the Payments service's connection to the new database; revoke its write rights on the old schema | Platform team | Service healthy on the new database |
| T 0:25 | Resume consumers; watch queue depth drain and authorization latency | Payment team | Queue drained within 10 minutes; p99 authorization under 1.5 s |
| T 0:40 | Start the rebuild of the finance projections | Payment team | Rebuild progressing |
| T 1:00 | Decision: continue or reverse | Head of engineering | Checks and latency normal |
| T 2:00 | Window closes; handover to the Payments service's on-call | Payment team lead | — |

Step 2 follows the same shape with fewer steps: it changes which deployment's consumers are enabled for the three payment queues and moves no data.

<a id="sec-rollback"></a>

# Rollback

Each step until the last is reversible by configuration [1]. The Payment module stays in the core, disabled, until step 4.

| Step | Rollback until | How | Time to roll back |
| :--- | :--- | :--- | :--- |
| 1 | Step 2 starts | Stop the shadow; the core is untouched | Minutes |
| 2 | Step 3 starts | Disable the Payments service's consumers and re-enable the core's; both read the same schema | Under 10 minutes |
| 3 | Step 4 starts | Pause consumers; reverse CDC from the new database to the old schema, which runs during the dual-run; point the Payments service back | Under 30 minutes |
| 4 | — | None by configuration; the previous core release can be redeployed, but the plan does not promise it | — |

Step 4 is the point of no return, and it starts only after seven days without any read of the old schema. A defect found after it is fixed forward in the Payments service.

<a id="sec-validation_and_acceptance"></a>

# Validation and Acceptance

The verification combines the two patterns the handbook gives for capabilities that cannot be switched without evidence: contract tests on the port, and a parallel run whose differences are investigated before the switch [6].

| Check | When | Pass condition |
| :--- | :--- | :--- |
| Contract tests for the payment port | Every build of the core and of the Payments service, from step 1 | Pass against both adapters |
| Shadow comparison | Seven days in step 1 | For every command, the Payments service in shadow builds the same provider request and the same ledger events as the module; it does not call the provider |
| Reconciliation with the provider | Daily from step 2 | No difference between the ledger and the provider's settlement file |
| Authorization latency | Continuous from step 2 | p99 of the authorization call under 1.5 seconds, the timeout the saga uses [8] |
| Ledger integrity | Step 3 window and three days after | Event counts, last sequence numbers and stream hashes equal |
| Audit controls | Before step 4 | Security engineering confirms the access group, the approval step and the audit trail |

<a id="sec-decommissioning"></a>

# Decommissioning

In step 4 the Ordering team deletes the Payment module's projects from the core's repository, removes its tests and fakes, and releases the core. The old `payment` schema is exported, kept with the audit evidence for the retention period finance requires, then dropped, and the core's payment database user is removed. The architecture test that forbade other modules from reaching Payment's implementation is replaced by one that forbids any reference to the payment schema from the core.

<a id="sec-risks"></a>

# Risks

The risk register lists and scores the risks of this extraction. The three that shape this plan:

| Risk | Impact | Mitigation |
| :--- | :--- | :--- |
| A ledger event lost or duplicated in the schema move | High | Pause and drain instead of a live switch; stream hashes compared before resume; reverse CDC during the dual-run |
| The extra network hop slows authorizations at peak | Medium | Ambassador keeps the same timeouts and breaker; latency checked against the 1.5-second timeout from step 2 |
| The step slips into the spring campaign | Medium | Each step has a decision date; step 4 can wait after the campaign without harm, because steps 1 to 3 already meet the audit |

<a id="sec-communication"></a>

# Communication

| Audience | What they hear | When | Channel | Owner |
| :--- | :--- | :--- | :--- | :--- |
| Ordering and pricing teams | Freeze windows; what changes in the core's repository | One week before each step | Team channel and stand-up | Payment team lead |
| Finance systems | Projection rebuild in step 3; reconciliation results | Before step 3; daily during steps 2 and 3 | Report | Payment team's software architect |
| Customer support | That nothing changes for customers; who to call | Before step 2 | Support briefing | Head of engineering |
| Security engineering and internal audit | Evidence for each control | At each decision date | Written note | Payment team's software architect |

<a id="sec-exit_plan"></a>

# Exit Plan

The decision record states the condition that would justify merging the services back [1]: if the audit requirement is withdrawn and the two release cadences converge, the Payments service can return to the core as a module. The exit is cheap for the same reason the extraction is: the interface, the commands and the schema stay as they are.

| Element | Content |
| :--- | :--- |
| Protected boundary | Payment's public interface, the three command contracts and the payment schema |
| Reverse path | The same four steps in reverse order, using the core's module template |
| Trigger | Audit requirement withdrawn, and release cadences of Payment and Ordering within one week of each other for two quarters |
| Estimated effort | About the six weeks of this extraction |

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.5: Extracting Payment into a separate service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/appendices/appendix-a-worked-cases.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 11.3: Service granularity drivers*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch11-decomposition.qmd
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 6.6: Building the checkout's modular core*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch06-modularity.qmd
4. DocForge software architecture examples (2026). *Payment extraction case: illustrative assumptions (cases/payment-extraction/assumptions.yaml)*.
5. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 10.8: Data design for ordering and search*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch10-data-design.qmd
6. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 11.5: Incremental migration patterns*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch11-decomposition.qmd
7. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 11.7: Decomposing the checkout incrementally*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch11-decomposition.qmd
8. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.7: Reference figures and case index*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/appendices/appendix-a-worked-cases.qmd
