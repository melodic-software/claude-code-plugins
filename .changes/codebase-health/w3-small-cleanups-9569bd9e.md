---
bump: patch
---

### Fixed

- `audit`: carry the `rendered-views` no-read rule into Phase 0 (context gathering) so runs do not read, `cat`, or list `rendered-views` convention files before reaching Phase 3's resolver.
