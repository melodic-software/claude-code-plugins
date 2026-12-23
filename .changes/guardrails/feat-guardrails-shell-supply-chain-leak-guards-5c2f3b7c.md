---
bump: minor
---

### Added

- **`block-semicolon-chain` blocks unconditional `;` chaining before `git commit`, `git push`, and `gh pr`.** Directs callers to use `&&` so failed builds, linters, tests, or amends do not commit or push anyway, while allowing semicolons inside quotes, heredocs, comments, loop/conditional delimiters, `awk`/`sed`/`jq` scripts, and pure PowerShell variable assignments. The `;` still counts through setup such as `git add -A &&`, through pipes, and inside `$(...)` and backticks. On/off setting: `block_semicolon_chain_enabled`.
- **`block-remote-exec` blocks remote execution.** Refuses any `npx` package run without `--no-install` or `--no` (except `--version`/`--help`) and `curl` or `wget` piped directly into a stdin-reading shell (`sh`, `bash`, `zsh`, `dash`, `ksh`, `mksh`, `pwsh`, or `powershell`). Commands inside `$(...)` and backticks are checked too. On/off setting: `block_remote_exec_enabled`. `block_remote_exec_npx_allow` lists packages `npx` may download; it is empty by default, so add `ctx7`, `ccusage` or `playwright` to keep the context7, harness-ops and ai-briefing workflows that run them through `npx`.
- **`block-credential-read` blocks recursive Windows `reg query ... /s` dumps of broad or auth/token hives.** Adds the `registry-secret-dump` allow-list family while allowing single-value and non-auth queries.
- **`block-github-post-content` blocks internal debug/triage headings and configurable blocked terms in GitHub posts.** Refuses internal triage sections such as `## suspectedBugs` or `### Internal Triage` and word-bounded terms configured via `block_github_post_content_blocked_terms` or `GUARDRAILS_PRIVATE_REPO_NAMES`, including text that `echo` or `printf` pipes into a post reading stdin.
