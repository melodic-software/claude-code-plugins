---
bump: patch
---

### Security

- `audit` Phase 4 writes a proposed arid suppression entry to a scratch file and runs `suppression-lint.sh -- <file>` on it, so target-derived text in the entry is never placed inside a shell command.
- `audit --phase classify` refuses a survivor whose `path` is absolute or climbs out of the checkout, names it by index and path, reads none of its files, and reports it unclassified.
- The Phase 4 untrusted-content framing and `context/suppression.md` name every suppression record field, the free-text `reason` included, as data.
