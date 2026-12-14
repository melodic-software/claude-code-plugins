---
bump: patch
---

### Fixed

- **`explore`: a denied verification-level reader no longer reads as a halt.** The halt rule covered every invocation above it, the `read-verification.sh` call included, although the verification-level contract resolves a refused or denied reader call to `standard`. The rule now names gate invocations only, and the parent contract states the `standard` outcome once for `explore`, `research` and `trace-intent`.
