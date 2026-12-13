---
bump: patch
---

### Fixed

- `owner_run_tail` withholds the command when any character is Unicode category Cc, Cf, Co, Cn, Zl or Zp (tab excepted) or default-ignorable (tag characters, variation selectors, Hangul fillers).
