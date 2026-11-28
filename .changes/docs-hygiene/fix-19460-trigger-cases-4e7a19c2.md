---
bump: patch
---

### Fixed

- Seven skill descriptions (`/docs-hygiene:write-for-agents`, `write-for-humans`, `audit-encapsulation`, `audit-progressive-disclosure`, `extract-ssot`, `audit-derivability`, `audit-noise`) keep their existing text and add one closing "Load it ..." sentence that names, in plain words, the job the skill should be loaded for.
- `/docs-hygiene:write-for-humans` adds a finished-draft check that each term's gloss sits right after its first use, in the same sentence.
- `/docs-hygiene:write-for-agents`'s description ends "Load it before any trim or edit, even pasted, or a rule agents ignore."
- `/docs-hygiene:write-for-humans` adds an after-writing step for when no AI-tell check is available: reread the draft and rewrite announcing openers, "isn't X, it's Y" contrasts, fragment runs and "from X to Y" sweeps as plain statements.
- `/docs-hygiene:rename-references` states that a small tree or a bare-token search excuses no form of the pattern library.
- The `control-self-explaining-error-cut` eval case is tagged `contrast`, not `control`: it requires the skill call, which the validity gate skips for `control` cases.
