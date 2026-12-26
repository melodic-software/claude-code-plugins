---
bump: patch
---

### Changed

- Extract shared away state and redaction helpers into `scripts/away_state.py` and `scripts/away_redact.py` to remove circular imports between `away.py`, `away_report.py`, and `away_stale.py`.
