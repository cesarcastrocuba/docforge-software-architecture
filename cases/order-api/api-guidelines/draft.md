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
date: "2026-12-09"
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
      date: "2026-12-09"
      author: "Ordering team"
      changes: "Guidelines drawn from the Order API design decisions, after the first year of operation"
---

# Introduction {#sec-introduction}

The Order API replaced an API that had grown endpoint by endpoint over eight years [@api-handbook-12-7]. Its design decisions worked: all nine consumer goals needed at most two calls instead of up to six, the first year brought eleven compatible changes and no breaking one, and support tickets about the API fell by two thirds [@api-handbook-12-7]. These guidelines turn those decisions into rules, so that the next API of the checkout starts where the Order API ended.

They apply to every HTTP API the checkout teams build for the web storefront's backend for frontend, the mobile app and the three logistics partners. The query API of the mobile account screens and the order events follow their own guidelines; the event contract is in the AsyncAPI document of this case.

<!-- api-conformance -->

<!-- standards -->

# Principles {#sec-principles}

- **Design first, with the consumers.** The OpenAPI document is the contract. Consumer teams build against its mock server before the provider writes code [@api-handbook-12-7].
- **Goals before endpoints.** Operations come from written consumer goals, each counted in calls.
- **Resources for the shared contract.** Partners need stable, cacheable resources and simple authorization per operation, so the shared contract is resource-oriented; a query API serves only screens whose client the team owns [@api-handbook-12-7].
- **Web standards over house conventions.** HTTP semantics, problem details, RFC 3339 dates and standard headers come before anything of our own.
- **Retries are normal.** Networks fail and clients retry, so every request that creates something is idempotent.

# Rules {#sec-rules}

Each rule has an identifier that design reviews and lint reports quote. A rule that the linter checks names its lint rule; the others are checked in the design review.

<!-- api-rules-summary -->

<!-- api-rules -->

# Errors {#sec-errors}

Errors are problem details with stable types. When the status code says everything, as for 401, 403, 404 and 429, the type is `about:blank` and the title is the status phrase. The types below are the ones the Order API returns; a new type is added here before any API uses it.

<!-- api-problem-types -->

# Versioning and Compatibility {#sec-versioning}

Adding an optional field, an operation, a response or an enumeration value that clients are told to tolerate is compatible. Removing or renaming anything, making an optional field required or narrowing a type is breaking and needs a new major version. The build diffs the specification against the published one and fails on a breaking change within a version [@api-handbook-12-7].

A major version is retired with six months' notice [@api-handbook-12-7]. The notice is given in the changelog and in Deprecation and Sunset headers on every response of the old version.

# Security {#sec-security}

Token validation happens in the inbound adapter; object-level checks happen in the use case that owns the order, because only it knows whose order it is [@api-handbook-12-7]. Each caller has its own rate limit: each partner gets 50 requests per second, and a bulk tracking request counts as one [@api-handbook-12-7]. The threat model of this case lists the threats these rules answer.

# Service Levels {#sec-service_levels}

Every API publishes its objectives in its specification. The Order API answers order placement within 2 seconds for 99 percent of requests at 500 per second, and reads of a single order within 300 milliseconds [@api-handbook-12-7].

# Governance and Exceptions {#sec-governance}

Every pull request that changes an OpenAPI document runs the linter, the breaking-change diff and the consumer contract tests. The design review checks the rules the linter cannot. A team that cannot follow a MUST rule asks the head of engineering for an exception, recorded as a decision record with its reason and expiry date. The ordering team reviews these guidelines every six months and after any incident caused by an API [@api-assumptions].
