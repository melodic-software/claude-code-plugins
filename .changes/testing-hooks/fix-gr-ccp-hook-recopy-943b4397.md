---
bump: patch
---

### Changed

- The program that writes the JSON report of `cant-fail-scan.sh` is in its own file, `findings-json.awk`. The scan stops with exit 2 and names the file when it cannot read it.
