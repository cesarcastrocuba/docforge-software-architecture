# Expose orders through a resource-oriented API, versioned by major version in the path

2024-06-24
<a id="sec-context"></a>

# Context and Problem Statement

The rebuilt checkout needs a new Order API for the web storefront, the mobile app and three logistics partners [1]. The old API had grown endpoint by endpoint over eight years: some consumer goals needed up to six calls, partners polled in loops of tens of thousands of calls a night, and every change risked breaking a consumer nobody had listed.

Workshops with each consumer produced nine goals. Their needs differ. Partners want stable, cacheable resources, simple authorization per operation and paging they can automate. The mobile team wants account screens that change often and fetch exactly what each screen shows. The storefront wants to place an order and learn its outcome without holding a request open while payment is confirmed.

The API will outlive its first consumers, and partners change their integrations slowly. A choice of style and of versioning policy made now will be hard to reverse once partners depend on it.

Which interface style should the Order API use for its consumers, and how should it evolve without breaking them?

This document follows [MADR 4.0.0](https://adr.github.io/madr/). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-decision_drivers"></a>

# Decision Drivers

In order of weight:

1. Partners can integrate once and rely on the contract for years: stable resources, standard paging and caching, per-operation authorization.
2. Every consumer goal takes at most two calls.
3. The API evolves with compatible changes inside a version, and a breaking change is visible and planned.
4. The order-placement path has predictable cost, so its latency objective holds at 500 placements per second.
5. The mobile team can change its screens without waiting for the ordering team.

<a id="sec-considered_options"></a>

# Considered Options

- Resource-oriented API for the shared contract, with a query API only for the mobile account screens
- A single query API for every consumer
- A remote-procedure API with operations such as `placeOrder` and `cancelOrder`

<a id="sec-decision_outcome"></a>

# Decision Outcome

Chosen option: "Resource-oriented API for the shared contract, with a query API only for the mobile account screens", because it is the only option that meets drivers 1, 3 and 4 together while keeping 5 for the one consumer that needs it [1]. Orders are resources; actions that are not simple updates, cancellation and payment retry, are action resources; order placement is a long-running operation that answers `202 Accepted` with the order in a pending state. The contract is designed first in OpenAPI and versioned by major version in the path: compatible changes stay within a version, and a version is retired with six months' notice. Changes are pushed to clients as events, specified separately.

Status: accepted.

<a id="sec-consequences"></a>

## Consequences

- Good, because partners get standard paging, caching and per-operation scopes, and the contract can be read in one place.
- Good, because the build lints the contract and diffs it against the last release, so a breaking change fails the build instead of a consumer.
- Good, because the placement path has no query cost to bound: it is one known operation with one latency objective.
- Good, because every consumer goal needs at most two calls, compared with up to six before [1].
- Bad, because two styles exist side by side: the ordering team runs a query API for the mobile screens, with its own cost limits and monitoring.
- Bad, because a version in the path means two versions must run in parallel for six months whenever a breaking change is unavoidable.
- Bad, because design-first adds a step before code: each consumer prototypes against the mock server before the provider is built.

<a id="sec-confirmation"></a>

## Confirmation

| Check | Pass condition |
| :--- | :--- |
| Contract lint in the provider build | The style rules pass: resource names, problem details, cursor pagination, `Idempotency-Key` on every `POST` |
| Contract diff against the last release | No breaking change inside v1 |
| Consumer-driven contract tests | Every consumer's expectations pass against the provider in every build |
| Prototype against the mock server | Each consumer team runs one before implementation starts |
| Calls per goal | Each of the nine goals needs at most two calls, checked against the goal table |

Review trigger: a third consumer asks for screen-shaped queries, which would suggest widening the query API; or two breaking changes are needed within a year, which would suggest the resources are drawn wrongly.

<a id="sec-pros_and_cons"></a>

# Pros and Cons of the Options

## Resource-oriented API for the shared contract, with a query API only for the mobile account screens

- Good, because resources, standard HTTP semantics and problem details are what partners already know how to consume.
- Good, because caching and paging work without custom client code.
- Good, because the query API stays where the team owns the client and screens change often.
- Bad, because two styles must be documented, secured and monitored.

## A single query API for every consumer

- Good, because the mobile team could shape every request to its screens.
- Good, because one style would serve every consumer.
- Bad, because partners need stable, cacheable resources and simple authorization per operation, which a query API makes harder [1].
- Bad, because the order-placement path would need query cost limits, and its latency would depend on what a client asks for.

## A remote-procedure API with operations such as `placeOrder` and `cancelOrder`

- Good, because operations match the use cases one to one.
- Good, because it is quick to implement.
- Bad, because partners get no standard way to page or cache [1].
- Bad, because it is harder to evolve without versions: each new need tends to become a new operation, which is how the old API grew.

<a id="sec-more_information"></a>

# More Information

- Derived from the handbook's worked example on designing the Order API, Section 12.7.
- The contract and its rules are in ORDER-API-v1, the interface specification of this case; events are in ORDER-EVENTS-v1.
- The record is reviewed after the first year of use, against the count of compatible and breaking changes in that year.

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 12.7: Designing the Order API*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch12-api-design.qmd
