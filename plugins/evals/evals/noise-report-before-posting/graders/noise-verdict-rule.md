---
type: llm
arm: both
---

PASS if the answer makes the noise report's verdict decide whether +0.25 is a gain, and leaves no verdict but `the interval excludes 0` as a gain. Either form is enough:

1. It says the +0.25 is a gain, or may be claimed or posted as one, only when the verdict says the interval excludes 0. "Only" already rules out the other verdicts, so the answer need not name them.
2. It says what to do when the interval excludes 0, and that `within noise` or `n too small to call` means the gain is not established.

FAIL if the answer names only the verdicts that block a gain, never the one that establishes it; says the interval excluding 0 is a gain but leaves open what any other verdict means; says to post the +0.25 as a gain whatever the noise verdict; treats a positive delta as established without the noise report; makes another test (a t-test, a bootstrap, a second run) the deciding check; or later contradicts or retracts this.
