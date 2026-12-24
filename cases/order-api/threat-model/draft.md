---
title: "Threat Model: Saved Payment Methods"
subtitle: "STRIDE per element for the saved-payment-method feature of the Order service"
doc_type: "threat-model"
system: "Order service: saved payment methods"
version: "1.4.0"
language: "en"
date: "2025-09-22"
diagram_style: "classic"
data:
  threats: "data/threats.csv"
document_control:
  version: "1.4.0"
  status: "Reviewed"
  owner: "Ordering team"
  reviewers:
    - "Security engineering"
    - "Developer from the catalogue team"
    - "Storefront team"
  approvers:
    - "Security engineering lead"
  history:
    - version: "1.0.0"
      date: "2024-07-01"
      author: "Ordering team"
      changes: "Data-flow diagram of the change and eleven threats with mitigations as acceptance criteria"
    - version: "1.1.0"
      date: "2024-09-09"
      author: "Ordering team"
      changes: "The token-replay abuse case changed the design of removal: the token is deleted at the provider too"
    - version: "1.2.0"
      date: "2024-10-14"
      author: "Ordering team"
      changes: "After the penetration test: ratings confirmed; egress from Payment limited to the provider, so T-11 is accepted with an owner"
    - version: "1.3.0"
      date: "2025-03-10"
      author: "Ordering team"
      changes: "The provider verifies a saved card without a test charge; the result arrives at the same callback endpoint; no new element, no design change"
    - version: "1.4.0"
      date: "2025-09-22"
      author: "Ordering team"
      changes: "The provider's automatic update of expired cards; new callback type added to T-01; no design change"
---

# Scope and Assets {#sec-scope_and_assets}

Customers asked to save payment methods for a faster checkout. A previous attempt in the old system had stored partial card data in the order database, logged provider responses in full and checked ownership only in the storefront; a penetration test found that any logged-in customer could list another customer's saved cards by changing an identifier [@api-handbook-18-8]. This model covers the new feature, built in the Payment module of the Order service, from the customer's browser to the provider and back.

It is written for the ordering team, which owns the mitigations, and for security engineering, which approves the model. Each threat's mitigation entered the backlog as an acceptance criterion with an automated test, reviewed by a developer from another team [@api-handbook-18-8]. Likelihood and impact are illustrative ratings for the example [@api-assumptions].

## Method {#sec-method}

1. Draw the data flow of the change with its trust boundaries (@fig-dfd).
2. Apply STRIDE per element: processes face all six categories; stores face tampering, repudiation, information disclosure and denial of service; external entities face spoofing and repudiation.
3. Rate likelihood and impact on three levels; the risk level is their product.
4. Write each mitigation as an acceptance criterion with a test, and the four abuse cases as stories with negative tests.
5. Record the residual rating, its status and its owner, and verify with a penetration test before launch.

## Assets {#sec-assets}

| Asset | Classification | Why it matters |
| :--- | :--- | :--- |
| Provider tokens of saved methods | Confidential | Whoever can use a token with the merchant's credentials can charge the customer |
| Display data: last four digits and expiry | Confidential (personal data) | Lets the customer choose a method; reveals what cards a person holds |
| Audit log of add, use and removal | Internal, integrity-critical | The evidence when a customer disputes a charge |
| Provider credentials | Secret | Allow the service to call the provider on the merchant's behalf |
| Ownership of a method by a customer | Integrity-critical | The rule whose absence caused the earlier vulnerability |

Card numbers are not an asset of the service. The provider's hosted fields collect the card number in the browser and return a token, so the card number never crosses into Harbourline's systems [@api-handbook-18-8]. This keeps the Payment module outside card-data storage obligations. It does not end every obligation: the page that loads the hosted fields is still in the scope of the merchant's own PCI DSS assessment, which the acquiring contract covers.

<!-- standards -->

# Data-Flow Diagram {#sec-data_flow_diagram}

@fig-dfd shows the feature's processes, stores and external entities. The browser talks to the web backend for frontend (process 1) across the internet boundary; inside the service boundary the backend for frontend calls the Payment module, and places orders through the Order API. An order that uses a saved method carries only its identifier; the order saga sends it to Payment in the `AuthorizePayment` command, on the broker's queue, with the customer reference from the validated token. The command names exactly one payment method; the other two forms, a card token entered for the order and a gift-card code, touch no saved method. The figure draws the Order API and the saga as one process (5). Payment calls the provider across the external boundary, and the provider calls back to a dedicated endpoint [@api-handbook-18-8]. The dashed frames are the zones on either side of each trust boundary.

```diagram
type: dataflow
id: fig-dfd
title: "Saved payment methods: data flow"
orientation: landscape
alt: "Four trust zones: the internet with the customer's browser, support staff with the support agent, the service boundary, and the external payment provider. The browser sends requests to the web backend for frontend, which sends saved-method commands to the Payment module and places orders through the Order API; the Order API and its saga ask Payment, by command, to use a saved method. Payment keeps the saved-method store, appends to the audit log, writes redacted logs and calls the provider. The provider calls back to the callback endpoint, which hands the verified outcome to Payment and writes redacted logs. A support agent uses the support screen, which reads one customer's methods through Payment."
elements:
  - {id: browser, kind: external, label: "Customer browser", at: [0, 0]}
  - {id: bff, kind: process, label: "1. Web backend", at: [0, 1]}
  - {id: audit, kind: store, label: "D2 Audit log", at: [0, 3]}
  - {id: callback, kind: process, label: "3. Callback endpoint", at: [2, 1]}
  - {id: orderapi, kind: process, label: "5. Order API, saga", at: [0, 2]}
  - {id: payment, kind: process, label: "2. Payment module", at: [1, 2]}
  - {id: provider, kind: external, label: "Payment provider", at: [2, 0]}
  - {id: agent, kind: external, label: "Support agent", at: [1, 0]}
  - {id: support, kind: process, label: "4. Support screen", at: [1, 1]}
  - {id: methods, kind: store, label: "D1 Saved methods", at: [1, 3]}
  - {id: logs, kind: store, label: "D3 Logs and traces", at: [2, 2]}
boundaries:
  - {id: internet, label: "Internet", contains: [browser]}
  - {id: staff, label: "Support staff", contains: [agent]}
  - {id: service, label: "Service boundary", contains: [bff, audit, callback, orderapi, payment, support, methods, logs]}
  - {id: external, label: "External provider", contains: [provider]}
relations:
  - {from: browser, to: bff, label: "add, list, remove, pay"}
  - {from: bff, to: payment, label: "add, list, remove"}
  - {from: bff, to: orderapi, label: "place order"}
  - {from: orderapi, to: payment, label: "use a method"}
  - {from: payment, to: provider, label: "verify, charge, delete token"}
  - {from: provider, to: callback, label: "signed callback"}
  - {from: callback, to: payment, label: "verified outcome"}
  - {from: payment, to: methods, label: "token, last four"}
  - {from: payment, to: audit, label: "add, use, remove"}
  - {from: payment, to: logs, label: "redacted"}
  - {from: callback, to: logs, label: "redacted"}
  - {from: agent, to: support, label: "lookup"}
  - {from: support, to: payment, label: "one customer"}
```

| Data store | Holds | Never holds |
| :--- | :--- | :--- |
| D1 Saved methods | Provider token, last four digits for display, expiry date, owner | Card number, security code |
| D2 Audit log | Every add, use and removal with session and device; every lookup from the support screen with the agent | Tokens |
| D3 Logs and traces | Operational events, redacted | Tokens, gift-card codes, card data, e-mail addresses |

# Trust Boundaries {#sec-trust_boundaries}

- **Internet boundary**, between the browser and the backend for frontend: everything from the browser is untrusted. The customer's token stays server-side in the backend for frontend and is never exposed to the browser.
- **Service boundary**, around the backend for frontend, the Order API, the Payment module, the callback endpoint, the support screen and the three stores: inside it, components authenticate with service identities. Payment's saved-method endpoints accept calls only from the backends for frontend and the support screen, and its command queue accepts messages only from Ordering, whose saga asks for every payment of an order.
- **External boundary**, between Payment and the provider: outbound calls use the provider credentials from the secret store; inbound callbacks are untrusted until their signature, timestamp and replay window are verified.
- **Support boundary**: support agents are staff, not customers, and reach saved methods only through the support role.

# Threats {#sec-threats}

The eleven threats were classified with STRIDE per element [@api-handbook-18-8]. Each is rated with three levels of likelihood and impact; the risk level is their product: 1 to 2 is low, 3 to 4 is medium and 6 to 9 is high.

<!-- threat-table -->

## What each threat means and how it is controlled {#sec-threat_detail}

@tbl-threat-detail explains each row, in the words of the acceptance criterion that tests it.

| Threat | What can happen | Control |
| :--- | :----------- | :--------------- |
| T-01 | A forged provider callback marks a saved method as verified | Signed callbacks with a timestamp and a five-minute replay window, verified before parsing |
| T-02 | A customer changes the method identifier in a request to use or list another customer's saved method | Ownership check in every saved-method use case, deny by default, also when the identifier arrives in an `AuthorizePayment` command: the order is then rejected as a declined payment and nothing reaches the provider; generated negative tests for every operation |
| T-03 | A customer denies having added or used a saved method | Audit log of every add, use and removal with session and device |
| T-04 | Provider tokens appear in logs and traces | Redaction of tokens in logs and traces, tested in the pipeline with a canary token |
| T-05 | Repeated verification attempts exhaust the provider's rate limit for every customer | Limit of verification attempts per customer and per hour; alert on the provider's throttling responses |
| T-06 | The support screen lists any customer's saved methods | Separate support role with audited and time-limited access to one customer at a time |
| T-07 | A removed method's token is replayed to pay | Removing a method deletes the token at the provider as well as locally (abuse case AC-3) |
| T-08 | An oversized or deeply nested request reaches a parser with unsafe defaults | Shared parsing configuration: size and depth limits; no polymorphic deserialization; validated command objects |
| T-09 | A client calls the Payment component directly and bypasses the backend for frontend | Payment's endpoints reachable only from the backends for frontend and the support screen, its command queue only from Ordering, all with service identities; only the callback endpoint accepts calls from outside the service boundary |
| T-10 | Provider credentials leak from configuration or an image | Credentials from the secret store through workload identity; automatic rotation; no credentials in images |
| T-11 | A compromised provider SDK alters requests or exfiltrates tokens | SDK pinned, scanned and listed in the SBOM; signed images; egress only to the provider; second reader for each upgrade |

: Threats and controls in detail {#tbl-threat-detail}

## Coverage per element {#sec-coverage}

Every element of @fig-dfd was examined for each STRIDE category that applies to its kind. A dash means the category does not apply.

| Element | S | T | R | I | D | E |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| Customer browser (external) | Session at the backend for frontend | – | T-03 | – | – | – |
| 1. Web backend for frontend | Customer session | T-08 | T-03 | Token kept server-side | Rate limits | Covered by T-02 |
| 2. Payment module | T-07, T-09 | T-02, T-11 | T-03 | T-10 | T-05 | T-02 |
| 3. Callback endpoint | T-01 | T-08 (shared parsing) | Callback identifiers logged | Covered by D3 (T-04) | Rate limit per source | No privileges beyond the update |
| 4. Support screen | Staff sign-on | Read-only | Audited access | T-06 | – | T-06 |
| 5. Order API and saga | T-09 | T-08 (shared parsing) | T-03 | Returns no saved method | Rate limits | T-02 |
| D1 Saved methods | – | Only Payment writes | T-03 | Encrypted at rest; tokens only | Storage alerts | – |
| D2 Audit log | – | Append-only store | Itself the evidence | No tokens | Storage alerts | – |
| D3 Logs and traces | – | Append-only store | Access logged | T-04 | Sampling limits | – |
| Payment provider (external) | Mutual authentication | – | Provider records | – | – | – |
| Support agent (external) | Staff sign-on | – | Audited access | – | – | – |

# Mitigations {#sec-mitigations}

The design in Table 18.2 of the handbook groups the mitigations by concern [@api-handbook-18-8].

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

The four abuse cases in the backlog are: listing another customer's methods (AC-1), forging a verification callback (AC-2), replaying a removed method's token (AC-3) and exhausting verification attempts (AC-4). AC-3 changed the design: removing a saved method now deletes the token at the provider as well as locally [@api-handbook-18-8].

# Residual Risk {#sec-residual_risk}

The matrix places each threat by its likelihood and impact before mitigation, so that a reader sees which mitigations carry the most weight. The threat table above gives the residual level of each.

<!-- risk-matrix -->

With the mitigations tested, ten threats have a low residual level. One remains medium:

| Threat | Why it stays medium | Owner | Decision |
| :--- | :--- | :--- | :--- |
| T-11 compromised provider SDK | Since October 2024 Payment can open connections only to the provider, which stops a malicious release from sending tokens elsewhere. It could still alter requests to the provider itself, and pinning and scanning find only what is already known | Platform team | Accepted by the security engineering lead; every SDK upgrade is read by a second developer, and the nightly settlement comparison would show altered amounts |

# Assumptions and Out of Scope {#sec-assumptions}

- The provider's hosted fields collect the card number and return a token; the browser never sends card data to Harbourline [@api-handbook-18-8].
- The provider signs callbacks and keeps tokens until the merchant deletes them.
- The customer's login and session management at the backend for frontend are out of scope; this model trusts the session the backend for frontend validates.
- Partners also call the Order API. They pay with their own tokens, never with a customer's saved method, so the figure leaves them out.
- Gift cards are out of scope: they are not saved methods, and their balance is in Payment's ledger. An order paid with a gift card and a saved card gives two commands, and the one for the saved card passes every control of this model.
- The provider's own security, card-data obligations and dispute process are out of scope; they are governed by the acquiring contract.
- Insider threats from database administrators are mitigated by encryption at rest and logged sessions, not modelled in detail.

## Alternatives rejected {#sec-alternatives}

| Alternative | Why it was attractive | Why it was rejected |
| :--- | :--- | :--- |
| Encrypted card numbers in Harbourline's own vault | Switch provider without asking customers to re-enter cards | Brings the whole Payment component into card-data obligations: audits, segmentation and key management far beyond the benefit [@api-handbook-18-8] |
| Browser calls the provider and Payment directly | One hop fewer | Exposes the customer's token in the browser and spreads authorization across clients, the condition that caused the earlier vulnerability |

# Validation {#sec-validation}

The pipeline runs the generated access-control suite, static analysis and dependency scanning on every change. A penetration test before launch, which specifically targeted the previous vulnerability, found no way to access another customer's saved methods; it reported two low-severity findings in response headers, fixed before release [@api-handbook-18-8]. The model has since been updated twice for new provider features without design changes [@api-handbook-18-8], and it is reviewed again when a new element joins the diagram, the provider's callback contract changes or a security incident touches the feature.
