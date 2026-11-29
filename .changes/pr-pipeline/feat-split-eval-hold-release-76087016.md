---
bump: minor
---

### Added

- pr-merge's eval-hold release lifts a hold that carries a `reason=eval-split` line once every compare run at the head since the label's newest add passed, none failed its `Compare Verdict`, is still going or was re-run, and the cases those runs' records name as graded cover the affected set `select-cases.py` names at that head, computed from the trusted checkout over a sparse `plugins/` checkout of the head with `select-cases.py --no-compare-refusals`, so no file of the head runs. A head whose root or `plugins/` tree holds a symlink keeps the hold as `split-head-has-symlink` before anything is checked out, and a failed read logs only its step and exit, never the child's output. A case a run dropped stays missing. Its comment carries `<!-- eval-hold-released head=<sha> split=<run ids> -->`. `merge.eval-split-release` (default `true`) turns it off.
- A compare run's PASS record carries `<!-- eval-pair-cases names=<graded cases> -->`, the cases its verdict graded.

### Changed

- pr-merge's eval-hold release comments follow the lane output format: the `### pr-merge / release-eval-hold` heading, a `Released:` verdict line, at most two bullets, and the compare runs in a collapsed `<details>` block.
