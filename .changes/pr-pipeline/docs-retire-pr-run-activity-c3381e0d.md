---
bump: patch
---

### Removed

- `pr-run-activity.md` is deleted: it documented the retired `pr-run-activity-read.yml` and `pr-run-activity-write.yml`. The live contracts moved beside their code: the lane token broker, its callers and the revoke step to the `request-lane-token` README, and the runner isolation steps to a new `setup-runner-isolation` README. ADR and changelog links to retired sections now point at the last commit that had the file.
- `request-lane-token` drops `mode: check` and the `issue-number`, `dispatcher-run-id`, `expected-upstream-head` and `pushed-commit` inputs: no workflow here passes them, and the broker no longer serves those callers.
- The scan-carrier key holder rule moves to the `open-lane-output` README.
