---
bump: minor
---

### Added

- **`cross-repo-cochange.py` measures which repositories change together.** Over two or more repositories, `/coupling:reduce` phase B now counts, per repository pair, the commits that change together (the same author within `--window-hours`, default `48`, or a shared issue or PR reference), the coupling ratio, shared references and lockstep pin bumps, reading history from each object store only. Bot authors are excluded by default, no output names a person, and `--json` prints a `candidate-handoff/v1` envelope of Rung 2 candidates.
