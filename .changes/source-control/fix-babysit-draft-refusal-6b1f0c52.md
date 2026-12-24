---
bump: patch
---

### Fixed

- `/source-control:babysit-prs` no longer counts `CI Status` as a failing check on a draft when every other check passed or was skipped, because `CI Status` fails there to refuse the draft. The snapshot marks it as `checks.draft_refusal` and in a finding, so autopilot can mark a finished draft ready again. Any other failing or running check on the draft keeps the blocker, and the merge gate is unchanged: it still refuses every draft and every red `CI Status`.
