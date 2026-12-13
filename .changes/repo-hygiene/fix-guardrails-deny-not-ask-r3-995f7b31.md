---
bump: patch
---

### Fixed

- The clean guard also withholds the command for every format character, private-use character, space other than U+0020, and default-ignorable code point (tag characters, variation selectors, Hangul fillers, U+034F, U+17B4-17B5, U+180B-180F).
