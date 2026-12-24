---
bump: minor
---

### Added

- `/toolchain:setup check` refuses a gate in a `yaml` or `cross-cutting` ecosystem record, because no skill runs it: `/toolchain:check` skips these two records and `/toolchain:lint` runs no gates. The message names the file and the gate, and says how to give the command a record of its own. A repository can run the same check in its own gate with `scripts/check-record-gates.mjs`. `/toolchain:setup apply` no longer drafts such a gate.
