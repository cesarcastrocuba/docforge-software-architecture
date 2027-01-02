# A change now takes three days; nine months will bring it back to one

*An incident, six principles, one template and a nine-month roadmap*

Architecture forum · 2026-12-14
# A change now takes three days; nine months will bring it back to one

<sub>ARCHITECTURE FORUM · CHECKOUT</sub>

An incident, six principles, one template and a nine-month roadmap

<details>
<summary>Speaker notes</summary>

Four parts: what the November incident taught us, the principles and template that follow from it, the roadmap that brings lead time back, and what we ask you to endorse.

</details>

<sub>THE INCIDENT</sub>

## A convention that no build checked sent customers two or three emails

### What happened

- Broker maintenance, then rebalancing
- Messages redelivered, as allowed
- Notification emailed every delivery

### Why it got through

- Written before the inbox convention
- Nothing in its build tested it

### Why we heard late

- A warning fired in time
- Nobody owned it

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Appendix A.4: Responding to an incident, duplicate notifications*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/appendices/appendix-a-worked-cases.qmd

<details>
<summary>Speaker notes</summary>

About two thousand customers received duplicates; no order or payment was affected. Loyalty, which keeps an inbox, ignored the repeats. Detection took six hours because the warning had no runbook. The fix records the message identifier before the send: at worst one lost email, never a duplicate. The same test, run in the other builds, has since found two more consumers without an inbox.

</details>

## Rules the build enforces

Six principles and the template that carries them

<sub>PRINCIPLES</sub>

## Every principle has a review question and a fitness function

### Data and messages

- Each piece of data has one owner
- Every consumer is idempotent

### Code and contracts

- Ports speak the domain
- Contracts change compatibly

### How we work

- Conventions checked by a machine
- Decisions recorded with a trigger

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 3.7: Fitness functions in the codebase*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch03-quality-attribute-tactics.qmd

<details>
<summary>Speaker notes</summary>

The failing examples in the principles document are our own: the saved-carts proposal before its review breaks the first principle, and the November incident breaks the second. A rule that has no check yet is listed as a guideline.

</details>

<sub>TEMPLATE</sub>

## A new component starts with an inbox, an outbox and traces through the broker

### Code

- Domain core with ports
- Adapters make no decision

### Messaging

- Outbox in the same transaction
- Inbox in every consumer

### Delivery

- One image per commit
- Canary with automatic rollback

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 21.6: From monthly releases to daily deployment*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch21-designing-for-deployment.qmd

<details>
<summary>Speaker notes</summary>

The reference architecture names eight building blocks and how each is realised, with a conformance check per block. Components written before the template are audited and tracked as waivers until they conform.

</details>

## The roadmap

Guardrails first, then providers, pricing and returns

<sub>INVESTMENT</sub>

## Returns, the pricing interface and provider routing take most of the investment

<a id="fig-deck-investment"></a>

![A capability map of the Order service. Returns rules are the darkest, followed by the pricing interface, provider routing, marketplace returns and fitness functions; cart management and order placement are the lightest.](draft_files/diagram-1.svg)

Figure 1. Capability map diagram: Where the evolution invests

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 23.6: Two years of evolving the Order service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch23-evolving-architecture.qmd

<details>
<summary>Speaker notes</summary>

Lead time for returns is three times the service average, and the returns code tops the hotspot report. Returns is replaced rule by rule behind its interface, not rewritten.

</details>

<sub>PLAN</sub>

## Gift orders arrive in the second quarter, marketplace sellers in the third

| Plateau | Ends | Measure at exit |
|:--- |:--- |:--- |
| Guardrails | March | Four fitness functions in every build |
| Providers, pricing and gift orders | June | Second provider in two markets; gift orders on sale |
| Returns and retirements | July | The rules sellers need replaced; HTTP client and events v1 gone |
| Target | September | First sellers live; lead time about a day for two months |

Source: Franz César Castro Cuba (CC BY-SA 4.0) (2026). *Software Architecture Handbook, Section 23.6: Two years of evolving the Order service*. https://github.com/cesarcastrocuba/handbook-software-architecture/blob/v1.11.0/manuscript/chapters/ch23-evolving-architecture.qmd

<details>
<summary>Speaker notes</summary>

Fifteen percent of each iteration goes to debt, and product leadership agreed a quarter of the teams' capacity for the programme as the enabler for marketplace returns. Automatic failover between providers stays a later option behind the same port.

</details>

## The decision

What we ask for

<sub>DECISION</sub>

## We ask you to endorse three things today

### The principles

- Six, each with a check
- Three waivers, with expiry dates

### The template

- Every new component starts from it
- Old consumers audited by January

### The roadmap

- Capacity as agreed
- Plateau exits reviewed by the forum

Source: DocForge software architecture examples (2026). *Platform evolution case: illustrative assumptions (cases/platform-evolution/assumptions.yaml)*.

<details>
<summary>Speaker notes</summary>

The forum reviews the principles after any incident or repeated waiver; the idempotency principle was added that way.

</details>

## First check: the guardrails, on 31 March

The forum reviews each plateau before the next one starts
