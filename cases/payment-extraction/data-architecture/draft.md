# Data Architecture: Payments Service

*Attempts, the event-sourced ledger and finance projections after Payment leaves the core*

2026-12-14
<a id="sec-scope"></a>

# Scope

This document covers the data the Payments service owns once it leaves the Order service core: payment attempts, the event-sourced ledger of authorizations, captures and refunds, gift-card balances, provider settlement records and the finance projections built from the ledger. The extraction moves this data from the `payment` schema in the core database to a database of its own; the migration plan gives the steps [1]. Orders, carts and customers stay in the core and are out of scope, except for the order reference that links a payment to its order.

The data design does not change with the move. Payment was already event-sourced, kept in its own schema with its own database user, and reached by no join from another module [2]. What changes is where it runs, who may access it and how it is recovered.

This document follows DAMA-DMBOK, 2nd edition (revised 2024). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-data_domains_and_ownership"></a>

# Data Domains and Ownership

Two domains own the data. **Payment** owns attempts, the ledger, token references, gift-card balances and the copy of settlement records; the Payment team is the steward. **Finance** owns the meaning of the finance projections and of settlement, while the Payment team runs them. **Ordering** owns the order reference; Payment stores it but never changes it.

<a id="tbl-data-ownership"></a>**Table 1.** Entities per domain

| Domain | Entities | Owners | Stewards |
| :--- | ---: | :--- | :--- |
| Finance | 1 | Finance systems lead | Payment team |
| Ordering | 1 | Ordering product owner | Ordering team |
| Payment | 5 | Finance systems lead, Payment product owner | Payment team |
| **Total** | **7** |  |  |

<a id="sec-conceptual_model"></a>

# Conceptual Model

An **order reference** has one or more **payment attempts**; the orchestrator in Ordering creates the `payment_attempt_id` and stores it with the order, so that a retried command is recognised [2]. Each attempt has a stream of **ledger events**: authorized, authorization failed, captured, voided, refunded. A **provider token reference** stands for the card or wallet at the provider; the card number never reaches the service. A **gift-card balance** is a stream of its own, debited and credited by ledger events. A **settlement record** is a line of the provider's daily settlement file. **Finance ledger projections** are read models derived from the ledger.

[Figure 1](#fig-payment-er) shows the logical model of the `payment` schema. The order identifier is stored as a reference, not as a foreign key into the ordering schema, because each module's database user has rights only on its own schema [2]; the dashed line marks it.

<a id="fig-payment-er"></a>

![Elements: order_ref (structure), attempt (structure), token (structure), ledger (structure), settlement (structure). Relations: is paid by; funds; records; settles.](draft_files/diagram-1.svg)

Figure 1. Entity-relationship diagram: Payment schema, logical model

The ledger is the record finance needs: the history of authorizations, captures and refunds, which is why event sourcing was kept for Payment and not used for orders [3].

<a id="sec-volumes"></a>

## Volumes

The ledger receives up to 600 events per second at the design peak of 500 order submissions per second [3]. The sizes below are illustrative and derived from an ordinary day of about 100 submissions per second [4].

| Store | Holds | Approximate size | Grows with |
| :--- | :--- | :--- | :--- |
| Ledger streams | Every event since go-live of the core | About 2 TB a year, at about 120 events per second on an ordinary day and 500 bytes per event | Orders and refunds, linearly |
| Attempts tables | One row per attempt, with its current state | About 60 GB a year | Orders |
| Finance projections | Daily and monthly totals by method, currency and market | Under 50 GB | Markets and methods |
| Settlement records | 13 months of provider file lines | About 150 GB | Orders |

<a id="tbl-data-catalog"></a>**Table 3.** Data entity catalog

| Entity | Domain | Owner | Steward |
| :--- | :--- | :--- | :--- |
| Finance ledger projection | Finance | Finance systems lead | Payment team |
| Gift-card balance | Payment | Payment product owner | Payment team |
| Ledger event | Payment | Payment product owner | Payment team |
| Order reference | Ordering | Ordering product owner | Ordering team |
| Payment attempt | Payment | Payment product owner | Payment team |
| Provider token reference | Payment | Payment product owner | Payment team |
| Settlement record | Payment | Finance systems lead | Payment team |

<a id="tbl-data-classification"></a>**Table 4.** Entity classification and lifecycle

| Entity | Classification | System of record | Retention | Quality dimensions |
| :--- | :--- | :--- | :--- | :--- |
| Finance ledger projection | Internal | Derived from ledger events (not a system of record) | Rebuilt on demand; no backup | Timeliness, Consistency |
| Gift-card balance | Confidential | Payment database (ledger streams) | Life of the card plus the period required by tax law | Accuracy, Consistency |
| Ledger event | Restricted | Payment database (ledger streams) | Period required by tax law; never updated or deleted before then | Completeness, Accuracy, Consistency |
| Order reference | Internal | Ordering database | As the order | Validity |
| Payment attempt | Confidential | Payment database (attempts tables) | Period required by tax law; customer reference pseudonymized after 24 months | Uniqueness, Completeness, Consistency |
| Provider token reference | Restricted | Payment database (attempts tables) | Until the attempt is final plus 90 days | Validity |
| Settlement record | Confidential | Provider settlement file | 13 months in the payment database; original files with finance | Completeness, Timeliness |

<a id="sec-data_flows_and_lineage"></a>

# Data Flows and Lineage

[Figure 2](#fig-payment-flow) shows the flows after the extraction. The orchestrator in Ordering sends commands through the broker; the command handler records the attempt, calls the provider through the ambassador and appends the outcome to the ledger. The projector builds the finance projections from the ledger. Reconcile (process 3) compares the ledger with the provider's settlement file every night and lists the differences for finance [5].

<a id="fig-payment-flow"></a>

![The Ordering orchestrator sends payment commands to the command handler, which writes attempts to D1 and appends events to D2 Ledger streams, exchanging authorization requests and outcomes with the payment provider. The projector reads ledger events and writes D3 Finance projections, which finance reads. Reconciliation reads the provider's settlement file and the ledger events, writes D4 Settlement records and sends a differences report to finance.](draft_files/diagram-2.svg)

Figure 2. Data flow diagram: Payment data flow

Lineage runs from the `payment_attempt_id`. Every ledger event carries it with its stream sequence number, every projection row names the last sequence number it includes, and every settlement record names the event it matched. A finance total can therefore be traced to the events behind it, and an event to the order that caused it.

<a id="sec-master_and_reference_data"></a>

# Master and Reference Data

Payment masters no customer or order data. It holds the order reference and a customer reference as identifiers, and asks Ordering or Customer through their interfaces when it needs more. Reference data it owns: the list of payment methods per market and the provider's response codes with their meaning, versioned in the service's repository.

<a id="sec-data_quality"></a>

# Data Quality

- **Uniqueness:** at most one authorization per `payment_attempt_id`, enforced by a unique key and by the command handler's inbox [2].
- **Completeness:** every attempt that leaves `PAYMENT_PENDING` has a final ledger event; the status query every five minutes resolves the ones that do not [5].
- **Accuracy:** the ledger agrees with the provider's settlement file every night.
- **Consistency:** each stream's events are in sequence, without gaps, and projections lag the ledger by a bounded time.

| Dimension | Measure | Threshold | Owner |
| :--- | :--- | :--- | :--- |
| Uniqueness | Attempts with more than one authorization at the provider | Zero | Payment team |
| Completeness | Attempts in `PAYMENT_PENDING` for more than one hour | Zero at the end of each day; any one alerts | Payment team |
| Accuracy | Ledger events without a matching settlement line, and the reverse, after the nightly run | Zero unexplained differences; each one closed by finance within two working days | Finance systems lead |
| Consistency | Gaps or out-of-order sequence numbers in any stream | Zero | Payment team |
| Timeliness | Projection lag behind the ledger | Under 1 minute for 99% of events | Payment team |

The thresholds are illustrative [4].

<a id="sec-metadata"></a>

# Metadata

Each event type has a schema in the service's repository, with a version and a compatibility rule: a new field is optional, and an incompatible change is a new event type. The catalog above records each entity's owner, steward, classification, system of record and retention. The data contract for the three payment commands is the one the core already used, unchanged by the extraction.

<a id="sec-security_and_classification"></a>

# Security and Classification

The audit's controls apply to the whole payment database. Only the Payments service's database user can write it; the access group for people is separate from the core's and every grant is logged [1]. The ledger and the token references are restricted: no person reads them in production except through a recorded break-glass procedure. Card numbers never enter the service; the provider returns a token reference, as the threat model for saved payment methods requires.

The ledger is append-only, and personal data in an append-only store is hard to erase. The design keeps personal data out of the events: an event carries the order reference, a customer reference and amounts, never a name, address or card detail. After 24 months the customer reference in the attempts tables is replaced by a pseudonym, following the core's rule for closed orders [3]; the ledger events then point to a pseudonym that nothing resolves. The data protection officer reviews this approach before step 3 of the migration [4].

| Role | Attempts | Ledger streams | Finance projections | Settlement records |
| :--- | :--- | :--- | :--- | :--- |
| Payments service | Read and write | Append and read | Write | Write |
| Payment team engineers | Read through tools, masked | Break-glass only | Read | Read |
| Finance | — | — | Read | Read |
| Ordering and other core teams | — | — | — | — |
| Database administrators | Administer, no data read | Administer, no data read | Administer | Administer |

<a id="sec-retention_and_lifecycle"></a>

# Retention and Lifecycle

Ledger events and attempts are kept for the period required by tax law and are never changed before then. The broker keeps commands and events for 30 days, so a rebuild that needs older history starts from the ledger, not from the broker [3].

| Store | How data leaves it | Checked by |
| :--- | :--- | :--- |
| Ledger streams | Streams older than the legal period are archived to finance's records store and deleted | Yearly retention review with finance |
| Attempts tables | Customer reference pseudonymized after 24 months; rows deleted with their streams | Monthly job report |
| Token references | Deleted 90 days after the attempt is final | Daily job report |
| Finance projections | Rebuilt from the ledger; old periods dropped when finance closes the year | Finance year-end checklist |
| Settlement records | Deleted after 13 months; finance keeps the original files | Monthly job report |

<a id="sec-recovery"></a>

## Recovery

The payment database keeps the objectives the core's database had: a recovery point of five minutes and a recovery time of one hour, with a restore rehearsed every quarter on a copy [3]. Finance projections are derived and not backed up; they are rebuilt from the ledger. A full rebuild is measured during the migration's rehearsal and recorded here as the projections' recovery time.

<a id="sec-integration_and_interoperability"></a>

# Integration and Interoperability

Payment's interface does not change with the extraction: `authorize`, `capture` and `refund` arrive as commands through the broker, and Payment publishes `PaymentAuthorized` and `PaymentFailed` [2]. Contract tests for the port run against both adapters during the transition, so the core cannot tell which deployment answered [1].

The schema move in step 3 of the migration copies the attempts tables and the ledger by change data capture. The validation is specific to an event-sourced store: per stream, the event count, the last sequence number and a hash over the events are compared before the service writes to the new database. A row count alone would not detect a reordered stream.

No other component reads the payment database. The finance export reads the reporting store, which receives the payment events it needs, so the last cross-schema reader disappeared before the extraction began [2].

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.5: Extracting Payment into a separate service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/appendices/appendix-a-worked-cases.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 6.6: Building the checkout's modular core*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch06-modularity.qmd
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 10.8: Data design for ordering and search*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch10-data-design.qmd
4. DocForge software architecture examples (2026). *Payment extraction case: illustrative assumptions (cases/payment-extraction/assumptions.yaml)*.
5. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.7: Reference figures and case index*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/appendices/appendix-a-worked-cases.qmd
