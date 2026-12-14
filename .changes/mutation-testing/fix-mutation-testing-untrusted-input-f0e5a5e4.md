---
bump: patch
---

### Security

- `audit` Phase 4 writes a proposed arid suppression entry to a scratch file and runs `suppression-lint.sh -- <file>` on it, so target-derived text in the entry is never placed inside a shell command.
- `audit --phase classify` refuses a survivor whose `path` is absolute, carries `\`, `..` or a control character, or resolves outside the checkout through a symbolic link (the new `scripts/path-inside.sh`, which reads paths from a file), names it by index and path, reads none of its files, and reports it unclassified.
- `audit` appends an accepted arid entry with Edit or Write, never through a shell command.
- The Phase 4 untrusted-content framing and `context/suppression.md` name every suppression record field, the free-text `reason` included, as data.
