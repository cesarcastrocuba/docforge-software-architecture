# Data Architecture: Payments Service

*Attempts, the event-sourced ledger and finance projections after Payment leaves the core*

2025-12-15
<a id="sec-scope"></a>

# Scope

This document covers the data the Payments service owns once it leaves the Order service core: payment attempts, the event-sourced ledger of authorizations, captures and refunds, gift-card balances, customers' saved payment methods with their audit log, provider settlement records and the finance projections built from the ledger. The extraction moves this data from the `payment` schema in the core database to a database of its own; the migration plan gives the steps [1]. Orders, carts and customers stay in the core and are out of scope, except for the order reference that links a payment to its order.

The data design does not change with the move. Payment was already event-sourced, kept in its own schema with its own database user, and reached by no join from another module [2]. What changes is where it runs, who may access it and how it is recovered.

This document follows DAMA-DMBOK, 2nd edition (revised 2024). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-data_domains_and_ownership"></a>

# Data Domains and Ownership

Two domains own the data. **Payment** owns attempts, the ledger, token references, gift-card balances, saved payment methods, their audit log and the copy of settlement records; the Payment team is the steward. **Finance** owns the meaning of the finance projections and of settlement, while the Payment team runs them. **Ordering** owns the order reference; Payment stores it but never changes it.

<a id="tbl-data-ownership"></a>**Table 1.** Entities per domain

| Domain | Entities | Owners | Stewards |
| :--- | ---: | :--- | :--- |
| Finance | 1 | Finance systems lead | Payment team |
| Ordering | 1 | Ordering product owner | Ordering team |
| Payment | 8 | Finance systems lead, Payment product owner | Payment team |
| **Total** | **10** |  |  |

<a id="sec-conceptual_model"></a>

# Conceptual Model

An **order reference** has one or more **payment attempts**; the orchestrator in Ordering creates the `payment_attempt_id` and stores it with the order, so that a retried command is recognised [2]. Each attempt has a stream of **ledger events**: authorized, authorization failed, captured, voided, refunded. An attempt is funded in one of three ways. A **provider token reference** stands for a card that the customer entered for this order; the card number never reaches the service. A **saved payment method** belongs to a customer, not to an order: it holds the provider's token, the last four digits and the expiry date [3]. A **gift card** has a **balance**, a stream of its own, debited and credited by ledger events; paying with one involves neither a token nor the provider. The balance is debited when the attempt is authorized, does not change at the capture, and is credited by a void or a refund. An order paid with a gift card and a card has one attempt for each. Every add, use and removal of a saved method, and every lookup by support, is an entry in the **saved-method audit log**. A **settlement record** is a line of the provider's daily settlement file. **Finance ledger projections** are read models derived from the ledger.

[Figure 1](#fig-payment-er) shows the logical model of the `payment` schema. The order identifier is stored as a reference, not as a foreign key into the ordering schema, because each module's database user has rights only on its own schema [2]. The audit log also keeps the identifier of a saved method without a foreign key, because its entries outlive a removed method. A new attempt names exactly one of the token, the saved method and the gift card, as the `AuthorizePayment` command that starts it does. The command carries a gift card's code; the schema keeps only a hash of it, by which the card is found. The first two references are cleared when the token or method is deleted; a later refund needs neither, because it names the provider's own reference to the payment. Selling a gift card credits its balance without an attempt, so a ledger event may name the card alone.

<a id="fig-payment-er"></a>

![Elements: order_ref (structure), attempt (structure), token (structure), saved (structure), audit (structure), gift (structure), ledger (structure), settlement (structure). Relations: is paid by; funds; funds; funds; is logged in; records; balance; is settled by.](draft_files/diagram-1.svg)

Figure 1. Entity-relationship diagram: Payment schema, logical model

The ledger is the record finance needs: the history of authorizations, captures and refunds, which is why event sourcing was kept for Payment and not used for orders [4].

<a id="sec-volumes"></a>

## Volumes

Two figures size the data, and they answer different questions. The rate at the design peak, up to 600 ledger events per second for 500 order submissions [4], sizes the write path. The yearly total, about thirty million orders [4], sizes the storage. Multiplying the peak, or even the 100 orders per second of an ordinary day's busiest minute, by the seconds of a year would overstate the storage many times over: an ordinary day has 82,000 orders [5].

An order has two or three events in its life: authorized, captured and, for some, a refund, a second attempt or a second payment method. The storage below allows for three. At the peak there is little more than one per order, because events follow provider calls and the provider accepts at most 600 a second. The saga asks for the capture as soon as the order is confirmed, but Payment sends waiting authorizations first and gives captures what is left [4]. At 500 orders a second that is 500 authorizations and about 100 captures. The other captures wait in the queue and catch up when the peak has passed, well within the days for which an authorization is valid [5].

<a id="tbl-volumes"></a>**Table 2.** Storage of the payment database, with assumed row sizes [5]

| Store | Holds | Calculation | Approximate size |
| :--- | :--- | :--- | :--- |
| Ledger streams | Every event since go-live of the core | 30 million orders × 3 events × 500 bytes | 45 GB a year; about 70 GB at the time of the move |
| Attempts tables | One row per attempt, with its current state | 30 million × 1.1 attempts × 400 bytes | 13 GB a year; about 20 GB at the time of the move |
| Saved methods and their audit log | One row per saved method; 24 months of log entries | At most one use per order: 30 million × 200 bytes; the methods add under 1 GB | At most 6 GB a year; about 8 GB at the time of the move |
| Settlement records | 13 months of provider file lines | About 33 million lines a year (captures and refunds) × 13/12 × 300 bytes | About 11 GB, steady |
| Finance projections | Daily and monthly totals by method, currency and market | A few thousand rows a day | Under 1 GB a year |

At about 110 GB in all at the time of the move, the first copy of the move takes hours, and a full restore fits in the one-hour recovery time.

<a id="tbl-data-catalog"></a>**Table 3.** Data entity catalog

| Entity | Domain | Owner | Steward |
| :--- | :--- | :--- | :--- |
| Finance ledger projection | Finance | Finance systems lead | Payment team |
| Gift card | Payment | Payment product owner | Payment team |
| Gift-card balance | Payment | Payment product owner | Payment team |
| Ledger event | Payment | Payment product owner | Payment team |
| Order reference | Ordering | Ordering product owner | Ordering team |
| Payment attempt | Payment | Payment product owner | Payment team |
| Provider token reference | Payment | Payment product owner | Payment team |
| Saved payment method | Payment | Payment product owner | Payment team |
| Saved-method audit entry | Payment | Payment product owner | Payment team |
| Settlement record | Payment | Finance systems lead | Payment team |

<a id="tbl-data-classification"></a>**Table 4.** Entity classification and lifecycle

| Entity | Classification | System of record | Retention | Quality dimensions |
| :--- | :--- | :--- | :--- | :--- |
| Finance ledger projection | Internal | Derived from ledger events (not a system of record) | Rebuilt on demand; no backup | Timeliness, Consistency |
| Gift card | Confidential | Payment database (gift cards) | Life of the card plus the period required by tax law | Validity, Uniqueness |
| Gift-card balance | Confidential | Payment database (ledger streams) | Life of the card plus the period required by tax law | Accuracy, Consistency |
| Ledger event | Restricted | Payment database (ledger streams) | Period required by tax law; never updated or deleted before then | Completeness, Accuracy, Consistency |
| Order reference | Internal | Ordering database | As the order | Validity |
| Payment attempt | Confidential | Payment database (attempts tables) | Period required by tax law; customer and saved-method references deleted after 24 months | Uniqueness, Completeness, Consistency |
| Provider token reference | Restricted | Payment database (attempts tables) | Until the attempt is final plus 90 days | Validity |
| Saved payment method | Restricted | Payment database (saved methods) | Until the customer removes it or closes the account; deleted at the provider at the same time | Validity, Accuracy |
| Saved-method audit entry | Confidential | Payment database (saved-method audit log) | 24 months; never updated | Completeness |
| Settlement record | Confidential | Provider settlement file | 13 months in the payment database; original files with finance | Completeness, Timeliness |

<a id="sec-data_flows_and_lineage"></a>

# Data Flows and Lineage

[Figure 2](#fig-payment-flow) shows the flows after the extraction. The orchestrator in Ordering sends commands through the broker; the command handler records the attempt, calls the provider through the ambassador and appends the outcome to the ledger. A gift card needs no call: the handler debits its balance in the ledger. The projector builds the finance projections from the ledger. Reconcile (process 3) compares the ledger with the provider's settlement file every night and lists the differences for finance [6].

<a id="fig-payment-flow"></a>

![The Ordering orchestrator sends payment commands to the command handler, which writes attempts to D1 and appends events to D2 Ledger streams, exchanging authorization requests and outcomes with the payment provider. The projector reads ledger events and writes D3 Finance projections, which finance reads. Reconciliation reads the provider's settlement file and the ledger events, writes D4 Settlement records and sends a differences report to finance.](draft_files/diagram-2.svg)

Figure 2. Data flow diagram: Payment data flow

[Figure 3](#fig-saved-flow) shows the second way in. The HTTP endpoints (process 4) let a customer add, list and remove saved methods and receive the provider's signed callbacks. A callback about an authorization goes to the command handler, which ignores it if the attempt already has that outcome; one about a saved method completes its verification. When a command names a saved method, the handler checks that the customer owns it, reads its token and logs the use.

<a id="fig-saved-flow"></a>

![The backends for frontend and the support screen call the HTTP endpoints, which keep the saved methods and their audit log in D5. The payment provider sends signed callbacks to the endpoints, which pass late authorization outcomes to the command handler. The handler reads the token of a saved method from D5 and logs its use there.](draft_files/diagram-3.svg)

Figure 3. Data flow diagram: Saved payment methods and provider callbacks

Lineage runs from the `payment_attempt_id`. Every ledger event of a payment carries it with its stream sequence number, and with its position in the ledger as a whole, a number that grows across all streams and in whose order the projector reads. Every projection row names the last position it includes, and every settlement record names the event it matched, a capture or a refund, by stream and sequence number. A finance total can therefore be traced to the events behind it, and an event to the order that caused it.

<a id="sec-master_and_reference_data"></a>

# Master and Reference Data

Payment masters no order data, and of a customer's data only the saved payment methods. It holds the order reference and, for 24 months, a customer reference as identifiers, and asks Ordering or Customer through their interfaces when it needs more. Reference data it owns: the list of payment methods per market and the provider's response codes with their meaning, versioned in the service's repository.

<a id="sec-data_quality"></a>

# Data Quality

- **Uniqueness:** at most one authorization per `payment_attempt_id`, enforced by a unique key and by the command handler's inbox [2].
- **Completeness:** every attempt ends with a final ledger event; the status query every five minutes resolves attempts whose outcome is unknown [6].
- **Accuracy:** the ledger agrees with the provider's settlement file every night.
- **Consistency:** each stream's events are in sequence, without gaps, and projections lag the ledger by a bounded time.

| Dimension | Measure | Threshold | Owner |
| :--- | :--- | :--- | :--- |
| Uniqueness | Attempts with more than one authorization at the provider | Zero | Payment team |
| Completeness | Attempts with an unknown outcome for more than one hour | Zero at the end of each day; more than one hundred raise an alert at once | Payment team |
| Accuracy | Ledger events of provider payments without a matching settlement line, and the reverse, after the nightly run | Zero unexplained differences; each one closed by finance within two working days | Finance systems lead |
| Consistency | Gaps or out-of-order sequence numbers in any stream | Zero | Payment team |
| Timeliness | Projection lag behind the ledger | Under 1 minute for 99% of events | Payment team |

The thresholds are illustrative [5].

<a id="sec-metadata"></a>

# Metadata

Each event type has a schema in the service's repository, with a version and a compatibility rule: a new field is optional, and an incompatible change is a new event type. The catalog above records each entity's owner, steward, classification, system of record and retention. The data contracts for the payment commands and the HTTP endpoints are the ones the core already used, unchanged by the extraction.

<a id="sec-security_and_classification"></a>

# Security and Classification

The audit's controls apply to the whole payment database. Only the Payments service's database user can write it; the access group for people is separate from the core's and every grant is logged [1]. The ledger, the token references and the saved methods are restricted: no person reads them in production except through a recorded break-glass procedure. Card numbers never enter the service; the provider returns a token reference, as the threat model for saved payment methods requires [3]. That model's controls move unchanged: the ownership check in every use of a saved method, an audit log to which the service can only append, and a support role that sees one customer's methods at a time, never a token.

The ledger is append-only, and each event is part of a hash chain, so personal data written into it could not be erased without breaking the proof that nothing was changed. The design therefore keeps the link to a person out of the events. An event carries the `payment_attempt_id` or the gift card's identifier, the type, the amount and the time. The customer reference is stored once, on the attempt row, where it can be deleted.

Version 1.0.0 of this document proposed something else: finance had asked for totals per customer, and a customer reference was to be added to each event. Pseudonymizing the attempts tables after 24 months would not have reached those events, which would have named the customer for as long as tax law keeps them. The data protection officer pointed this out in the review, and the field was dropped before any event carried it [5].

<a id="tbl-erasure"></a>**Table 6.** How a payment is separated from the person who made it

| Moment | What happens to the link between a payment and a person |
| :--- | :--- |
| While the order is open and for 24 months after | The attempt row holds the customer reference; support can find a customer's payments |
| 24 months after the order closes | A monthly job deletes the customer reference and the reference to a saved method from the attempt row. Ordering pseudonymizes the order at the same age [4], so following the order reference no longer leads to a person either |
| A customer asks for erasure before that | Token references and saved methods are deleted at once, here and at the provider. The saved-method audit log is kept for its 24 months as evidence in a dispute. The attempt and its events are kept while tax law requires the record; the data protection officer answers with that reason |
| End of the legal period | Attempts and ledger streams are deleted together |

Until the reference is deleted, all of this is personal data. After it is deleted, the attempt and its events are pseudonymous. They still hold the order reference, so they remain personal data under the GDPR, but name no person directly. The access rules below apply throughout.

| Role | Attempts | Saved methods and audit log | Ledger streams | Finance projections | Settlement records |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Payments service | Read and write | Read and write; log append only | Append and read | Write | Write |
| Payment team engineers | Read through tools, masked | Break-glass only | Break-glass only | Read | Read |
| Support agents, through the support screen | One customer at a time | One customer at a time; last four digits and expiry only | — | — | — |
| Finance | — | — | — | Read | Read |
| Ordering and other core teams | — | — | — | — | — |
| Database administrators | Administer, no data read | Administer, no data read | Administer, no data read | Administer | Administer |

<a id="sec-retention_and_lifecycle"></a>

# Retention and Lifecycle

Ledger events and attempts are kept for the period required by tax law and are never changed before then. The broker keeps events for 30 days, so a rebuild that needs older history starts from the ledger, not from the broker [4].

| Store | How data leaves it | Checked by |
| :--- | :--- | :--- |
| Ledger streams | Streams older than the legal period are archived to finance's records store and deleted | Yearly retention review with finance |
| Attempts tables | Customer and saved-method references deleted after 24 months; rows deleted with their streams | Monthly job report |
| Token references | Deleted 90 days after the attempt is final | Daily job report |
| Saved methods | Deleted here and at the provider when the customer removes them or closes the account; the 90-day rule does not apply to them | Daily comparison of removals in the audit log with the table |
| Saved-method audit log | Entries deleted after 24 months | Monthly job report |
| Finance projections | Rebuilt from the ledger; old periods dropped when finance closes the year | Finance year-end checklist |
| Settlement records | Deleted after 13 months; finance keeps the original files | Monthly job report |

<a id="sec-recovery"></a>

## Recovery

The payment database keeps the objectives the core's database had: a recovery point of five minutes and a recovery time of one hour, with a restore rehearsed every quarter on a copy [4]. Finance projections are derived and not backed up; they are rebuilt from the ledger. A full rebuild is measured during the migration's rehearsal and recorded here as the projections' recovery time.

<a id="sec-integration_and_interoperability"></a>

# Integration and Interoperability

Payment's interface does not change with the extraction: the commands `AuthorizePayment`, `CapturePayment`, `VoidAuthorization` and `RefundPayment` arrive through the broker, and Payment publishes `PaymentAuthorized` and `PaymentFailed` [2]. The backends for frontend and the support screen reach saved methods through Payment's HTTP endpoints, and the provider calls back to one of them; the gateway routes all of these to the service. Contract tests for the port and the endpoints run against both deployments during the transition, so no caller can tell which one answered [1].

The schema move in step 3 of the migration copies the attempts tables, the saved methods with their audit log and the ledger by change data capture. The validation is specific to an event-sourced store: per stream, the event count, the last sequence number and a hash over the events are compared before the service writes to the new database. Every stream is compared on the day before, and in the window only those that have changed since. A row count alone would not detect a reordered stream. For saved methods the owner of every row is compared, and that no removed method has come back.

No other component reads the payment database. The finance export reads the reporting store, which receives the payment events it needs, so the last cross-schema reader disappeared before the extraction began [2].

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.5: Extracting Payment into a separate service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 6.6: Building the checkout's modular core*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch06-modularity.qmd
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 18.8: Securing saved payment methods*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch18-secure-software-design.qmd
4. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 10.8: Data design for ordering and search*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch10-data-design.qmd
5. DocForge software architecture examples (2026). *Payment extraction case: illustrative assumptions (cases/payment-extraction/assumptions.yaml)*.
6. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.7: Reference figures and case index*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
