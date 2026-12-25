---
bump: patch
---

### Fixed

- Unescape double-quoted frontmatter scalars (`\"`, `\\`) and count preceding backslashes when parsing escaped table pipes in `fix-pass-merge-set.mjs` so branches starting with quotes and backslash-pipe cells round-trip with `lib/review-findings-emit.awk`.
