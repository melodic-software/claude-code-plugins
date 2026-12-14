---
bump: patch
---

### Fixed

- **`explore`, `research` and `trace-intent`: a denied verification-level reader no longer reads as a halt.** Their halt rules covered every denied invocation, the `read-verification.sh` call included, although the verification-level contract resolves a refused or denied reader call to `standard`. The rules now name gate and pre-dispatch baseline invocations only, and the parent contract states the `standard` outcome once for all three.
