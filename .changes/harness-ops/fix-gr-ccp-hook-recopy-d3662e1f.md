---
bump: patch
---

### Changed

- The awk programs of `hook-latency.sh` are in their own files. When one cannot be read, the report exits 2 and names the file; with `--json --unattended` it reports a gap, not a clean result.
