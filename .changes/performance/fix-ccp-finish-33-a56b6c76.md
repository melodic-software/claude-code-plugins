---
bump: patch
---

### Changed

- `ab.sh` refuses an option with no value, reads counts with leading zeros as decimal and never runs more writers than `--concurrency`. `differential.py` exits 2, not 1, when a command is missing or times out.
