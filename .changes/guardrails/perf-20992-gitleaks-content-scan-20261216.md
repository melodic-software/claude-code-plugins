---
bump: patch
---

### Changed

- Accelerate `pre-commit-content` and `pre-push-content` secret and machine-specific path checks through `gitleaks` (`plugins/guardrails/git-hooks/gitleaks-scan.sh` and `gitleaks-content.toml`), dropping both hooks well under the 3 s hook time budget across all diff sizes on Linux and Windows while keeping existing rule parity, anti-bypass enforcement (ignoring repo `.gitleaksignore` and `gitleaks:allow`, routing custom `diff` / `textconv` drivers to raw-blob scanning), and automatic fallback to the built-in bash/awk scanner whenever `gitleaks` is absent or for `--worktree`, binary, `-diff`, retyped, non-ASCII, and merge-commit scans.
