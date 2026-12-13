---
bump: patch
---

### Fixed

- The owner-run tail is also withheld for any command holding a character whose Unicode category is Cc, Cf, Co, Cn, Zl or Zp (tab excepted) or a default-ignorable code point such as a tag character, a variation selector or a Hangul filler; the bash copy matches those ranges as UTF-8 bytes.
