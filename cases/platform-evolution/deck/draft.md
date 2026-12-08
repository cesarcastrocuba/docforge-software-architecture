---
title: "Two years on, the core keeps changing in a day because its rules run in the build"
subtitle: "An incident, six principles, one template and a nine-month roadmap"
author: "Architecture forum"
doc_type: "presentation"
language: "en"
template: "modern"
date: "2026-12-14"
topic: "Evolving the Order service two years after the rebuild"
variants: [full, condensed]
---

<!-- layout: title -->
Kicker: Architecture forum · checkout
# Two years on, the core keeps changing in a day because its rules run in the build
An incident, six principles, one template and a nine-month roadmap

Note:
Four parts: what the November incident taught us, the principles and template that follow from it, the roadmap that brings lead time back, and what we ask you to endorse.

---

<!-- layout: cards -->
Kicker: The incident
# A convention that no build checked sent customers two or three emails

## What happened
- Broker maintenance, then rebalancing
- Messages redelivered, as allowed
- Notification emailed every delivery

## Why it got through
- Written before the inbox convention
- Nothing in its build tested it

## Why we heard late
- A warning fired in time [@evo-handbook-a4]
- Nobody owned it

Source: [@evo-handbook-a4]

Note:
About two thousand customers received duplicates; no order or payment was affected. Loyalty, which keeps an inbox, ignored the repeats. Detection took six hours because the warning had no runbook. The fix records the message identifier before the send: at worst one lost email, never a duplicate.

---

<!-- layout: section -->
# Rules the build enforces
Six principles and the template that carries them

---

<!-- layout: cards -->
Kicker: 1 · Principles
# Every principle has a review question and a fitness function

## Data and messages
- Each piece of data has one owner
- Every consumer is idempotent

## Code and contracts
- Ports speak the domain
- Contracts change compatibly

## How we work
- Conventions checked by a machine
- Decisions recorded with a trigger

Source: [@evo-handbook-3-7]

Note:
The failing examples in the principles document are our own: the saved-carts proposal before its review breaks the first principle, and the November incident breaks the second. A rule without a check is a guideline, not a principle.

---

<!-- layout: cards -->
Kicker: 1 · Template
# A new component starts with an inbox, an outbox and traces through the broker

## Code
- Domain core with ports
- Adapters make no decision

## Messaging
- Outbox in the same transaction
- Inbox in every consumer

## Delivery
- One image per commit
- Canary with automatic rollback

Source: [@evo-handbook-21-6]

Note:
The reference architecture names eight building blocks and how each is realised, with a conformance check per block. Components written before the template are audited and tracked as waivers until they conform.

---

<!-- layout: section -->
# The roadmap
Guardrails first, then providers, pricing and returns

---

<!-- layout: content -->
<!-- condensed: keep -->
Kicker: 2 · Investment
# Returns, the pricing interface and provider routing take most of the investment

```diagram
type: capability-map
id: fig-deck-investment
title: "Where the evolution invests"
alt: "A capability map of the Order service. Returns rules are the darkest, followed by the pricing interface, provider routing, marketplace returns and fitness functions; cart management and order placement are the lightest."
heat_scale: investment
legend: auto
min_text: 9
wrap: 3
capabilities:
  - {id: cartpricing, name: Cart and pricing, level: 1, heat: 3}
  - {id: quotes, name: Pricing interface, level: 2, parent: cartpricing, heat: 4}
  - {id: ordering, name: Ordering, level: 1, heat: 2}
  - {id: giftorders, name: Gift orders, level: 2, parent: ordering, heat: 3}
  - {id: payment, name: Payment, level: 1, heat: 3}
  - {id: routing, name: Provider routing, level: 2, parent: payment, heat: 4}
  - {id: returns, name: Returns, level: 1, heat: 5}
  - {id: returnrules, name: Returns rules, level: 2, parent: returns, heat: 5}
  - {id: guardrails, name: Guardrails, level: 1, heat: 4}
  - {id: fitness, name: Fitness functions, level: 2, parent: guardrails, heat: 4}
```

Note:
Lead time for returns is three times the service average, and the returns code tops the hotspot report [@evo-handbook-23-6]. Returns is replaced rule by rule behind its interface, not rewritten.

---

<!-- layout: cards -->
Kicker: 2 · Plan
# Four plateaus, each a stable state with a measure at exit

## Guardrails
- Fitness functions in every build
- Debt ranked by interest

## Providers and pricing
- Second provider, by market
- Pricing behind a port

## Returns and retirements
- Characterization tests first
- HTTP client and events v1 gone

Source: [@evo-handbook-23-6]

Note:
Fifteen percent of each iteration goes to debt, and product leadership agreed a quarter of the teams' capacity for the programme as the enabler for marketplace returns. Automatic failover between providers stays a later option behind the same port.

---

<!-- layout: section -->
# The decision
What we ask for

---

<!-- layout: cards -->
Kicker: 3 · Decision
# We ask you to endorse three things today

## The principles
- Six, each with a check
- Waivers with expiry dates

## The template
- Every new component starts from it
- Old consumers audited by January

## The roadmap
- Capacity as agreed
- Plateau exits reviewed by the forum

Source: [@evo-assumptions]

Note:
The forum reviews the principles after any incident or repeated waiver; the idempotency principle was added that way.

---

<!-- layout: closing -->
# Rules in the build, decisions with triggers, debt with interest
Questions and next steps
