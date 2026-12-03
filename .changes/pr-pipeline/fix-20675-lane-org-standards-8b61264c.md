---
bump: patch
---

### Fixed

- A lane's checks copy (`collect-base-activity`'s `stage_checks`) carries what `check-affected.sh` would otherwise fetch from inside the sandbox, which has no network: `lib/org-standards.sh` and the standards org layer's `.markdownlint-cli2.jsonc`, `.shellcheckrc` and `_typos.toml` (each check wrapper sets `STANDARDS_DIR` to that copy), and comment-hygiene's `check-comment-markers` files from ci-workflows at the base tip's pin (each wrapper sets `CHECK_COMMENT_HYGIENE_RAW_BASE` to a `file://` copy and `CHECK_COMMENT_HYGIENE_PIN` to that pin, which `check-comment-hygiene.sh` then uses in place of the pin at the merge-base). The copy also carries code-metrics' size check. A lane run that touches markdown no longer leaves markdown lint, comment-hygiene or size-check undone. The read and write legs pass the run's downloaded standards to the staging step as `STANDARDS_DIR`.
