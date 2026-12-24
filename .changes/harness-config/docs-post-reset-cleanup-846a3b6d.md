---
bump: patch
---

### Fixed

- `/harness-config:audit` no longer compares its permission baseline with a retired permission floor. It keeps the two rules the audit uses: `settings.local.json` is not in the baseline on purpose, and a bare spelling such as `Read(.env)` counts as present.
- `/harness-config:audit-permission-state` no longer says that `claude auto-mode config` output needs a non-strict parser, or that `defaults --label` leaves out a section with no match. Claude Code 2.1.355 does neither. The autoMode lane still needs `python3`, because its lint is written in Python.
