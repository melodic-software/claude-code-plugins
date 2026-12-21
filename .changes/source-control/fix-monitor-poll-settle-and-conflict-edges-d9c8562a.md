---
bump: patch
---

### Fixed

- Harden `monitor-poll.sh --until-settled`: wake immediately on merge conflicts (`mergeable_state=dirty`), require exact `chatgpt-codex-connector[bot]` identity while suppressing running placeholders, treat unresolved-thread decreases (e.g., `1 -> 0`) as non-urgent, and bound events-mode settlement confirmation polls to `--interval` instead of `--safety-interval`.
