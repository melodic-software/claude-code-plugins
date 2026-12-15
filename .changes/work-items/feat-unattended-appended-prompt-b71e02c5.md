---
bump: minor
---

### Added

- **`work-loop`: unattended launches pass an appended system prompt.** `Background-job launch mode` now adds `--append-system-prompt-file` with `reference/unattended-appended-prompt.md`. On Claude Fable 5 and Fable 5.1 it says to take reversible steps that follow from the request without asking (permission rules, the merge policy and the stop list still decide) and to finish promised work before ending a turn; other models skip those two paragraphs. On Claude Fable 5 models it also says to pause only for a destructive action, a scope change or input only the person can give, and check each phase with a fresh-context verifier.
