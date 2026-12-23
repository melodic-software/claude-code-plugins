---
bump: minor
---

### Added

- **`block-semicolon-chain` blocks unconditional `;` chaining before `git commit`, `git push`, and mutating `gh pr` subcommands.** Directs callers to use `&&` so failed builds, linters, tests, or amends do not commit or push anyway (including through setup/producer stages like `git add &&` or `echo |`, and inside `"$(...)"` and backticks), while allowing semicolons inside quotes, heredocs, comments, loop/conditional delimiters, `awk`/`sed`/`jq` scripts, read-only `gh pr` subcommands, and pure PowerShell literal/variable assignments. On/off setting: `block_semicolon_chain_enabled`.
- **`block-remote-exec` blocks remote execution (opt-in).** Refuses `npx` package runs without `--no-install` or `--no` (except `--version`/`--help` or packages named in `block_remote_exec_allow`) and `curl` or `wget` piped directly into a stdin-reading shell (`sh`, `bash`, `zsh`, `dash`, `ksh`, `mksh`, `pwsh`, or `powershell`). Off by default (`block_remote_exec_enabled`) to avoid disrupting sibling plugin `npx` workflows until users opt in and configure `block_remote_exec_allow`.
- **`block-credential-read` blocks recursive Windows `reg query ... /s` dumps of broad or auth/token hives.** Adds the `registry-secret-dump` allow-list family while allowing single-value and non-auth queries.
- **`block-github-post-content` blocks internal debug/triage headings and configurable blocked terms in GitHub posts.** Refuses internal triage sections such as `## suspectedBugs` or `### Internal Triage` and word-bounded terms configured via `block_github_post_content_blocked_terms` or `GUARDRAILS_PRIVATE_REPO_NAMES`.
