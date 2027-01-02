# Migration Plan: Extracting Payment

*Moving the Payment module out of the Order service core in four reversible steps*

2025-12-15
<a id="sec-context_and_scope"></a>

# Context and Scope

Close to eighteen months after the modular core of the Order service went live, a regulatory audit requires that the component handling payment data run with its own access controls, its own deployment approvals and its own audit trail [1]. Payment also releases on a different cadence from Ordering. These are the measured reasons to distribute that the handbook asks for before a boundary becomes a network boundary; team size alone would not justify the move [2]. The decision to extract, and the two alternatives it was compared with, are recorded in decision record 0004.

The core was built for this move. Payment has its own schema and its own transaction boundary, there are no joins across it, and an order is paid only through commands that the orchestrator in Ordering sends on the broker [3]. Since saved cards launched in October 2024, Payment also has HTTP endpoints: the backends for frontend and the support screen call them for saved methods, and the provider calls one of them back [4]. They move with it. The extraction therefore changes the deployment topology, not the design [1].

In scope: the Payment module's code, its schema and ledger streams, the saved payment methods and their audit log, the HTTP endpoints for saved methods and provider callbacks, the finance projections built from the ledger, the ambassador that calls the payment provider, and the removal of Payment from the core. Out of scope: any change to the payment flow, the saga in Ordering, the provider contract or the Order API. A consumer of the Order API sees no change.

This document follows [AWS 7 Rs migration strategies](https://docs.aws.amazon.com/prescriptive-guidance/latest/large-migration-guide/migration-strategies.html) and [TOGAF Standard, 10th Edition, ADM phase F](https://www.opengroup.org/togaf). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-baseline"></a>

# Baseline

[Figure 1](#fig-today) shows the core today. The Order service runs as one deployment in the ordering namespace with four modules: Cart and Pricing, Ordering, Payment and Customer. The orchestrator in Ordering sends `AuthorizePayment` and `CapturePayment` as commands on the broker's queues even though both modules run in the same unit, so that the payment steps are ordered, visible and survive a restart [3]. Payment writes its attempt records and its event-sourced ledger to its own schema with its own database user [3]. The same schema holds the saved methods and the audit log of every add, use and removal. The gateway routes the saved-method endpoints and the provider's callback endpoint to the core.

<a id="fig-today"></a>

![Today the Order service core, its Payment module and the ambassador run in the ordering namespace of the container platform. The core sends payment commands through the event broker, which delivers them to the Payment module. The core writes orders to the core database; the Payment module writes the payment schema in the same database server with its own user, and calls the payment provider through the ambassador. The backends for frontend and the support screen call the Payment module over HTTPS for saved methods, and the provider sends it signed callbacks.](draft_files/diagram-1.svg)

Figure 1. Deployment diagram: Order service core today

Extraction is possible because the module boundary already holds in code. [Figure 2](#fig-module-uses) shows the uses relation the architecture tests enforce in the core: Ordering depends on the APIs of Cart and Pricing, Payment and Customer; nothing depends on Ordering's implementation, and Payment depends on no other module [3]. The 117 violations recorded on an allow-list when the modules were introduced were paid down at roughly ten percent of each iteration [3]; when the extraction was planned, the allow-list held no entry that touched Payment [5].

<a id="fig-module-uses"></a>

![Elements: Ordering (module), Cart and Pricing API (module), Payment API (module), Customer API (module). Relations: final quote; payment commands; customer profile.](draft_files/diagram-2.svg)

Figure 2. Module dependencies diagram: Modules of the core and their uses relation

| Area | Baseline | Constraint |
| :--- | :--- | :--- |
| Code | Payment module with its own API and implementation projects; architecture tests forbid other modules from reaching its implementation | The extraction may not change Payment's public interface |
| Data | `payment` schema in the core database, with attempts, ledger, saved methods and their audit log; ledger at up to 600 events per second at the design peak [6] | No payment event may be lost, duplicated or reordered within a stream |
| Runtime | One deployment, one pipeline, one on-call rotation for the core | The audit asks for separate approvals and audit trail |
| Load | Design peak of 500 order submissions per second; about 100 in the busiest minute of an ordinary day, about one in most of its hours, 82,000 orders in all [5] | No change in production during a campaign or in the last seven days of a month [5] |

<a id="sec-target"></a>

# Target

[Figure 3](#fig-target) shows the target. The Payments service runs in its own namespace, with its own pipeline, approvals and on-call, and owns a separate database [1]. The core keeps Cart and Pricing, Ordering and Customer, unchanged. The orchestrator in Ordering still sends the same commands through the broker; the only difference it sees is which deployment consumes them. The backends for frontend, the support screen and the provider keep their addresses, and the gateway routes them to the Payments service. The ambassador is a sidecar, as the architecture description has it: today it runs beside the core, and in the target beside the Payments service, with a provider certificate that only the payment access group can read.

<a id="fig-target"></a>

![In the target the Order service core runs in the ordering namespace without the Payment module, and the Payments service runs in its own payment namespace with the ambassador. The core sends payment commands through the broker to the Payments service, which writes its own payment database and calls the payment provider through the ambassador. The backends for frontend and the support screen call the Payments service for saved methods, and the provider sends it signed callbacks. The core writes only the core database.](draft_files/diagram-3.svg)

Figure 3. Deployment diagram: Order service core and Payments service target

The extraction is accepted when every payment command, saved-method request and provider callback is served by the Payments service from its own database, Payment's code is gone from the core, and the audit's three controls are in place: a separate access group for the payment namespace and database, a separate deployment approval, and an audit trail of every change to either [5].

<a id="sec-strategy_by_workload"></a>

# Strategy by Workload

Each workload takes one of the seven migration options. The Payment code is refactored into a service because it gains its own runtime, pipeline and configuration, but its logic and interface do not change. The command consumers, the HTTP endpoints and the ambassador are relocated: the same code and settings, run elsewhere. The core keeps its own ambassador and certificate as the way back until step 3 is accepted. The schema, with the saved methods and their audit log, and the ledger projections are replatformed to a separate database. The core is retained, and Payment's code and database user in it are retired.

<a id="tbl-migration-inventory"></a>**Table 2.** Workload inventory

| ID | Workload | Strategy | Wave | Complexity | Owner | Target | Depends on |
| :--- | :--- | :--- | ---: | :--- | :--- | :--- | :--- |
| WL-01 | Payments service deployment | Refactor | 1 | Medium | Payment team | Payment module code as its own service, own namespace, pipeline and on-call, on the existing payment schema | — |
| WL-02 | Provider credentials and ambassador | Relocate | 1 | Low | Platform team | The ambassador runs as a sidecar of the Payments service with the same timeouts and breaker and a certificate of its own under the payment access group; the core's certificate is revoked when step 3 is accepted | — |
| WL-03 | Payment command consumers | Relocate | 2 | Medium | Payment team | The queues of the four payment commands (authorize, capture, void, refund) consumed by the Payments service; switched by configuration | WL-01, WL-02 |
| WL-08 | HTTP endpoints for saved payment methods and provider callbacks | Relocate | 2 | Low | Platform team | The gateway routes the backends for frontend, the support screen and the provider's callbacks to the Payments service; addresses and contracts unchanged | WL-01, WL-02 |
| WL-04 | Payment schema and ledger streams | Replatform | 3 | High | Payment team | Separate relational database; copied by change data capture during a short dual-run | WL-03 |
| WL-05 | Finance ledger projections | Replatform | 3 | Medium | Payment team | Rebuilt from the ledger streams in the payment database | WL-04 |
| WL-09 | Saved payment methods and their audit log | Replatform | 3 | Medium | Payment team | Moved with the payment schema by the same copy; deletions included; read-only during the pause | WL-04, WL-08 |
| WL-06 | Order service core (Cart and Pricing; Ordering; Customer) | Retain | 4 | Low | Ordering team | Unchanged except that the Payment module is removed | WL-03 |
| WL-07 | Payment module code and payment database user in the core | Retire | 4 | Low | Ordering team | Deleted from the core's repository, pipeline and database | WL-04, WL-05, WL-06, WL-08, WL-09 |

<a id="tbl-migration-strategies"></a>**Table 3.** Workloads per migration strategy

| Strategy | Workloads | Share |
| :--- | ---: | ---: |
| Retire | 1 | 11.1% |
| Retain | 1 | 11.1% |
| Rehost | 0 | 0.0% |
| Relocate | 3 | 33.3% |
| Repurchase | 0 | 0.0% |
| Replatform | 3 | 33.3% |
| Refactor | 1 | 11.1% |
| **Total** | **9** | **100.0%** |

<a id="sec-waves_and_schedule"></a>

# Waves and Schedule

The handbook's incremental pattern sets the order: run the new service on the existing data first, move the traffic second, move the data third, and delete the old code last, so that each step can be reversed by configuration until the last one [7]. [Figure 4](#fig-transition) shows what moves: the Payment module moves to the Payments service, the payment schema moves to its own database, and the change-data-capture copy exists only until step 4. It runs from the old schema to the new database before the switch, and in the opposite direction after it. The figure leaves out the provider and the callers of the HTTP endpoints; their route changes in step 2.

<a id="fig-transition"></a>

![The transition view shows the Payment module in the ordering namespace with a dotted line to the new Payments service in the payment namespace, and the payment schema in the core database with a dotted line to the new payment database. A change-data-capture copy reads the payment schema's change log and writes the payment database until the switch; after it, the copy runs in the opposite direction.](draft_files/diagram-4.svg)

Figure 4. Deployment diagram: Payment extraction transition

The four steps run over six weeks, from 12 January to 20 February 2026, between the annual sale of 8 January and the spring campaign in March [5]. Step 1 deploys the Payments service on the existing schema and runs it in shadow. Step 2 switches the command consumers and the routes of the HTTP endpoints to it. Step 3 moves the schema to its own database. Step 4 removes Payment from the core.

<a id="tbl-migration-waves"></a>**Table 4.** Migration waves

| Wave | Workloads | Count |
| ---: | :--- | ---: |
| 1 | WL-01 — Payments service deployment; WL-02 — Provider credentials and ambassador | 2 |
| 2 | WL-03 — Payment command consumers; WL-08 — HTTP endpoints for saved payment methods and provider callbacks | 2 |
| 3 | WL-04 — Payment schema and ledger streams; WL-05 — Finance ledger projections; WL-09 — Saved payment methods and their audit log | 3 |
| 4 | WL-06 — Order service core (Cart and Pricing; Ordering; Customer); WL-07 — Payment module code and payment database user in the core | 2 |

<a id="sec-wave_criteria"></a>

## Entry and exit criteria

A step starts only when its entry criteria hold, and it is accepted only when its exit criteria do. The dates are the plan; the criteria decide. The seven days from 25 to 31 January hold no change in production, only daily reconciliation and the acceptance of step 2.

| Step | Window | Entry criteria | Exit criteria (acceptance) | Decision date |
| :--- | :--- | :--- | :--- | :--- |
| 1 Deploy and shadow | 2026-01-12 to 2026-01-19 | Payment namespace, access group and pipeline approved by security engineering; contract tests for the payment port and the HTTP endpoints, ownership tests included, pass against both deployments; the threat model of saved payment methods reviewed for the new deployment | Seven days of shadow comparison with no unexplained difference; on-call rotation for the Payments service staffed; dashboards and alerts live | 2026-01-19 |
| 2 Switch consumers | Tuesday 2026-01-20, 06:00 to 08:00 | Step 1 accepted; reversal rehearsed in the pre-production environment | Five working days with every command, saved-method request and callback served by the Payments service; daily reconciliation with the provider shows no difference [1] | 2026-01-27 |
| 3 Move the schema | Tuesday 2026-02-10, 06:00 to 08:00 | Step 2 accepted; CDC lag under five seconds for three days; restore of the new database rehearsed | Row counts and ledger checksums equal; every saved method present with its owner, and no removed one; three days of dual-run with no difference; finance projections rebuilt and equal. On acceptance the core's payment database user is locked and its provider certificate revoked, so that only the Payments service can reach payment data or the provider | 2026-02-13 |
| 4 Remove from the core | 2026-02-18 to 2026-02-20 | Step 3 accepted; no reads of the old schema for the seven days from 11 to 17 February in the database audit log, apart from the reverse copy and, until 13 February, the dual-run comparison of step 3 | Core released without Payment; old schema archived and dropped; the core's locked payment user removed | 2026-02-20 |

<a id="sec-dependencies"></a>

# Dependencies

- The Payments service needs the payment namespace, its access group and its pipeline before step 1. The platform team builds them from the templates used for the core's pipeline, so no new tooling is needed; the tracing, contract tests and on-call practices built for the first extraction of the checkout are reused [8].
- Step 2 depends on the broker: the orchestrator already sends payment commands through it behind the same port, so moving the consumers is a configuration change, not a code change [1]. The HTTP endpoints depend on the platform team's gateway, where a route decides which deployment answers.
- Step 3 depends on step 2. Moving the schema while the module in the core still writes it would need writes from two deployments to one schema to be coordinated; after step 2 only the Payments service writes it.
- The finance ledger projections move with the schema in step 3, because they are rebuilt from the ledger streams.
- Step 4 depends on every reader of the old schema having moved. The finance export already reads the reporting store, not the payment schema [3].

<a id="sec-data_migration"></a>

# Data Migration

Only the payment schema moves. It holds three kinds of data whose validation differs, and the finance projections are rebuilt from one of them.

| Data set | Method | Before the window | In the window | Validation |
| :--- | :--- | :--- | :--- | :--- |
| Payment attempts, token references and settlement records (relational rows) | Change data capture into the new database | Initial snapshot on 2026-02-02; CDC lag watched daily | Pause consumers, wait for lag zero, point the Payments service at the new database, resume | Row counts per table; checksums of every row changed in the last 30 days; attempts by status and by day equal |
| Saved methods and their audit log (relational rows) | Change data capture, deletions included | Same snapshot and stream | Same pause; saved methods are read-only | Count and checksum of all saved methods with their owners; count and last entry of the audit log; no method in the new database whose removal is in the log |
| Ledger streams (event-sourced) | Change data capture of the append-only event table | Same snapshot and stream; every stream compared on 2026-02-09 | Same pause; only the streams changed since that comparison are compared again | Event count and last sequence number per stream equal; a hash chain over each stream's events compared end to end |
| Finance ledger projections | Rebuilt from the ledger in the new database | Rebuild rehearsed on a copy | Rebuild started after the switch | Projection totals by day and by method equal to the old projections |

The pause in step 3 is short because the orchestrator in Ordering already tolerates a slow payment: an order whose authorization is not answered in time is held in `PAYMENT_PENDING` and resolved by the status query every five minutes [9]. Commands that arrive during the pause wait on the broker's queue and are consumed after it. The HTTP endpoints have no queue, so for the pause they accept no writes. A customer can list saved cards and pay with one, but an attempt to add or remove one gets a `503` with `Retry-After`; so does the support screen's lookup, which writes an audit entry. A provider callback also gets a `503`, and the provider repeats it, newly signed, until it is accepted; the next status query after the pause also resolves an authorization whose callback is late [5]. Around 06:00 on an ordinary Tuesday less than one order a second arrives, about 1,300 in 25 minutes. The plan allows for ten a second, so the pause leaves at most about 15,000 commands. The Payments service drains them at 400 a second in under a minute, below the provider's limit of 600 [5].

<a id="sec-cutover"></a>

# Cutover

Steps 2 and 3 are the cut-overs. Both run early on a Tuesday, away from the daily offer at noon, the weekend peak and month-end. Each window is two hours long, and deployments are frozen from one hour before it, three hours in all. Step 3 is the longer one:

| Time | Step | Owner | Go/no-go check |
| :--- | :--- | :--- | :--- |
| Day before, from 08:00 | Compare event count, last sequence number and hash of every ledger stream; note the ledger position reached | Payment team | Every stream matches |
| Day before, 15:00 | Go/no-go: entry criteria, result of the ledger comparison and of the rehearsal, staffing of both teams | Payment team's software architect | All entry criteria met |
| T−1 h | Freeze deployments of the core and the Payments service; confirm CDC lag under five seconds | Payment team lead | Lag under five seconds |
| T 0:00 | Silence the alert on old saga instances for the window; pause the Payments service's consumers and scheduled jobs and set its HTTP endpoints to read-only; commands queue on the broker | Payment team | Queue depth rising; no consumer errors; no write to the old schema |
| T 0:05 | Wait for CDC lag to reach zero; stop CDC | Payment team | Lag zero |
| T 0:10 | Compare row counts, and the last sequence numbers and hashes of the streams changed since the comparison of the day before | Payment team | Every check matches |
| T 0:20 | Switch the Payments service's connection to the new database; revoke its write rights on the old schema | Platform team | Service healthy on the new database |
| T 0:22 | Start the reverse copy from the new database to the old schema, under a database user of its own; write one row to a test table | Payment team | The test row arrives in the old schema; reverse lag under five seconds. Without this check, consumers do not resume |
| T 0:25 | Resume consumers and jobs and open the HTTP endpoints for writes; watch queue depth drain, authorization latency and reverse lag | Payment team | Queue drained within 10 minutes; p99 authorization under 1.2 s; reverse lag under five seconds |
| T 0:40 | Start the rebuild of the finance projections | Payment team | Rebuild progressing |
| T 1:00 | Decision: continue or reverse. On *reverse*, follow the steps below | Head of engineering | Checks and latency normal; no reverse lag |
| T 2:00 | Window closes; alert on old saga instances on again; handover to the Payments service's on-call | Payment team lead | No saga instance left over from the pause |

Consumers resume only once the reverse copy runs, because from that moment the new database takes payments that the old schema must also hold if the team goes back. A reversal, at T 1:00 or on any day before step 4, takes these steps and fits in 30 minutes:

1. Pause the Payments service's consumers and jobs and set its HTTP endpoints to read-only; commands queue on the broker again.
2. Wait until the reverse copy has no lag, then compare the old schema with the new database: attempts by status, the saved methods and their audit log, and the event count, last sequence number and hash of every stream changed since the switch.
3. Stop the reverse copy. Point the Payments service at the old schema and give back its write rights there.
4. Resume the consumers and jobs and open the endpoints for writes. The old finance projections continue from the last ledger position they include.
5. Take a new snapshot before a second attempt; the new database is not reused.

If the comparison in item 2 finds a difference, the service stays on the new database and the team repairs the copy first. Going back to a schema that lacks a payment would be worse than waiting.

Step 2 follows the same shape as step 3, with fewer steps: it moves no data. First the core's consumers are disabled, then the service's are enabled, and then the gateway's routes for saved methods and callbacks are changed. Both deployments use the same schema, so a request or callback that arrives during the change can be answered by either.

<a id="sec-rollback"></a>

# Rollback

Each step until the last is reversible by configuration [1]. The Payment module stays in the core, disabled, until step 4. From the acceptance of step 3 it can no longer be switched on by configuration alone, because its database user is locked and its certificate revoked; a return then goes to the old schema, not to the old module.

| Step | Rollback until | How | Time to roll back |
| :--- | :--- | :--- | :--- |
| 1 | Step 2 starts | Stop the shadow; the core is untouched | Minutes |
| 2 | Step 3 starts | Disable the Payments service's consumers and re-enable the core's; set the gateway's routes back to the core; both use the same schema | Under 10 minutes |
| 3 | Step 4 starts | The five reversal steps above: the reverse copy, which runs from the switch until step 4, has kept the old schema complete, and the Payments service returns to it | Under 30 minutes |
| 4 | — | None by configuration. The previous core release could be deployed again, but its module would find a schema that has been archived | — |

Step 4 is the point of no return, and it starts only after seven days in which nothing but the reverse copy and the comparison of step 3 has read the old schema. A defect found after it is fixed forward in the Payments service.

<a id="sec-validation_and_acceptance"></a>

# Validation and Acceptance

The verification combines the two patterns the handbook gives for capabilities that cannot be switched without evidence: contract tests on the port, and a parallel run whose differences are investigated before the switch [7].

| Check | When | Pass condition |
| :--- | :--- | :--- |
| Contract tests for the payment port and the HTTP endpoints | Every build of the core and of the Payments service, from step 1 | Pass against both deployments, with the generated tests that ask for another customer's method and the tests with forged and late callbacks |
| Shadow comparison | Seven days in step 1 | For every command, the Payments service in shadow builds the same provider request and the same ledger events as the module; it does not call the provider. The broker delivers a copy of every command to a queue of its own for the shadow, so the module still gets each command once. Each listing of saved methods gets the same answer from both. Adding, removing and callbacks would take effect twice, so only the contract tests cover them |
| Reconciliation with the provider | Daily from step 2 | No difference between the ledger and the provider's settlement file |
| Authorization latency | Continuous from step 2 | p99 of the authorization call under 1.2 seconds, a margin below the 1.5-second timeout the saga uses [9] |
| Ledger integrity | Step 3 window and three days after | Event counts, last sequence numbers and stream hashes equal |
| Audit controls | Before step 4 | Security engineering confirms the access group, the approval step and the audit trail |

<a id="sec-decommissioning"></a>

# Decommissioning

In step 4 the Ordering team deletes the Payment module's projects from the core's repository, removes its tests and fakes, and releases the core. The old `payment` schema is exported, kept with the audit evidence for the retention period finance requires, then dropped. The export leaves out saved methods, token references and customer references, because a copy would outlive their removal in the new database. The gateway's old routes are deleted, and the core's payment database user, locked since step 3, is removed. The architecture test that forbade other modules from reaching Payment's implementation is replaced by one that forbids any reference to the payment schema from the core.

<a id="sec-risks"></a>

# Risks

The risk register lists and scores the risks of this extraction. The three that shape this plan:

| Risk | Impact | Mitigation |
| :--- | :--- | :--- |
| A ledger event lost or duplicated in the schema move | High | Pause and drain instead of a live switch; stream hashes compared before resume; reverse copy running before the first payment on the new database |
| The extra network hop slows authorizations at peak | Medium | Ambassador keeps the same timeouts and breaker; latency checked from step 2 against 1.2 seconds, a margin below the 1.5-second timeout |
| A step slips into the spring campaign | Medium | Each step has a decision date; step 4 can wait until after the campaign, because once step 3 is accepted the core has neither the database rights nor the certificate to touch payments, which meets the audit |

<a id="sec-communication"></a>

# Communication

| Audience | What they hear | When | Channel | Owner |
| :--- | :--- | :--- | :--- | :--- |
| Ordering and pricing teams | Freeze windows; what changes in the core's repository | One week before each step | Team channel and stand-up | Payment team lead |
| Finance systems | Projection rebuild in step 3; reconciliation results | Before step 3; daily during steps 2 and 3 | Report | Payment team's software architect |
| Storefront team | The new routes in step 2; the answers of the saved-method endpoints during the pause of step 3 | One week before each step | Team channel | Payment team lead |
| Customer support | That nothing changes for customers, except that saved cards cannot be added, removed or looked up for about 25 minutes in step 3; who to call | Before step 2 and step 3 | Support briefing | Head of engineering |
| Security engineering and internal audit | Evidence for each control | At each decision date | Written note | Payment team's software architect |

<a id="sec-exit_plan"></a>

# Exit Plan

The decision record states the condition that would justify merging the services back [1]: if the audit requirement is withdrawn and the two release cadences converge, the Payments service can return to the core as a module. The exit is cheap for the same reason the extraction is: the interface, the commands and the schema stay as they are.

| Element | Content |
| :--- | :--- |
| Protected boundary | Payment's public interface, the command contracts, the HTTP endpoints and the payment schema |
| Reverse path | The same four steps in reverse order, using the core's module template |
| Trigger | Audit requirement withdrawn, and release cadences of Payment and Ordering within one week of each other for two quarters |
| Estimated effort | About the six weeks of this extraction |

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.5: Extracting Payment into a separate service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 11.3: Service granularity drivers*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch11-decomposition.qmd
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 6.6: Building the checkout's modular core*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch06-modularity.qmd
4. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 18.8: Securing saved payment methods*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch18-secure-software-design.qmd
5. DocForge software architecture examples (2026). *Payment extraction case: illustrative assumptions (cases/payment-extraction/assumptions.yaml)*.
6. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 10.8: Data design for ordering and search*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch10-data-design.qmd
7. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 11.5: Incremental migration patterns*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch11-decomposition.qmd
8. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 11.7: Decomposing the checkout incrementally*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch11-decomposition.qmd
9. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.7: Reference figures and case index*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
