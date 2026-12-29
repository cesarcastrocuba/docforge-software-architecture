# DocForge software architecture examples

Worked cases from the *Software Architecture Handbook*, each with the design
documents a software architect writes for it, built with
[DocForge](https://github.com/cesarcastrocuba/docforge) and its Architecture
package.

The [solutions architecture examples](https://github.com/cesarcastrocuba/docforge-solutions-architecture)
take the reference checkout as a whole platform. This repository zooms in: the
cases stay inside the Order service and the web storefront of the same checkout,
and record how they are structured, modelled, exposed, tested, evolved and run.

The library has a case site for each of its handbooks.
Architecture: [enterprise architecture](https://cesarcastrocuba.github.io/docforge-enterprise-architecture/), [solutions architecture](https://cesarcastrocuba.github.io/docforge-solutions-architecture/) and software architecture (this site).
Security: [security architecture](https://cesarcastrocuba.github.io/docforge-security-architecture/), [secure software delivery](https://cesarcastrocuba.github.io/docforge-secure-software-delivery/) and [detection and response](https://cesarcastrocuba.github.io/docforge-detection-response/).
AI: [AI governance](https://cesarcastrocuba.github.io/docforge-enterprise-ai-governance/), [AI systems architecture](https://cesarcastrocuba.github.io/docforge-ai-systems-architecture/) and [AI software engineering](https://cesarcastrocuba.github.io/docforge-ai-software-engineering/).
Data: [data governance](https://cesarcastrocuba.github.io/docforge-data-governance/), [data architecture](https://cesarcastrocuba.github.io/docforge-data-architecture/) and [data engineering](https://cesarcastrocuba.github.io/docforge-data-engineering/).
The [library](https://cesarcastrocuba.github.io/handbooks-hub/) lists the handbooks and their cases.

## Cases

| Case | The problem | Documents |
| --- | --- | --- |
| [The Order service](cases/order-service/case.md) | Turn a prototype into a structure that keeps orders correct at peak, survives a slow provider and can change safely | SAD with two ADRs, domain model with context map, quality scenarios, low-level design of the `Order` aggregate, deck |
| [The Order API and its events](cases/order-api/case.md) | Replace an API grown over eight years with contracts partners can rely on, confirm orders without a synchronous chain and relaunch saved cards safely | Two interface specifications (OpenAPI and AsyncAPI), API design guidelines, threat model, ADR, deck |
| [Extracting Payment from the core](cases/payment-extraction/case.md) | Meet an audit that asks for separate controls on payment data by moving Payment out of the core in four reversible steps | Migration plan with today, transition and target views, ADR, data architecture, risk register, deck |
| [The annual sale](cases/annual-sale/case.md) | Take checkout through a sale at three times last year's peak after last year's eightfold slowdown, by removing measured contention and proving readiness before the day | Technology evaluation, production readiness review, deck |
| [Saved carts across devices](cases/saved-carts/case.md) | Let a cart follow the customer across web and mobile, offline included, and use a one-hour design review to keep it inside the module that owns carts | RFC, architecture review, ADR, deck |
| [Two years of evolution](cases/platform-evolution/case.md) | Keep the Order service changeable two years on, after lead time tripled and a convention broke in production, by turning rules into checks and steering by evidence | Postmortem, principles, reference architecture, roadmap, technical debt register, deck |
| [The order-support assistant](cases/order-assistant/case.md) | Answer order questions with a language model inside the order service, held to a correctness gate, a fallback and a budget, and then propose two actions the customer must confirm | ADR, low-level design, quality scenarios, threat model, RFC, deck |

The cases were added one pull request at a time, each with its brief, its
assumptions and its documents. The documents that use the software-architecture
types of DocForge 0.5.0 (domain model, quality scenarios, API guidelines,
technical debt register, and the class, state-machine, ER and module-dependency
diagrams) were added with the upgrade to that version.

## Sources and figures

The cases are derived from Appendix A and the worked examples of the *Software
Architecture Handbook* by Franz César Castro Cuba, release v1.11.0, under
CC BY-SA 4.0. Each `case.md` names the sections it comes from, and every
document cites them.

The handbook gives the method and the reference figures of the checkout, not
every number. A figure it does not give is listed in the case's
`assumptions.yaml`, with why it was chosen and where it is used. The handbook
is technology neutral; where a view needs a product, the case names one as an
illustration.

## Repository layout

```text
cases/<case>/
  case.md            the case narrative and its source
  assumptions.yaml   every figure the handbook does not give
  <document>/
    draft.md         the DocForge draft
    site.yaml        title, type and summary shown on the site
    data/            CSV or YAML files that generated tables read
resources/
  sources.yaml       the bibliography the documents cite
docforge.lock        the DocForge version that builds the repository
coverage.yaml        what the examples do not show yet, and why
```

## Build

```sh
uv tool install "docforge @ $(sed -n 's/^source = //p' docforge.lock)@$(sed -n 's/^ref = //p' docforge.lock)"
make build    # every document in every format
make check    # validate every document
make site     # the site pages and downloads under site/ (Quarto renders them)
```

## Release

The `Release` workflow builds the site from a tag, attaches the downloads to
the GitHub release and deploys the pages to GitHub Pages. Run it from the
Actions tab on `main` with a tag such as `v1.0.0`: a tag that does not exist
yet is created on that commit of `main`. Pushing a tag `vX.Y.Z` runs it too.

## Reading on GitHub

The [`read` branch](https://github.com/cesarcastrocuba/docforge-software-architecture/tree/read) has every
document as Markdown with its diagrams, so a case can be read on github.com
without the site. Each release replaces it: the `Release` workflow, DocForge's shared release
(`reusable-cases-release.yml`, pinned in `release.yml` and moved by `docforge lock pin`), runs
`docforge site read-edition` on DocForge's Markdown exports and pushes the result. Edit the sources on `main`, never the `read` branch.

## Licence

The documents and diagrams are under CC BY-SA 4.0 (`LICENSE`); the build files
are under MIT (`LICENSE-CODE`). See `NOTICE.md` for attribution and provenance.
