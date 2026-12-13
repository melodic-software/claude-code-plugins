---
bump: patch
---

### Fixed

- `owner_run_tail` withholds the command when any character is Unicode category Cc, Cf, Co, Cn, Cs, Zl, Zp or Zs (tab and U+0020 excepted) or a default-ignorable code point (tag characters, variation selectors, Hangul fillers, U+034F, U+17B4-17B5, U+180B-180F).
