---
bump: patch
---

### Fixed

- The merge guard reads every `*.github.com` host in a `gh issue edit -R` value as github.com, as `gh` and its merge check do, so removing `needs-human` or `needs-session` from an issue named that way is no longer refused.
