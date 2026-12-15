---
bump: patch
---

### Fixed

- The secret guards no longer lose a secret they found. `secret-pattern-detection` runs one `grep` to detect a secret and more to label it. When the label step failed, the guard read the empty label list as "no secret" and let the write through without a word. It now blocks with the label `a secret pattern (line unknown)`. The `pre-commit-content` and `pre-push-content` scan reports the same label when its label step returns nothing.
- When the detecting `grep` itself fails, `secret-pattern-detection` and `block-github-post-content` now show the "guard did not run" notice, and deny the call if `deny_on_crash` names them. Before, the call passed in silence.
