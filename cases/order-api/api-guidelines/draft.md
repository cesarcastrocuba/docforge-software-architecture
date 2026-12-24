---
title: "API Design Guidelines: The Checkout"
subtitle: "Rules for the Order API and every HTTP API of the checkout"
doc_type: "api-guidelines"
scope: "HTTP APIs of the checkout for the storefront, the mobile app and logistics partners"
openapi_version: "3.1"
version: "1.0.0"
status: "Approved"
owner: "Ordering team"
language: "en"
date: "2025-08-18"
data:
  rules: "data/rules.yaml"
  problems: "data/problems.yaml"
document_control:
  version: "1.0.0"
  status: "Approved"
  owner: "Ordering team"
  reviewers:
    - "Mobile team lead"
    - "Partner integration lead"
    - "Security engineering"
  approvers:
    - "Head of engineering"
  history:
    - version: "1.0.0"
      date: "2025-08-18"
      author: "Ordering team"
      changes: "Guidelines drawn from the Order API design decisions, after the first year of operation"
---

# Introduction {#sec-introduction}

The Order API replaced an API that had grown endpoint by endpoint over eight years [@api-handbook-12-7]. After its first year, all nine consumer goals need at most two calls instead of up to six, eleven compatible changes and no breaking one have been released, and support tickets about the API have fallen by two thirds [@api-handbook-12-7]. One more HTTP API is planned, for saved carts, and the one for saved payment methods, live since October 2024, will be brought in line. The people who work on them asked which of these decisions they should copy. These guidelines answer that question.

They apply to every HTTP API the checkout teams build for the web storefront's backend for frontend, the mobile app and the three logistics partners. The query API of the mobile account screens and the order events follow their own guidelines; the event contract is in the AsyncAPI document of this case.

They are short on purpose. A decision became a rule only if it met two tests: ignoring it had caused harm in the old API or in the first year of the new one, and a reviewer can tell whether an API follows it. Naming preferences and house style were left to the linter's configuration.

<!-- api-conformance -->

<!-- standards -->

# Principles {#sec-principles}

- **Design first, with the consumers.** The OpenAPI document is the contract. Consumer teams build against its mock server before the provider writes code [@api-handbook-12-7].
- **Goals before endpoints.** Operations come from written consumer goals, each counted in calls. The table shows four of the nine goals of the Order API and the rules that shaped them.
- **Resources for the shared contract.** Partners need stable, cacheable resources and simple authorization per operation, so the shared contract is resource-oriented; a query API serves only screens whose client the team owns [@api-handbook-12-7].
- **Web standards over house conventions.** HTTP semantics, problem details, RFC 3339 dates and standard headers come before anything of our own.
- **Retries are normal.** Networks fail and clients retry, so every request that creates something is idempotent.

| Consumer goal | Before | Now | Rules |
| --- | --- | --- | --- |
| Place an order and know its outcome | The request waited for payment | One `POST` answered `202`, then a read of the order | RES-03, IDM-01 |
| Show a customer's order history | One call per order after the list | One paged list with the fields of a history screen | PAG-01, PAG-02 |
| Cancel before shipment | A status field anyone could set | One `POST` to the order's cancellation | RES-02, ERR-01 |
| Update tracking for many shipments | 40,000 calls a night from one partner | About eighty calls of up to 500 items | RES-04, SEC-02 |

: Goals, calls and the rules behind them [@api-handbook-12-7] [@api-assumptions] {#tbl-goals}

# Rules {#sec-rules}

Each rule has an identifier that design reviews and lint reports quote. A rule that the linter checks names its lint rule; the others are checked in the design review.

<!-- api-rules-summary -->

<!-- api-rules -->

# Errors {#sec-errors}

Errors are problem details with stable types. The table is the registry. The Order API returns all of these types, its OpenAPI document names them, and the build of any API fails when it names a type that is not in the registry. A new API reuses a type whose meaning fits and adds a new one here before using it.

RFC 9457 allows the type `about:blank` when the status code says everything. The checkout does not use it, because partners' clients branch on `type` alone, and one rule without exceptions was simpler to explain to them [@api-assumptions].

<!-- api-problem-types -->

Three choices in the registry need a reason. A stranger's order returns the same `404` as an order that does not exist, so that identifiers cannot be probed. An out-of-stock line and a wrong state are both `409`, because the request was well formed and the state of the order or the stock refuses it. Validation returns `422` also when the body cannot be read, so a client handles one type for every mistake in what it sent.

# Versioning and Compatibility {#sec-versioning}

Adding an optional field, an operation, a problem type or an enumeration value that clients are told to tolerate is compatible. Removing or renaming anything, making an optional field required or narrowing a type is breaking and needs a new major version. The build diffs the specification against the published one and fails on a breaking change within a version [@api-handbook-12-7].

Some changes are compatible for the diff and still surprise a consumer: a new default, a lower limit, a different sort order. The default date range of June 2025 was one. The provider announces such a change to each consumer before release and watches its calls for two weeks after [@api-assumptions].

A major version is retired with six months' notice [@api-handbook-12-7]. The notice is given in the changelog and in Deprecation and Sunset headers on every response of the old version.

# Security {#sec-security}

Token validation happens in the inbound adapter; object-level checks happen in the use case that owns the order, because only it knows whose order it is [@api-handbook-12-7]. Each caller has its own rate limit: each partner gets 50 requests per second, and a bulk tracking request counts as one [@api-handbook-12-7]. The rule about ownership comes from a real failure: in the old system a logged-in customer could list another customer's saved cards by changing an identifier, because only the storefront checked whose they were [@api-handbook-18-8].

# Service Levels {#sec-service_levels}

Every API publishes its objectives in its specification. The Order API answers order placement within 2 seconds for 99 percent of requests at 500 per second, and reads of a single order within 300 milliseconds [@api-handbook-12-7]. A new API states its own figures: the slowest answer its consumer's screen or job can accept, measured at the provider, and the load at which it holds. Where nobody can name the figure, the team publishes the measured value without a promise and sets an objective after three months of use [@api-assumptions].

# Governance and Exceptions {#sec-governance}

Every pull request that changes an OpenAPI document runs the linter, the breaking-change diff and the consumer contract tests. The design review checks the rules the linter cannot. An API that exists already is brought in line at its next major version, never by a breaking change made for the guidelines' sake.

A team that cannot follow a MUST rule asks the head of engineering for an exception, recorded as a decision record with its reason and expiry date. One is in force at this version: the endpoint for the payment provider's callbacks accepts a `POST` without an `Idempotency-Key`, against IDM-01. The provider sets the format of its callbacks, and the identifier of the payment attempt or saved method inside them has the same effect. The exception is checked again in August 2026 [@api-assumptions].

The ordering team reviews the guidelines every six months and after any incident caused by an API. The review removes a rule that has caught nothing and that nobody would miss.
