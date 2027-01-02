# Coordinate order placement with an orchestrated saga

2024-06-21
<a id="sec-context"></a>

# Context and Problem Statement

Placing an order takes three steps owned by different parts of the system: reserve stock in Inventory, authorize payment with the external provider through the Payment module, and confirm the order. Each step can fail, and some failures need compensation: a declined payment must release the stock reservation; a reservation lost after authorization must void the authorization [1].

The old checkout ran a distributed transaction across the order and stock databases and then called the provider synchronously with a 60-second timeout. On a busy day the provider slowed down, threads filled, and the whole storefront was unavailable for forty minutes; afterwards, 212 orders had been charged but not recorded [1]. The rebuilt core must acknowledge an order within 2 seconds at p99 at 500 submissions per second even when the provider is slow, and must never charge twice for one attempt [2].

The forces:

- **Visibility.** Operations and customer service must be able to answer "where is this order, and why?" without assembling events from several logs.
- **Compensation.** The logic that undoes steps is material and must be tested as a whole.
- **Ambiguity.** A provider timeout does not say whether the card was charged; the design must model that outcome, not guess it.
- **Coupling.** Whatever coordinates the steps learns about every participant; the coupling must stay in one module the ordering team owns.

How should the steps of order placement be coordinated, and where should their failure handling live?

This document follows [MADR 4.0.0](https://adr.github.io/madr/). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-decision_drivers"></a>

# Decision Drivers

In order of weight:

1. No duplicate charge and no order charged without a record, including after timeouts and crashes.
2. The acknowledgment does not wait for the provider, so its objective holds when the provider degrades.
3. Every order's current step and history can be read in one place.
4. Compensations are specified, owned and testable step by step.
5. The coordination can be built and operated by the ordering team before release.

<a id="sec-considered_options"></a>

# Considered Options

- Orchestrated saga in Ordering, after the acknowledgment
- Choreography of the steps through events
- Synchronous payment inside the order request
- Distributed transaction across the order and stock databases

<a id="sec-decision_outcome"></a>

# Decision Outcome

Chosen option: "Orchestrated saga in Ordering, after the acknowledgment", because it is the only option that meets drivers 1 to 4 together. The orchestrator is a state machine in the Ordering module with durable state per order: it reserves stock, authorizes payment, confirms the order as the pivot, then captures and hands over to fulfilment [1]. While a payment is in progress or its outcome is unknown the order is in `PAYMENT_PENDING`; an unknown outcome is resolved by a status query by `payment_attempt_id` every five minutes and a nightly settlement comparison [2]. Commands and replies travel on the broker through the outbox and each consumer's inbox.

Status: accepted. Synchronous payment is kept in this record as the reference for comparison.

<a id="sec-consequences"></a>

## Consequences

- Good, because the acknowledgment depends only on the API and one short transaction; the provider's latency moves to the saga.
- Good, because the saga's state per order answers "where is this order?" and drives a dashboard of instances by state and age.
- Good, because each compensation is written once, in the orchestrator, and covered by the saga's fault-injection suite.
- Good, because an ambiguous outcome is modelled: no step guesses whether a timed-out call charged the card.
- Bad, because customers can see "We are confirming your payment", and the product must own that wording.
- Bad, because the orchestrator knows every participant's commands and replies; its module is coupled to them.
- Bad, because the design creates three processes that people must run, each with an owner: reconciliation of pending payments, dead-letter review and the alert on old saga instances [1].
- Neutral, because every step needs a timeout and a defined action when it expires; this is work, but work the old design hid.

<a id="sec-confirmation"></a>

## Confirmation

| Test or control | Pass condition |
| :--- | :--- |
| Fault injection on every saga step, killing instances mid-step | Every saga reaches a completed or compensated state |
| Payment returns errors for fifteen minutes at target load | Acknowledgment within objective; every order final after recovery; at most one authorization per `payment_attempt_id` [3] |
| Provider charges and the answer is lost | Status query finds the authorization; the order is confirmed; no second charge |
| Inventory fails after authorization | The authorization is voided and the order rejected with a reason |
| Dashboard and alerts | Saga instances by state and age; page on any instance older than fifteen minutes [1] |
| Readiness review | Each operated process has a runbook that someone other than its author has followed |

Review trigger: a channel needs a final payment answer inside the request; or the number of participants grows enough that the orchestrator becomes a bottleneck for change, measured as more than one team waiting on it in a quarter.

<a id="sec-pros_and_cons"></a>

# Pros and Cons of the Options

## Orchestrated saga in Ordering, after the acknowledgment

- Good, because compensation logic and step timeouts live in one place with durable state.
- Good, because the customer's wait is independent of the provider.
- Good, because it is observable by construction: one row per order says where it is.
- Bad, because an orchestrator is a component to build and operate, coupled to its participants.
- Bad, because pending states are visible to customers.

## Choreography of the steps through events

- Good, because no orchestrator is needed; each participant reacts to events on its own.
- Good, because participants stay loosely coupled to each other.
- Bad, because the compensations would be spread across three components, and nobody could answer "where is this order?" without assembling events [1].
- Bad, because a change to the flow touches every participant's handlers.

## Synchronous payment inside the order request

- Good, because it is the simplest design and gives the customer a final answer at once.
- Bad, because it ties the customer's wait to the provider's latency and cannot meet the 2-second acknowledgment when the provider degrades [1].
- Bad, because a timeout inside the request still leaves the outcome unknown, so reconciliation is needed anyway.

## Distributed transaction across the order and stock databases

- Good, because it would give atomic commit of the order and the reservation.
- Bad, because the provider cannot take part in it, so payment would still need separate handling.
- Bad, because it is the design that caused the forty-minute outage and the 212 unrecorded charges [1].

<a id="sec-more_information"></a>

# More Information

- Derived from the handbook's worked example on resilient order placement, Section 15.7, and the reference design in Appendix A.1.
- The SAD shows the saga in its runtime view: placement, provider timeout, inventory failure after authorization and broker outage.
- The low-level design of the `Order` aggregate gives the state machine the orchestrator drives.
- [ADR-0001: Build the core as a modular monolith, with Catalogue as a separate service](../0001-modular-monolith-first/draft.md)

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 15.7: Making order placement resilient*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch15-distributed-workflows-resilience.qmd
2. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.7: Reference figures and case index*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd
3. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 3.8: Meeting the Order service's scenarios with tactics*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch03-quality-attribute-tactics.qmd
