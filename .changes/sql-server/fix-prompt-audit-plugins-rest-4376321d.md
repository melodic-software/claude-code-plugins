---
bump: patch
---

### Fixed

- **`setup check` reports an environment the server closed.** When the reload-state file listed a closed environment and nothing pending, the `pending widening` row printed `PASS none held` while the server refused that environment. The row now warns and names each closed environment, and the `status` JSON line carries a `closed` list beside `keys`.
- **The README names the right tool counts.** Six tools declare `readOnlyHint`, not five, and `script_dry_run`, `script_commit` and `apply_config` carry the approval flag along with `write`; the "Approval on every call" section and scenario S4 said only `write` did.
