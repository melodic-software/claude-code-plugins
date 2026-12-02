---
bump: patch
---

### Changed

- `/source-control:pull-request` loads less on every invocation: `SKILL.md` drops from 43,769 to under 25,000 bytes. Each action's full contract, the phase-specific operating rules and gotchas, the native-surface boundary and routing, the watch choice and the `fetch-logs` tiers move verbatim into the phase files under `reference/` (new: `reference/fetch-logs.md`), each read at a fixed point: before a phase's first step, before Phase 2, at the end of `ready` or at `monitor` entry, or on `fetch-logs`.
