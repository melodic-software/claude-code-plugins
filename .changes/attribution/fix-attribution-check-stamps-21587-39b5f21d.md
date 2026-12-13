---
bump: minor
---

### Added

- **`audit`: `check-stamps.sh` emits `candidate-handoff/v1`.** `--repo <dir>` makes a directory the read root (its tracked markdown, its config, relative files resolved against it), `--json` prints one envelope with a Rung 3 candidate per finding and each unparsed stamp form as an `unparsed-stamp-date` gap, and `--unattended` keeps git lock-free and prompt-free. A missing git, a read root outside git and an empty corpus become gaps in an envelope that exits 0. Without `--json` the output is unchanged. `/attribution:audit` is registered as a candidate-handoff adopter.

### Fixed

- **`audit`: `check-stamps.sh` reads fewer prose dates as stamps.** A month name, month abbreviation, month-first `may`, ISO date or slash date must now start a word, so `unmarched`, `codec:` and `r12026-01-05` are no longer stamps. A bare year (or year and month) later than the `--as-of` year, such as `2077`, is prose and is ignored. On a line with several dates, the stamp date is the latest valid ISO date on or before `--as-of` within a stamp keyword's window, falling back to the latest future date, so an earlier date on the same line no longer reports a false expiry and an invalid date no longer shadows a valid one.
