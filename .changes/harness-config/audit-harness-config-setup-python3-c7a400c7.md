---
bump: patch
---

### Changed

- **`setup` probes `python3` at load time.** The check now has a pre-computed `python3` row, and `allowed-tools` grants only `command -v python3`, so the probe runs without a prompt. `assemble.sh` and `restatement-scan.py` need python3 to run. The skill still grants no way to run python3 itself.
