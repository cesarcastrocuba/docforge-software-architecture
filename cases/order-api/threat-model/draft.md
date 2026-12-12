# Threat Model: Saved Payment Methods

*STRIDE per element for the saved-payment-method feature of the Order service*

2026-12-08
<a id="sec-scope_and_assets"></a>

# Scope and Assets

Customers asked to save payment methods for a faster checkout. A previous attempt in the old system had stored partial card data in the order database, logged provider responses in full and checked ownership only in the storefront; a penetration test found that any logged-in customer could list another customer's saved cards by changing an identifier [1]. This model covers the new feature, built in the Payment module of the Order service, from the customer's browser to the provider and back.

It is written for the ordering team, which owns the mitigations, and for security engineering, which approves the model. Each threat's mitigation entered the backlog as an acceptance criterion with an automated test, reviewed by a developer from another team [1]. Likelihood and impact are illustrative ratings for the example [2].

<a id="sec-method"></a>

## Method

1. Draw the data flow of the change with its trust boundaries ([Figure 1](#fig-dfd)).
2. Apply STRIDE per element: processes face all six categories; stores face tampering, repudiation, information disclosure and denial of service; external entities face spoofing and repudiation.
3. Rate likelihood and impact on three levels; the risk level is their product.
4. Write each mitigation as an acceptance criterion with a test, and the four abuse cases as stories with negative tests.
5. Record the residual rating, its status and its owner, and verify with a penetration test before launch.

<a id="sec-assets"></a>

## Assets

| Asset | Classification | Why it matters |
| :--- | :--- | :--- |
| Provider tokens of saved methods | Confidential | Whoever can use a token with the merchant's credentials can charge the customer |
| Display data: last four digits and expiry | Confidential (personal data) | Lets the customer choose a method; reveals what cards a person holds |
| Audit log of add, use and removal | Internal, integrity-critical | The evidence when a customer disputes a charge |
| Provider credentials | Secret | Allow the service to call the provider on the merchant's behalf |
| Ownership of a method by a customer | Integrity-critical | The rule whose absence caused the earlier vulnerability |

Card numbers are not an asset of the service. The provider's hosted fields collect the card number in the browser and return a token, so the card number never crosses into Harbourline's systems [1]. That single design choice keeps the Payment module outside card-data storage obligations, and it is the most important control in this model.

This document follows [STRIDE per element](https://learn.microsoft.com/en-us/azure/security/develop/threat-modeling-tool-threats) and [OWASP Threat Modeling Process](https://owasp.org/www-community/Threat_Modeling_Process). It is aligned with their structure and vocabulary; it is not a certification of conformance.

<a id="sec-data_flow_diagram"></a>

# Data-Flow Diagram

[Figure 1](#fig-dfd) shows the feature's processes, stores and external entities. The browser talks to the web backend for frontend across the internet boundary; the backend for frontend calls the Payment module inside the service boundary; Payment calls the provider across the external boundary, and the provider calls back to a dedicated endpoint [1].

<a id="fig-dfd"></a>

![The customer's browser sends requests to the web backend for frontend, which calls the Payment module. Payment reads and writes the saved-method store, appends to the audit log and writes redacted logs and traces. Payment calls the payment provider; the provider calls back to the callback endpoint, which updates Payment. A support agent uses the support screen, which reads one customer's methods through Payment.](draft_files/diagram-1.svg)

Figure 1. Data flow diagram: Saved payment methods: data flow

| Data store | Holds | Never holds |
| :--- | :--- | :--- |
| D1 Saved methods | Provider token, last four digits for display, expiry date, owner | Card number, security code |
| D2 Audit log | Every add, use and removal with session and device | Tokens |
| D3 Logs and traces | Operational events, redacted | Tokens, card data, e-mail addresses |

<a id="sec-trust_boundaries"></a>

# Trust Boundaries

- **Internet boundary**, between the browser and the backend for frontend: everything from the browser is untrusted. The customer's token stays server-side in the backend for frontend and is never exposed to the browser.
- **Service boundary**, around the backend for frontend, the Payment module, the callback endpoint, the support screen and the three stores: inside it, components authenticate with service identities, and Payment accepts calls only from the backend for frontend, the Order API and the support screen.
- **External boundary**, between Payment and the provider: outbound calls use the provider credentials from the secret store; inbound callbacks are untrusted until their signature, timestamp and replay window are verified.
- **Support boundary**: support agents are staff, not customers, and reach saved methods only through the support role.

<a id="sec-threats"></a>

# Threats

The eleven threats were classified with STRIDE per element [1]. Each is rated with three levels of likelihood and impact; the risk level is their product: 1 to 2 is low, 3 to 4 is medium and 6 to 9 is high.

<a id="tbl-threats"></a>**Table 3.** Threats and computed risk

| ID | Element | STRIDE | Threat | Likelihood | Impact | Risk | Mitigation | Status | Residual |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| T-01 | callback | S | A forged provider callback marks a saved method as verified | Medium | High | High | Signed callbacks with a timestamp and a five-minute replay window, verified before parsing | Mitigated | Low |
| T-02 | payment | T | A customer changes the method identifier in a request to use or list another customer's saved method | High | High | High | Ownership check in every saved-method use case, deny by default; generated negative tests for every operation | Mitigated | Low |
| T-04 | logs | I | Provider tokens appear in logs and traces | High | Medium | High | Redaction of tokens in logs and traces, tested in the pipeline with a canary token | Mitigated | Low |
| T-06 | support | E | The support screen lists any customer's saved methods | Medium | High | High | Separate support role with audited and time-limited access to one customer at a time | Mitigated | Low |
| T-03 | payment | R | A customer denies having added or used a saved method | Medium | Medium | Medium | Audit log of every add, use and removal with session and device | Mitigated | Low |
| T-05 | payment | D | Repeated verification attempts exhaust the provider's rate limit for every customer | Medium | Medium | Medium | Limit of verification attempts per customer and per hour; alert on the provider's throttling responses | Mitigated | Low |
| T-07 | payment | S | A removed method's token is replayed to pay | Low | High | Medium | Removing a method deletes the token at the provider as well as locally (abuse case AC-3) | Mitigated | Low |
| T-08 | bff | T | An oversized or deeply nested request reaches a parser with unsafe defaults | Medium | Medium | Medium | Shared parsing configuration: size and depth limits; no polymorphic deserialization; validated command objects | Mitigated | Low |
| T-09 | payment | S | A client calls the Payment component directly and bypasses the backend for frontend | Low | High | Medium | Payment reachable only from the backend for frontend and the Order API inside the service boundary; service identities | Mitigated | Low |
| T-10 | payment | I | Provider credentials leak from configuration or an image | Low | High | Medium | Credentials from the secret store through workload identity; automatic rotation; no credentials in images | Mitigated | Low |
| T-11 | payment | T | A compromised provider SDK alters requests or exfiltrates tokens | Low | High | Medium | SDK pinned, scanned and listed in the SBOM; signed images; egress only to the provider | Open | Medium |

<a id="sec-coverage"></a>

## Coverage per element

Every element of [Figure 1](#fig-dfd) was examined for each STRIDE category that applies to its kind. A dash means the category does not apply.

| Element | S | T | R | I | D | E |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| Customer browser (external) | Session at the backend for frontend | – | T-03 | – | – | – |
| 1. Web backend for frontend | Customer session | T-08 | T-03 | Token kept server-side | Rate limits | Covered by T-02 |
| 2. Payment module | T-07, T-09 | T-02, T-11 | T-03 | T-10 | T-05 | T-02 |
| 3. Callback endpoint | T-01 | T-08 (shared parsing) | Callback identifiers logged | Covered by D3 (T-04) | Rate limit per source | No privileges beyond the update |
| 4. Support screen | Staff sign-on | Read-only | Audited access | T-06 | – | T-06 |
| D1 Saved methods | – | Only Payment writes | T-03 | Encrypted at rest; tokens only | Storage alerts | – |
| D2 Audit log | – | Append-only store | Itself the evidence | No tokens | Storage alerts | – |
| D3 Logs and traces | – | Append-only store | Access logged | T-04 | Sampling limits | – |
| Payment provider (external) | Mutual authentication | – | Provider records | – | – | – |
| Support agent (external) | Staff sign-on | – | Audited access | – | – | – |

<a id="sec-mitigations"></a>

# Mitigations

The design in Table 18.2 of the handbook groups the mitigations by concern [1].

| Concern | Mitigation | Threats | Owner |
| :--- | :--- | :--- | :--- |
| Domain design | Domain primitives for card tokens, customer identifiers and expiry dates; no raw strings cross a port | T-02, T-08 | Ordering team |
| Input | Strict structured input; shared parsing configuration; signed, time-limited and verified provider callbacks | T-01, T-08 | Ordering team |
| Authorization | Ownership check in every saved-method use case; deny by default; generated negative tests; separate support role | T-02, T-06, T-09 | Ordering team |
| Data protection | No card data in the system; provider tokens only; redaction in logs and traces; delete the token at the provider on removal | T-04, T-07 | Ordering team |
| Secrets | Provider credentials from the secret store through workload identity, rotated automatically | T-10 | Platform team |
| Supply chain | Provider SDK pinned, scanned and covered by the SBOM; signed images | T-11 | Platform team |
| Abuse limits | Verification attempts limited per customer | T-05 | Ordering team |
| Verification | ASVS level 3 for Payment; requirement identifiers in tests; penetration test before launch | All | Security engineering |

The four abuse cases in the backlog are: listing another customer's methods (AC-1), forging a verification callback (AC-2), replaying a removed method's token (AC-3) and exhausting verification attempts (AC-4). AC-3 changed the design: removing a saved method now deletes the token at the provider as well as locally [1].

<a id="sec-residual_risk"></a>

# Residual Risk

The matrix places each threat by its residual likelihood and impact. An open mitigation keeps its rating until it closes.

<a id="tbl-risk-matrix"></a>**Table 6.** Likelihood x impact matrix

| Likelihood \ Impact | Low | Medium | High |
| :--- | :--- | :--- | :--- |
| High | — | T-04 | T-02 |
| Medium | — | T-03, T-05, T-08 | T-01, T-06 |
| Low | — | — | T-07, T-09, T-10, T-11 |

One residual risk remains medium:

| Threat | Why it stays medium | Owner | Decision |
| :--- | :--- | :--- | :--- |
| T-11 compromised provider SDK | Pinning and scanning reduce but cannot remove the risk of a malicious release upstream; egress restriction is not yet enforced | Platform team | Open; egress restriction to the provider before launch, checked by the readiness review |

<a id="sec-assumptions"></a>

# Assumptions and Out of Scope

- The provider's hosted fields collect the card number and return a token; the browser never sends card data to Harbourline [1].
- The provider signs callbacks and keeps tokens until the merchant deletes them.
- The customer's login and session management at the backend for frontend are out of scope; this model trusts the session the backend for frontend validates.
- The provider's own security, card-data obligations and dispute process are out of scope; they are governed by the acquiring contract.
- Insider threats from database administrators are mitigated by encryption at rest and logged sessions, not modelled in detail.

<a id="sec-alternatives"></a>

## Alternatives rejected

| Alternative | Why it was attractive | Why it was rejected |
| :--- | :--- | :--- |
| Encrypted card numbers in Harbourline's own vault | Switch provider without asking customers to re-enter cards | Brings the whole Payment component into card-data obligations: audits, segmentation and key management far beyond the benefit [1] |
| Browser calls the provider and Payment directly | One hop fewer | Exposes the customer's token in the browser and spreads authorization across clients, the condition that caused the earlier vulnerability |

<a id="sec-validation"></a>

# Validation

The pipeline runs the generated access-control suite, static analysis and dependency scanning on every change. A penetration test before launch, which specifically targeted the previous vulnerability, found no way to access another customer's saved methods; it reported two low-severity findings in response headers, fixed before release [1]. The model has since been updated twice for new provider features without design changes, and it is reviewed again when a new element joins the diagram, the provider's callback contract changes or a security incident touches the feature.

# References

1. Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 18.8: Securing saved payment methods*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.0.0/manuscript/chapters/ch18-secure-software-design.qmd
2. DocForge software architecture examples (2026). *Order API case: illustrative assumptions (cases/order-api/assumptions.yaml)*.
