---
bump: major
---

### Removed

- **Breaking:** the `flag-commit-pr-skill-bypass` and `workflow-resilience-check` advisories, with their options `flag_commit_pr_skill_bypass_enabled` and `workflow_resilience_check_enabled` and their telemetry schemas. Both only added fixed advice, both have been off by default since 0.20.0 (#2021), and no evidence for turning either on was recorded. The `Workflow` hook row started a node process on every call to find out it was off. Delete the two keys from your settings; nothing replaces them.

### Added

- `/guardrails:setup check` lists every option with its value and where that value came from (`managed`, `user`, `default`, or `not observed`), so a guard you turned off is reported as off.
- `/guardrails:setup apply install-git-hooks` offers the `machine` scope and explains a `blocked` result.

### Changed

- `/guardrails:setup check` no longer reads every guard script before it probes.
