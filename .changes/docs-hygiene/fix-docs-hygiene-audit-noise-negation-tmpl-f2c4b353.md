---
bump: patch
---

### Fixed

- `/docs-hygiene:audit-noise` no longer reports a `negation` finding inside a table row, and a table row no longer joins the wrapped sentence around it.
- `/docs-hygiene:audit-noise` now reports a prohibition over a comma-separated verb list, such as "Never clone, push or delete a branch here." A clause after a comma counts as the positive alternative only when it opens with `use` or `prefer`. A clause after an em dash, semicolon or colon still counts when it opens with any bare imperative.
- `/docs-hygiene:audit-noise` now audits `*.md.tmpl` files, both from `git status` and when it expands a directory. It routes `ticket-pr-residue` in a `SKILL.md.tmpl` to the skill owner, as it already does for `SKILL.md`.
