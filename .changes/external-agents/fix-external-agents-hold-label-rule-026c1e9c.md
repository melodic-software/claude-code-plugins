---
bump: patch
---

### Fixed

- Every prompt sent to Codex or Antigravity now opens with a hold rule: never add or remove a hold label, arm auto-merge, merge, mark a pull request ready, or resolve a review thread. These CLIs run no Claude Code hooks, so a hook that guards those actions never sees their commands. The new `hold_rule` config key controls it: `hold_rule.labels` names your repository's hold labels in the rule, and `hold_rule.enabled: false` turns it off.
