---
bump: patch
---

### Fixed

- `discovery:explorer` and `discovery:intent-tracer` say their first index write carries `verification: pending`, which only the parent replaces.
- Eval cases: `rs-denied-level-reader-strict-team` and `ti-denied-level-reader-runs-verifier` cover a denied `read-verification.sh` call in research and trace-intent; the research case shows a team that set `strict` gets `standard`. The denied-reader graders fail an answer whose parentheses give another value, and pass one that rules it out.
- Windows: the Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.
