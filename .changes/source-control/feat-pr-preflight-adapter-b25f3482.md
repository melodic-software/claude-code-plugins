---
bump: minor
---

### Changed

- Delegate `pr-body-linkage-gate.sh` PR title and body validation to `standards/components/repo-preflight/cli.mjs pr --repo <dir> --title ... --body-file ... --json` when locally resolvable (`$STANDARDS_DIR`, `<git-common-dir>/info/lefthook-remotes/standards-main`, or `<ghq root>/github.com/melodic-software/standards`) and `node` is available, with graceful fallback to `pr-linkage-validator.sh`.
