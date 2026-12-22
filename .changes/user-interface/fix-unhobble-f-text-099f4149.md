---
bump: minor
---

### Changed

- `audit`, `write-css`, `write-animation` and `setup` run `detect.mjs --signals-only`, which makes no `claude` CLI calls, and `audit` reads only the named concern's row. `design` routes from `--choices` instead of filtering the routing rows itself.
- The skills write the options file only when an option differs from its default, so an unset option is no longer reported as set by the user.
- The skills may read plugin files through the shell.
- `write-css` reports only the stack answers it could not verify, and a convention that changed the result, instead of the whole checklist.

### Removed

- `audit`: the touch passage every audit loaded; the `touch` concern holds the same rules.
