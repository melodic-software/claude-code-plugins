---
bump: minor
---

### Added

- Add `--json` structured report output (compatible with `--check` and `--strict`) and `--repo <dir>` root targeting to `testing:audit`'s `cant-fail-scan.sh`.

### Changed

- Speed up `cant-fail-scan.sh` full-repository scans with single-pass file classification (`classify-files.awk`), batched multi-file parallel `awk` execution, and a single cached tracked-file index.
- Narrow `rule-recomputed-derived` (skip single-identifier literal-string prefix/suffix concatenation) and `rule-source-text-read` (skip `grep -o` token extraction and `sed ... >` temp-copy staging) to eliminate advisory false positives.
