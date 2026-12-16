---
bump: patch
---

### Fixed

- The merge guard keeps only `garage.github.com` and `www.garage.github.com` apart from github.com. A host whose name merely ends that way, such as `mygarage.github.com`, is read as github.com, as `gh` reads it.
