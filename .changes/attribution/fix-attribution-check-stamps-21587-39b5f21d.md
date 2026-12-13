---
bump: minor
---

### Added

- **`audit`: `check-stamps.sh` emits `candidate-handoff/v1`.** `--repo <dir>` makes a directory the read root (its tracked markdown, its config, relative files resolved against it), `--json` prints one envelope with a Rung 3 candidate per finding and each unparsed stamp form as an `unparsed-stamp-date` gap, and `--unattended` keeps git lock-free and prompt-free. A missing git, a read root outside git and an empty corpus become gaps in an envelope that exits 0. Without `--json` the output is unchanged. `/attribution:audit` is registered as a candidate-handoff adopter.

### Fixed

- **`audit`: `check-stamps.sh` reads fewer prose dates as stamps.** A month name, month abbreviation, month-first `may`, ISO date or slash date must now start a word, so `unmarched`, `codec:` and `r12026-01-05` are no longer stamps. `extract-breadcrumbs.sh` applies the same word-boundary rules, so the inventory and the check agree on these lines. A bare year (or year and month) later than the `--as-of` year, such as `2077`, is prose and is ignored by the check; the inventory has no reference date and still lists such a line, an intended difference. On a line with several dates, the stamp date is the latest valid ISO date on or before `--as-of` within a stamp keyword's window, falling back to the latest future date, so an earlier date on the same line no longer reports a false expiry and an invalid date no longer shadows a valid one. A date run on from another date (`2025-01-012026-08-01`) is not read as a second date.
- **`audit`: the envelope `repo` never carries origin credentials.** Only the path of an origin URL is printed; a URL with no path, or any other form carrying `@`, falls back to the read root's absolute path.
