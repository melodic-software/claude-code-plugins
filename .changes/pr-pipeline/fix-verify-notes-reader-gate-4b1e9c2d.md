---
bump: patch
---

### Fixed

- A pr-verify pass on a pull request the lanes App did not author no longer lifts `pr-verify-failed` while the merge gate still refuses the head on a FAIL. `post-verify-notes` now runs the gate's verdict reader (`babysit_verify_evidence.py evidence`, through `verifier.mjs` `pythonVerify`) before it lifts the label. On a refusal the gate holds (`judgedAuthorHolds`: `verify:fail`, `verify:earlier-fail`, `verify:repeated-fail`), the label stays and the fail comment is rewritten to name the failed heads and the two lifts: an approving review of the head by a person on the trusted-actor list, or a new head with a different change. A rate-limited read fails the step; any other failed read lifts the label, as the gate holds such a pull request on nothing it cannot read.
