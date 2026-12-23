---
bump: major
---

### Removed

- **Breaking:** `/instruction-placement:migrate` no longer has the `cutover-check` and `remove-shims` actions. "When a shim is worth keeping" in the skill gives the short rule instead; remove a shim it does not cover as an ordinary edit. `plan` and `apply` still never delete one.

### Changed

- `/instruction-placement:migrate apply` adds a `CLAUDE.md` shim beside an existing `AGENTS.md` only when that rule calls for one: for older or `CLAUDE.md`-only sessions, or where any `CLAUDE.md` on the path, a root shim included, stops the `AGENTS.md` from loading.
