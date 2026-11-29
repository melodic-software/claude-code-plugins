---
bump: minor
---

### Added

- pr-merge's eval-hold release lifts a hold that carries a `reason=eval-split` line once every compare run at the head since the label's newest add passed, none failed its `Compare Verdict`, is still going or was re-run, and the passing runs' `cases` together cover the affected set `select-cases.py` names at that head, computed from the trusted checkout over a sparse `plugins/` checkout of the head. Its comment carries `<!-- eval-hold-released head=<sha> split=<run ids> -->`. `merge.eval-split-release` (default `true`) turns it off.
- A compare run's name ends `cases=[<cases input>]`, which the release reads from the run list.
