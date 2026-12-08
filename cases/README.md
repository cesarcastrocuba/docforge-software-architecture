# Cases

One folder per case:

```
cases/<case>/
  case.md          the scenario, its requirements and the documents it holds
  assumptions.yaml illustrative figures and where each comes from
  model/           a shared infrastructure model, when the case has one
  <type>/          one DocForge folder per document, with draft.md and site.yaml
```

Create a document with `docforge new <slug> --type <type>` and move its folder here.
