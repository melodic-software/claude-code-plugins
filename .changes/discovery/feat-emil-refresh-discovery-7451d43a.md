---
bump: minor
---

### Added

- **`research`: a source with a material connection is labeled `incentive`.** A source employed by, paid by, sponsored by, or selling what it recommends corroborates, and is cited as the authority only when independent outcome evidence backs the claim. Official docs, source code and changelogs keep Tier 1 for how their own product behaves and take no such label. The evidence table gains the label beside `unproven` and `historical`.
- **Evals:** `rs-material-connection-labeled-incentive`, `rs-vendor-docs-take-no-incentive-label` and `rs-shipped-work-outranks-hard-employer`.

### Changed

- **`research`: the practitioner test ranks shipped work.** Shipped work that strangers pay for or depend on is the best signal, it has to be in the claim's domain, and it outranks a hard-to-join employer when the two disagree. Its reason also names filtering out noise.
