---
title: "Data Architecture: Payments Service"
doc_type: data-architecture
subtitle: "Attempts, the event-sourced ledger and finance projections after Payment leaves the core"
organisation: "Harbourline Outfitters, Payment team"
language: en
date: "2025-12-15"
data:
  entities: "data/entities.csv"
document_control:
  version: "1.1.0"
  status: "Review"
  owner: "Payment team's software architect"
  reviewers:
    - "Ordering team lead"
    - "Finance systems lead"
    - "Security engineering"
    - "Data protection officer"
  approvers:
    - "Head of engineering"
  history:
    - version: "1.0.0"
      date: "2025-12-08"
      author: "Payment team's software architect"
      changes: "Entities, ownership and flows of the payment database after the extraction"
    - version: "1.1.0"
      date: "2025-12-15"
      author: "Payment team's software architect"
      changes: "Recovery objectives, quality thresholds with owners, access by role, retention per store, the schema move's validation; after the data protection officer's review, the customer reference stays out of the ledger events"
---

# Scope {#sec-scope}

This document covers the data the Payments service owns once it leaves the Order service core: payment attempts, the event-sourced ledger of authorizations, captures and refunds, gift-card balances, provider settlement records and the finance projections built from the ledger. The extraction moves this data from the `payment` schema in the core database to a database of its own; the migration plan gives the steps [@pay-handbook-a5]. Orders, carts and customers stay in the core and are out of scope, except for the order reference that links a payment to its order.

The data design does not change with the move. Payment was already event-sourced, kept in its own schema with its own database user, and reached by no join from another module [@pay-handbook-6-6]. What changes is where it runs, who may access it and how it is recovered.

<!-- standards -->

# Data Domains and Ownership {#sec-data_domains_and_ownership}

Two domains own the data. **Payment** owns attempts, the ledger, token references, gift-card balances and the copy of settlement records; the Payment team is the steward. **Finance** owns the meaning of the finance projections and of settlement, while the Payment team runs them. **Ordering** owns the order reference; Payment stores it but never changes it.

<!-- data-ownership -->

# Conceptual Model {#sec-conceptual_model}

An **order reference** has one or more **payment attempts**; the orchestrator in Ordering creates the `payment_attempt_id` and stores it with the order, so that a retried command is recognised [@pay-handbook-6-6]. Each attempt has a stream of **ledger events**: authorized, authorization failed, captured, voided, refunded. A **provider token reference** stands for the card or wallet at the provider; the card number never reaches the service. A **gift-card balance** is a stream of its own, debited and credited by ledger events. A **settlement record** is a line of the provider's daily settlement file. **Finance ledger projections** are read models derived from the ledger.

@fig-payment-er shows the logical model of the `payment` schema. The order identifier is stored as a reference, not as a foreign key into the ordering schema, because each module's database user has rights only on its own schema [@pay-handbook-6-6]; the dashed line marks it.

```diagram
type: er-diagram
id: fig-payment-er
title: "Payment schema, logical model"
entities:
  - {id: order_ref, name: order_reference, attributes: ["PK order_id", "market", "currency"]}
  - {id: attempt, name: payment_attempt, attributes: ["PK payment_attempt_id", "FK order_id", "FK token_ref_id", "customer_ref [0..1]", "amount_minor", "state"]}
  - {id: token, name: provider_token_reference, attributes: ["PK token_ref_id", "provider", "expires_at"]}
  - {id: ledger, name: ledger_event, attributes: ["PK stream_id", "PK sequence", "FK payment_attempt_id", "event_type", "amount_minor", "occurred_at"]}
  - {id: settlement, name: settlement_record, attributes: ["PK file_id", "PK line_no", "FK payment_attempt_id", "settled_amount_minor"]}
relations:
  - {from: order_ref, to: attempt, from_cardinality: one, to_cardinality: one-or-many, label: is paid by, identifying: false}
  - {from: token, to: attempt, from_cardinality: one, to_cardinality: zero-or-many, label: funds}
  - {from: attempt, to: ledger, from_cardinality: one, to_cardinality: one-or-many, label: records}
  - {from: attempt, to: settlement, from_cardinality: zero-or-one, to_cardinality: zero-or-many, label: settles}
```

The ledger is the record finance needs: the history of authorizations, captures and refunds, which is why event sourcing was kept for Payment and not used for orders [@pay-handbook-10-8].

## Volumes {#sec-volumes}

Two figures size the data, and they answer different questions. The rate at the design peak, up to 600 ledger events per second for 500 order submissions [@pay-handbook-10-8], sizes the write path. The yearly total, about thirty million orders [@pay-handbook-10-8], sizes the storage. Multiplying the peak, or even the 100 orders per second of an ordinary day's busiest minute, by the seconds of a year would overstate the storage many times over: an ordinary day has 82,000 orders [@payment-assumptions].

An order has two or three events in its life: authorized, captured and, for some, a refund or a second attempt. The storage below allows for three. At the peak there is little more than one per order, because events follow provider calls and the provider accepts at most 600 a second. The saga asks for the capture as soon as the order is confirmed, but Payment sends waiting authorizations first and gives captures what is left. At 500 orders a second that is 500 authorizations and about 100 captures. The other captures wait in the queue and catch up when the peak has passed, well within the days for which an authorization is valid [@payment-assumptions].

| Store | Holds | Calculation | Approximate size |
| :--- | :--- | :--- | :--- |
| Ledger streams | Every event since go-live of the core | 30 million orders × 3 events × 500 bytes | 45 GB a year; about 70 GB at the time of the move |
| Attempts tables | One row per attempt, with its current state | 30 million × 1.1 attempts × 400 bytes | 13 GB a year; about 20 GB at the time of the move |
| Settlement records | 13 months of provider file lines | 33 million lines a year × 13/12 × 300 bytes | About 11 GB, steady |
| Finance projections | Daily and monthly totals by method, currency and market | A few thousand rows a day | Under 1 GB a year |

: Storage of the payment database, with assumed row sizes [@payment-assumptions] {#tbl-volumes}

At little more than 100 GB in all, the first copy of the move takes hours, and a full restore fits in the one-hour recovery time.

<!-- data-catalog -->

# Data Flows and Lineage {#sec-data_flows_and_lineage}

@fig-payment-flow shows the flows after the extraction. The orchestrator in Ordering sends commands through the broker; the command handler records the attempt, calls the provider through the ambassador and appends the outcome to the ledger. The projector builds the finance projections from the ledger. Reconcile (process 3) compares the ledger with the provider's settlement file every night and lists the differences for finance [@swa-handbook-a7].

```diagram
type: dataflow
id: fig-payment-flow
title: "Payment data flow"
alt: "The Ordering orchestrator sends payment commands to the command handler, which writes attempts to D1 and appends events to D2 Ledger streams, exchanging authorization requests and outcomes with the payment provider. The projector reads ledger events and writes D3 Finance projections, which finance reads. Reconciliation reads the provider's settlement file and the ledger events, writes D4 Settlement records and sends a differences report to finance."
orientation: landscape
elements:
  - {id: ordering, kind: external, label: "Ordering orchestrator", at: [0, 0]}
  - {id: handler, kind: process, label: "1. Command handler", at: [0, 1]}
  - {id: provider, kind: external, label: "Payment provider", at: [0, 2]}
  - {id: attempts, kind: store, label: "D1 Attempts", at: [1, 0]}
  - {id: ledger, kind: store, label: "D2 Ledger streams", at: [1, 1]}
  - {id: recon, kind: process, label: "3. Reconcile", at: [1, 2]}
  - {id: settlement, kind: store, label: "D4 Settlement records", at: [1, 3]}
  - {id: projector, kind: process, label: "2. Projector", at: [2, 0]}
  - {id: finance, kind: external, label: "Finance", at: [2, 2]}
  - {id: projections, kind: store, label: "D3 Finance projections", at: [2, 1]}
relations:
  - {from: ordering, to: handler, label: "payment commands"}
  - {from: handler, to: provider, label: "authorize, capture"}
  - {from: provider, to: handler, label: "outcomes"}
  - {from: handler, to: attempts, label: "attempt state"}
  - {from: handler, to: ledger, label: "events"}
  - {from: ledger, to: projector, label: "events"}
  - {from: projector, to: projections, label: "totals"}
  - {from: projections, to: finance, label: "reports"}
  - {from: ledger, to: recon, label: "events"}
  - {from: provider, to: recon, label: "settlement file"}
  - {from: recon, to: settlement, label: "matched lines"}
  - {from: recon, to: finance, label: "differences"}
```

Lineage runs from the `payment_attempt_id`. Every ledger event carries it with its stream sequence number, every projection row names the last sequence number it includes, and every settlement record names the event it matched. A finance total can therefore be traced to the events behind it, and an event to the order that caused it.

# Master and Reference Data {#sec-master_and_reference_data}

Payment masters no customer or order data. It holds the order reference and, for 24 months, a customer reference as identifiers, and asks Ordering or Customer through their interfaces when it needs more. Reference data it owns: the list of payment methods per market and the provider's response codes with their meaning, versioned in the service's repository.

# Data Quality {#sec-data_quality}

- **Uniqueness:** at most one authorization per `payment_attempt_id`, enforced by a unique key and by the command handler's inbox [@pay-handbook-6-6].
- **Completeness:** every attempt ends with a final ledger event; the status query every five minutes resolves attempts whose outcome is unknown [@swa-handbook-a7].
- **Accuracy:** the ledger agrees with the provider's settlement file every night.
- **Consistency:** each stream's events are in sequence, without gaps, and projections lag the ledger by a bounded time.

| Dimension | Measure | Threshold | Owner |
| :--- | :--- | :--- | :--- |
| Uniqueness | Attempts with more than one authorization at the provider | Zero | Payment team |
| Completeness | Attempts with an unknown outcome for more than one hour | Zero at the end of each day; more than one hundred raise an alert at once | Payment team |
| Accuracy | Ledger events without a matching settlement line, and the reverse, after the nightly run | Zero unexplained differences; each one closed by finance within two working days | Finance systems lead |
| Consistency | Gaps or out-of-order sequence numbers in any stream | Zero | Payment team |
| Timeliness | Projection lag behind the ledger | Under 1 minute for 99% of events | Payment team |

The thresholds are illustrative [@payment-assumptions].

# Metadata {#sec-metadata}

Each event type has a schema in the service's repository, with a version and a compatibility rule: a new field is optional, and an incompatible change is a new event type. The catalog above records each entity's owner, steward, classification, system of record and retention. The data contract for the payment commands is the one the core already used, unchanged by the extraction.

# Security and Classification {#sec-security_and_classification}

The audit's controls apply to the whole payment database. Only the Payments service's database user can write it; the access group for people is separate from the core's and every grant is logged [@pay-handbook-a5]. The ledger and the token references are restricted: no person reads them in production except through a recorded break-glass procedure. Card numbers never enter the service; the provider returns a token reference, as the threat model for saved payment methods requires.

The ledger is append-only, and each event is part of a hash chain, so personal data written into it could not be erased without breaking the proof that nothing was changed. The design therefore keeps the link to a person out of the events. An event carries the `payment_attempt_id`, the type, the amount and the time. The customer reference is stored once, on the attempt row, where it can be deleted.

Version 1.0.0 of this document proposed something else: finance had asked for totals per customer, and a customer reference was to be added to each event. Pseudonymizing the attempts tables after 24 months would not have reached those events, which would have named the customer for as long as tax law keeps them. The data protection officer pointed this out in the review, and the field was dropped before any event carried it [@payment-assumptions].

| Moment | What happens to the link between a payment and a person |
| :--- | :--- |
| While the order is open and for 24 months after | The attempt row holds the customer reference; support can find a customer's payments |
| 24 months after the order closes | A monthly job deletes the customer reference from the attempt row. Ordering pseudonymizes the order at the same age [@pay-handbook-10-8], so following the order reference no longer leads to a person either |
| A customer asks for erasure before that | Token references are deleted at once, here and at the provider. The attempt and its events are kept while tax law requires the record; the data protection officer answers with that reason |
| End of the legal period | Attempts and ledger streams are deleted together |

: How a payment is separated from the person who made it {#tbl-erasure}

Until the reference is deleted, all of this is personal data and the access rules below apply to it.

| Role | Attempts | Ledger streams | Finance projections | Settlement records |
| :--- | :--- | :--- | :--- | :--- |
| Payments service | Read and write | Append and read | Write | Write |
| Payment team engineers | Read through tools, masked | Break-glass only | Read | Read |
| Finance | — | — | Read | Read |
| Ordering and other core teams | — | — | — | — |
| Database administrators | Administer, no data read | Administer, no data read | Administer | Administer |

# Retention and Lifecycle {#sec-retention_and_lifecycle}

Ledger events and attempts are kept for the period required by tax law and are never changed before then. The broker keeps events for 30 days, so a rebuild that needs older history starts from the ledger, not from the broker [@pay-handbook-10-8].

| Store | How data leaves it | Checked by |
| :--- | :--- | :--- |
| Ledger streams | Streams older than the legal period are archived to finance's records store and deleted | Yearly retention review with finance |
| Attempts tables | Customer reference deleted after 24 months; rows deleted with their streams | Monthly job report |
| Token references | Deleted 90 days after the attempt is final | Daily job report |
| Finance projections | Rebuilt from the ledger; old periods dropped when finance closes the year | Finance year-end checklist |
| Settlement records | Deleted after 13 months; finance keeps the original files | Monthly job report |

## Recovery {#sec-recovery}

The payment database keeps the objectives the core's database had: a recovery point of five minutes and a recovery time of one hour, with a restore rehearsed every quarter on a copy [@pay-handbook-10-8]. Finance projections are derived and not backed up; they are rebuilt from the ledger. A full rebuild is measured during the migration's rehearsal and recorded here as the projections' recovery time.

# Integration and Interoperability {#sec-integration_and_interoperability}

Payment's interface does not change with the extraction: the commands `AuthorizePayment`, `CapturePayment`, `VoidAuthorization` and `RefundPayment` arrive through the broker, and Payment publishes `PaymentAuthorized` and `PaymentFailed` [@pay-handbook-6-6]. Contract tests for the port run against both adapters during the transition, so the core cannot tell which deployment answered [@pay-handbook-a5].

The schema move in step 3 of the migration copies the attempts tables and the ledger by change data capture. The validation is specific to an event-sourced store: per stream, the event count, the last sequence number and a hash over the events are compared before the service writes to the new database. A row count alone would not detect a reordered stream.

No other component reads the payment database. The finance export reads the reporting store, which receives the payment events it needs, so the last cross-schema reader disappeared before the extraction began [@pay-handbook-6-6].
