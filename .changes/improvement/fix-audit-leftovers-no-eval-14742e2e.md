---
bump: patch
---

### Fixed

- **`find`:** the list of what an interactive run writes names the line it appends to `dismissed.jsonl` when the user dismisses a candidate, as `context/unattended.md` already told it to. The `find_suppress_dismissed` option is described as applying to interactive runs too, which is how candidate ranking uses it.
