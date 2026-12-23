---
bump: minor
---

### Changed

- **`repo-sweep`: a step runs only the skills its catalog entry names.** `next` no longer loads `orchestrate` and `use-your-skills` first, the catalog key `prime` is gone, and `catalog.sh` prints seven columns.
- **`repo-sweep`: a multi-repository audit starts one agent per repository.** It splits a repository by step only when it is too large for one context.
- **`skill-authoring`: generic advice or a whole skill that shows no gain is removed.** Generic advice no case can measure may go on the owner's approval. Safety rules, tool contracts, output formats and owner decisions keep the strict route.
