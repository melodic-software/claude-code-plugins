---
bump: minor
---

### Changed

- Delegate `pr-body-linkage-gate.sh` PR title and body validation to `components/repo-preflight/cli.mjs pr --repo <dir> --title ... --body-file ... --json` (under a 3 s timeout) when `node` is on `PATH` and a user-controlled standards checkout resolves (`STANDARDS_DIR`, opt-in `<git-common-dir>/info/lefthook-remotes/standards-main` via `PR_PREFLIGHT_ALLOW_LEFTHOOK_REMOTE=1`, or global/system `ghq.root`/`GHQ_ROOT` with `PR_PREFLIGHT_STANDARDS_REPO` outside the gated repository). Delegated runs block on every reported error diagnostic, including PR title errors (body-only `gh pr edit` calls ignore title errors), and fall back cleanly to `pr-linkage-validator.sh` when the CLI is absent, crashes, times out, or exits 2.
