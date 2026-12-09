---
bump: minor
---

### Added

- `/review:fanout fix` builds its merge set with a bundled script, `fix-pass-merge-set.mjs`, which applies the content-digest subtraction, the UTC date comparison, the file-name sort and the row collapse and renumbering, and prints the result as JSON.

### Fixed

- The `code-reviewer` agent's write boundary names the `loosened-check-patterns.json` file its Loosened checks step writes, beside its findings file, so the two instructions no longer contradict each other.
