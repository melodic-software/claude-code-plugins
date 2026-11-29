---
bump: patch
---

### Fixed

- Every prompt sent to Codex or Antigravity now opens with a fixed rule: never add or remove a hold label, arm auto-merge, merge, mark a pull request ready, or resolve a review thread. These CLIs run no Claude Code hooks, so the merge-guard hooks never see their commands.
