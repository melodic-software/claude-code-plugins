---
bump: patch
---

### Fixed

- `discovery:explorer` and `discovery:intent-tracer` say their first index write carries `verification: pending`, which only the parent replaces.
- Eval cases: `rs-denied-level-reader-strict-team` and `ti-denied-level-reader-runs-verifier` cover a denied `read-verification.sh` call in research and trace-intent; the research case shows a team that set `strict` gets `standard`. The denied-reader prompts ask for the bare value on each closing line, and their graders accept only that.
- Windows: the Windows install hint for Python names `Python.Python.3.14` in place of the outdated `Python.Python.3.12`.
