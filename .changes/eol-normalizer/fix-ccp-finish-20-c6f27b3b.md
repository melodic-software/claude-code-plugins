---
bump: patch
---

### Changed

- A file that already has CRLF line endings is no longer rewritten under an `eol=crlf` rule, and on machines without Perl a carriage return inside a line is kept when a file is converted to LF.
