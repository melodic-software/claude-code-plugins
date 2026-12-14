---
bump: patch
---

### Fixed

- The owner-run tail is also withheld for any command holding a control, format, private-use, surrogate, unassigned, line or paragraph separator character, a space other than U+0020, or a default-ignorable code point (tag characters, variation selectors, Hangul fillers, U+034F, U+17B4-17B5, U+180B-180F). `block-dangerous-git.mjs` classifies by Unicode category; `refuse.sh` matches the other characters as UTF-8 bytes, withholds unassigned code points only in the blocks it lists, and does not withhold surrogates. Lookalike letters are not covered.
