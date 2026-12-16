# API Design Guidelines: The Checkout

*Rules for the Order API and every HTTP API of the checkout*

2026-12-09
<a id="sec-introduction"></a>

# Introduction

The Order API replaced an API that had grown endpoint by endpoint over eight years [1]. Its design decisions worked: all nine consumer goals needed at most two calls instead of up to six, the first year brought eleven compatible changes and no breaking one, and support tickets about the API fell by two thirds [1]. These guidelines turn those decisions into rules, so that the next API of the checkout starts where the Order API ended.

They apply to every HTTP API the checkout teams build for the web storefront's backend for frontend, the mobile app and the three logistics partners. The query API of the mobile account screens and the order events follow their own guidelines; the event contract is in the AsyncAPI document of this case.

The key words "MUST", "MUST NOT", "REQUIRED", "SHALL", "SHALL NOT", "SHOULD", "SHOULD NOT", "RECOMMENDED", "NOT RECOMMENDED", "MAY", and "OPTIONAL" in this document are to be interpreted as described in BCP 14 [RFC 2119] [RFC 8174] when, and only when, they appear in all capitals, as shown here.

This document follows [RFC 2119 and RFC 8174 (BCP 14): Key words for use in RFCs to indicate requirement levels](https://www.rfc-editor.org/info/bcp14), [RFC 9110: HTTP Semantics (2022)](https://www.rfc-editor.org/rfc/rfc9110), [RFC 9457: Problem Details for HTTP APIs (2023)](https://www.rfc-editor.org/rfc/rfc9457) and [OpenAPI Specification (OpenAPI Initiative)](https://spec.openapis.org/oas/latest.html). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-principles"></a>

# Principles

- **Design first, with the consumers.** The OpenAPI document is the contract. Consumer teams build against its mock server before the provider writes code [1].
- **Goals before endpoints.** Operations come from written consumer goals, each counted in calls.
- **Resources for the shared contract.** Partners need stable, cacheable resources and simple authorization per operation, so the shared contract is resource-oriented; a query API serves only screens whose client the team owns [1].
- **Web standards over house conventions.** HTTP semantics, problem details, RFC 3339 dates and standard headers come before anything of our own.
- **Retries are normal.** Networks fail and clients retry, so every request that creates something is idempotent.

<a id="sec-rules"></a>

# Rules

Each rule has an identifier that design reviews and lint reports quote. A rule that the linter checks names its lint rule; the others are checked in the design review.

<a id="tbl-api-rules-summary"></a>**Table 1.** Rules by category and requirement level

| Category | MUST | MUST NOT | SHOULD | Automated |
| :--- | ---: | ---: | ---: | ---: |
| Contract | 2 | 0 | 2 | 3 |
| Resources | 2 | 0 | 2 | 0 |
| HTTP | 1 | 0 | 0 | 0 |
| Idempotency | 2 | 0 | 0 | 1 |
| Errors | 1 | 1 | 1 | 1 |
| Collections | 1 | 0 | 1 | 1 |
| Versioning | 2 | 1 | 0 | 1 |
| Security | 2 | 1 | 0 | 2 |
| Service levels | 1 | 0 | 0 | 0 |

<a id="tbl-api-rules-contract"></a>**Table 2.** Contract rules

| ID | Level | Rule | Checked by |
| :--- | :--- | :--- | :--- |
| **CON-01** | MUST | Every API MUST be designed first as an OpenAPI 3.1 document, reviewed with its consumers before implementation starts. *Why: Consumer teams built prototypes against the mock server and found the missing tracking numbers before any code was written.* (OpenAPI Specification 3.1) | `oas-valid` |
| **CON-02** | MUST | The OpenAPI document MUST be linted and diffed against the published version in every build. *Why: A breaking change is caught by the build, not by a partner in production.* | `breaking-change` |
| **CON-03** | SHOULD | Each consumer SHOULD have a contract test that runs in the provider's build. *Why: Contract tests show which consumer a change would break.* | — |
| **CON-04** | SHOULD | Each operation SHOULD carry an operationId, a summary and an example per response, including the main exchange written out in full. *Why: Every consumer then sees the same shape of the main call.* | `operation-documented` |

<a id="tbl-api-rules-resources"></a>**Table 3.** Resources rules

| ID | Level | Rule | Checked by |
| :--- | :--- | :--- | :--- |
| **RES-01** | MUST | Resources and operations MUST be derived from written consumer goals and named in the domain language of the Ordering context. *Why: Goals kept every one of the nine consumer tasks within two calls.* | — |
| **RES-02** | SHOULD | A state change that is not a field update SHOULD be modelled as an action resource, such as /v1/orders/{orderId}/cancellation. *Why: Cancellation and payment retry have rules of their own and are audited as requests.* | — |
| **RES-03** | MUST | Work that cannot finish within the request MUST return 202 Accepted with a Location header and a Retry-After hint. *Why: Order placement waits for payment; the client polls the order instead of holding a connection.* (RFC 9110 sections 15.3.3 and 10.2.3) | — |
| **RES-04** | SHOULD | An operation on many items SHOULD be offered as a bulk operation of up to 500 items with a result per item. *Why: One partner's nightly loop fell from 40,000 calls to about eighty.* | — |

<a id="tbl-api-rules-http"></a>**Table 4.** HTTP rules

| ID | Level | Rule | Checked by |
| :--- | :--- | :--- | :--- |
| **HTT-01** | MUST | Methods MUST keep the semantics of RFC 9110: GET and HEAD are safe, and PUT and DELETE are idempotent. *Why: Caches, proxies and retries rely on them.* (RFC 9110 section 9.2) | — |

<a id="tbl-api-rules-idempotency"></a>**Table 5.** Idempotency rules

| ID | Level | Rule | Checked by |
| :--- | :--- | :--- | :--- |
| **IDM-01** | MUST | Every POST request MUST carry an Idempotency-Key header, and the server MUST store the key and its response for 24 hours. *Why: A client that retries after a timeout must not create a second order or a second charge.* | `post-idempotency-key` |
| **IDM-02** | MUST | A repeated key with the same body MUST return the stored response; the same key with a different body MUST return the idempotency-key-conflict problem. *Why: The client learns that it reused a key by mistake instead of getting someone else's order.* | — |

<a id="tbl-api-rules-errors"></a>**Table 6.** Errors rules

| ID | Level | Rule | Checked by |
| :--- | :--- | :--- | :--- |
| **ERR-01** | MUST | Error responses MUST use problem details (application/problem+json) with a type registered in this document. *Why: Clients branch on a stable type, never on text or internal codes.* (RFC 9457) | `error-problem-details` |
| **ERR-02** | MUST NOT | Error responses MUST NOT expose internal codes, stack traces, SQL or the payment provider's decline codes. *Why: They reveal the implementation and tie clients to a provider the service may replace.* | — |
| **ERR-03** | SHOULD | A problem about some items of a request SHOULD list the affected identifiers in an extension member. *Why: The storefront offers the customer a choice for the out-of-stock lines only.* | — |

<a id="tbl-api-rules-collections"></a>**Table 7.** Collections rules

| ID | Level | Rule | Checked by |
| :--- | :--- | :--- | :--- |
| **PAG-01** | MUST | Collections MUST be paginated with an opaque cursor and a limit of at most 100 items. *Why: Offsets skip or repeat orders while new ones arrive.* | `pagination-cursor` |
| **PAG-02** | SHOULD | A collection without a time filter SHOULD apply a default date range, published in the specification. *Why: Unbounded history queries cost the database an order of magnitude more.* | — |

<a id="tbl-api-rules-versioning"></a>**Table 8.** Versioning rules

| ID | Level | Rule | Checked by |
| :--- | :--- | :--- | :--- |
| **VER-01** | MUST | The major version MUST appear in the path as /v1, and only the major version. *Why: Partners route and cache by path.* | — |
| **VER-02** | MUST NOT | A change within a major version MUST NOT remove or rename a field, operation or enumeration value. *Why: Consumers upgrade on their own schedule.* | `breaking-change` |
| **VER-03** | MUST | A major version MUST be announced for retirement at least six months before it is removed, with Deprecation and Sunset headers. *Why: Partners plan their releases twice a year.* (RFC 9745, RFC 8594) | — |

<a id="tbl-api-rules-security"></a>**Table 9.** Security rules

| ID | Level | Rule | Checked by |
| :--- | :--- | :--- | :--- |
| **SEC-01** | MUST | Tokens MUST be validated in the inbound adapter, and object-level authorization MUST be checked in the use case that owns the resource. *Why: An adapter cannot know whose order it is; the use case can.* (OWASP API Security Top 10 (2023), API1) | — |
| **SEC-02** | MUST | Each caller MUST have a rate limit, answered with 429 Too Many Requests and Retry-After when exceeded. *Why: One partner's loop must not slow the storefront; a bulk request counts as one.* (RFC 6585) | `rate-limit-response` |
| **SEC-03** | MUST NOT | URLs MUST NOT carry tokens, payment-method tokens or personal data, because URLs are logged. *Why: Access logs and browser histories keep URLs.* | `no-secrets-in-path` |

<a id="tbl-api-rules-service-levels"></a>**Table 10.** Service levels rules

| ID | Level | Rule | Checked by |
| :--- | :--- | :--- | :--- |
| **SLO-01** | MUST | Each API MUST publish its objectives, rate limits and retirement notice in its specification. *Why: A consumer reads in one place what the API promises and what it expects in return.* | — |

<a id="sec-errors"></a>

# Errors

Errors are problem details with stable types. When the status code says everything, as for 401, 403, 404 and 429, the type is `about:blank` and the title is the status phrase. The types below are the ones the Order API returns; a new type is added here before any API uses it.

<a id="tbl-api-problem-members"></a>**Table 11.** Problem details members (RFC 9457)

| Member | Meaning |
| :--- | :--- |
| `type` | URI that identifies the problem type; `about:blank` when the status code says it all |
| `title` | Short summary of the problem type, the same for every occurrence |
| `status` | HTTP status code of this occurrence |
| `detail` | Explanation of this occurrence, for the client to correct it |
| `instance` | URI that identifies this occurrence |

<a id="tbl-api-problem-types"></a>**Table 12.** Problem types

| Type | Title | Status | When it is used |
| :--- | :--- | :--- | :--- |
| `https://api.harbourline.example/problems/validation-failed` | The request is not valid | 400 | A field is missing or has the wrong format; the invalid fields are listed in an errors extension member |
| `https://api.harbourline.example/problems/idempotency-key-conflict` | The idempotency key was used with a different request | 422 | The Idempotency-Key of a POST was already stored with a different body |
| `https://api.harbourline.example/problems/out-of-stock` | Items are out of stock | 409 | One or more lines can no longer be supplied; the affected line identifiers are listed in a lines extension member |
| `https://api.harbourline.example/problems/order-not-cancellable` | The order can no longer be cancelled | 409 | A cancellation arrives for an order that is shipped |
| `https://api.harbourline.example/problems/bulk-too-large` | The bulk request has too many items | 413 | A bulk tracking update holds more than 500 items; larger uploads use the asynchronous job |

<a id="sec-versioning"></a>

# Versioning and Compatibility

Adding an optional field, an operation, a response or an enumeration value that clients are told to tolerate is compatible. Removing or renaming anything, making an optional field required or narrowing a type is breaking and needs a new major version. The build diffs the specification against the published one and fails on a breaking change within a version [1].

A major version is retired with six months' notice [1]. The notice is given in the changelog and in Deprecation and Sunset headers on every response of the old version.

<a id="sec-security"></a>

# Security

Token validation happens in the inbound adapter; object-level checks happen in the use case that owns the order, because only it knows whose order it is [1]. Each caller has its own rate limit: each partner gets 50 requests per second, and a bulk tracking request counts as one [1]. The threat model of this case lists the threats these rules answer.

<a id="sec-service_levels"></a>

# Service Levels

Every API publishes its objectives in its specification. The Order API answers order placement within 2 seconds for 99 percent of requests at 500 per second, and reads of a single order within 300 milliseconds [1].

<a id="sec-governance"></a>

# Governance and Exceptions

Every pull request that changes an OpenAPI document runs the linter, the breaking-change diff and the consumer contract tests. The design review checks the rules the linter cannot. A team that cannot follow a MUST rule asks the head of engineering for an exception, recorded as a decision record with its reason and expiry date. The ordering team reviews these guidelines every six months and after any incident caused by an API [2].

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 12.7: Designing the Order API*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch12-api-design.qmd
2. DocForge software architecture examples (2026). *Order API case: illustrative assumptions (cases/order-api/assumptions.yaml)*.
