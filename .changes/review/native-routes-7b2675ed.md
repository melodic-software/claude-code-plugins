---
bump: minor
---

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `review.yaml` key, turns off the line `/review:council` and `/review:quality-gate pr` end an attended run with, suggesting `/code-review ultra` for a deep cloud bug review and saying it can bill past the plan's included free runs. A run called with `--unattended` writes `Withheld suggestion (unattended): /ultrareview` instead.
- `/review:quality-gate` also emits its verified findings through the `ReportFindings` tool in an attended run when the tool resolves; its own report stays the record.
- `/review:security-review` and `/review:quality-gate security` name the Claude Security plugin's attack surface analysis, and `/review:security-review` its SARIF triage, each `(if enabled)`.
- The `security-reviewer` agent names `.claude-security/threat-model.md` among the threat-model docs it reads.
