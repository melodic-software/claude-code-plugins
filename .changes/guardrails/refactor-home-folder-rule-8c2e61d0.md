---
bump: minor
---

### Changed

- `hardcoded-path-check` and `block-github-post-content` find home folders with the Gitleaks rule that the commit and push hooks use, so all four agree. They now also find `/mnt/c/Users/<name>` and names with a space, and read Windows paths in `.ps1` files. Placeholder names such as `alice` pass, and so do checkout folders that name no person.
- Both guards need `gitleaks` for this check. Without it they say so once and allow the call.
