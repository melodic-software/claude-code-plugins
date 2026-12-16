---
bump: patch
---

### Fixed

- A hook whose stdin stays open and sends no byte for the whole read timeout now denies the call with "hook stdin timed out before a complete JSON payload arrived", as a stall after part of a payload already did. Before, it was read as an empty payload and the call went through unchecked. A stdin that closes with no bytes is still skipped ([#22094](https://github.com/melodic-software/claude-code-plugins/issues/22094)).
- `secret-pattern-detection` and `block-github-post-content` now show the "guard did not run" notice, and deny the call if `deny_on_crash` names them, when the secret scan's `grep` received none of the content. Before, that read as "no secret" and the call passed in silence ([#22094](https://github.com/melodic-software/claude-code-plugins/issues/22094)).
