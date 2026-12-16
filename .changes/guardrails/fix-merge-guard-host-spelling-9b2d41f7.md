---
bump: patch
---

### Fixed

- The merge guard reads a `*.github.com` host (except `garage.github.com`, which `gh` keeps apart) in a `gh issue edit -R` value as github.com, as `gh` and its merge check do, so removing `needs-human` or `needs-session` from an issue named that way is no longer refused.
- A merge that names github.com is checked on github.com, also where `gh` is signed in only to another host.
