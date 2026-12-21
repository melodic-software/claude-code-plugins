---
bump: patch
---

### Changed

- Optimize `rdt_scan_substitutions` in `block-root-delete-target-bash-subst.sh` with bounded-chunk fast-skip across all four quoting states, eliminating timeout flakes without O(N²) slicing on dense metacharacters.
- Build the JSON payload once per `expect_both` call in `guardrails-test-helpers.sh`.
