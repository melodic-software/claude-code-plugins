---
bump: minor
---

### Added

- Wire `/harness-config:audit-instructions` deterministic-promotion mode (`instruction-inventory.py --promote --repo <root> --json --unattended`) as a presence-gated Stage 1 `candidate-handoff/v1` lane in `/improvement:find` (`context/delegation-funnel.md`), skipping with a recorded `gap:` when `harness-config` is disabled.
