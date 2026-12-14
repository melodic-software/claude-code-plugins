---
bump: minor
---

### Added

- **`work-loop`: unattended launches pass an appended system prompt.** `Background-job launch mode` now adds `--append-system-prompt-file` with `reference/unattended-appended-prompt.md`: take reversible steps that follow from the request without asking (permission rules, the merge policy and the stop list still decide), finish promised work before ending a turn, and on Claude Fable 5 models pause only for a destructive action, a scope change or input only the person can give, and check each phase with a fresh-context verifier.
