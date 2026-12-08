# DocForge software architecture examples

Worked cases from the *Software Architecture Handbook*, each with the design
documents a software architect writes for it, built with
[DocForge](https://github.com/cesarcastrocuba/docforge) and its Architecture
package.

The [solutions architecture examples](https://github.com/cesarcastrocuba/docforge-solutions-architecture)
take the reference checkout as a whole platform. This repository zooms in: the
cases stay inside the Order service and the web storefront of the same checkout,
and record how they are structured, modelled, exposed, tested, evolved and run.

## Cases

The cases are added one pull request at a time. Each lands with its brief, its
assumptions and its documents.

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

## Licence

The documents and diagrams are under CC BY-SA 4.0 (`LICENSE`); the build files
are under MIT (`LICENSE-CODE`). See `NOTICE.md` for attribution and provenance.
