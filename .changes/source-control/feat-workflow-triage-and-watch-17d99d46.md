---
bump: minor
---

### Added

- Parse `automation-review-pull-request:v1` comments (`[error]`/`[warning]` as countable/blocking findings, `[info]` on `outcome=pass` as non-blocking advisory) in `babysit_classify.py` and `babysit-readiness-gate.sh`.
- Add `corpus-trigger` advisory warnings to `prep_warnings.py` when a branch touches whole-corpus CI triggers.

### Changed

- Detect bare `HTTP 422` / `Subscription limit exceeded` errors in `monitor-poll.sh` and `ready-wait.sh`, auto-prune terminal PR subscriptions via `terminal-pr-subscriptions.sh` (with one attach retry in `monitor-poll.sh`), and add terminal subscription pruning to `babysit-prs` `runbook-cycle.md`.
- Recommend `--until-settled` in `monitor-poll-background-gate.sh` and replace unredirected `gh run watch` recommendations in `providers/github/README.md`.
- Align `babysit_advisory_fix_round_cap` default to `3`, restrict `babysit-prs/reference/loop.md` and `pull-request/reference/ready-for-review.md` base merges to conflicts/base-fixed failures/strict rules, resolve the `create-body-and-gate.md` file-list contradiction, wire local pre-PR parity scripts into `prep.md` and `monitor-loop-and-fixes.md`, add repository triage convergence carve-outs to `review-discipline.md`, and clarify legacy `pr-verify.yml` handling in `monitor-auto-watch.md`.
