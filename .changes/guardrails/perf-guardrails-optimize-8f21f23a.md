---
bump: minor
---

### Added

- Add `subagent_start_enabled` option (default `true`) to toggle `SubagentStart` shell context injection.
- Block `git reset --soft <remote-ref>` (such as `origin/main`, `refs/remotes/*`, `@{u}`) in `block-dangerous-git`, allow-listable via `reset-soft-remote`.

### Changed

- Convert `Write|Edit|NotebookEdit` PreToolUse hook row to `shell: bash` and fold `settings-write-ask` into `run-guards.sh` (`settings-write-ask.sh`), eliminating two Node.js starts and per-edit `/tmp` verdict directory creation.
- Gate local `SessionStart` (`cloud-shfmt.sh`) on `CLAUDE_CODE_REMOTE=true` before spawning extra processes.
- Skip disabled guards and non-Windows guards in `run-guards.sh` before reading stdin or loading helper libraries, and guard repeated helper `source` lines with `_RG_PRELOADED` / `_GUARDRAILS_ABORT_BOUNDARY_LOADED` (eliminating ~120 redundant `openat()` calls per Bash invocation).
- Fix `block-lefthook-content-skip.sh` to check primed `.tool_name` and `.tool_input.file_path` before requesting `.tool_input.old_string`, eliminating 100% cache misses on non-lefthook edits.
- Route >4 KB or >32-escape payloads in `hook::_fast_fields` (`lib/hook-json.sh`) directly to `jq`, eliminating O(N²) pure-bash unescaping on large writes.
- Extend `block-pr-poller.sh` to block foreground `Bash` sleep-polling loops (`while`/`until`/`for`) in addition to background `Bash` and `Monitor`.
- Exempt `block_github_post_content_blocked_terms` per segment when posting to a target repository matching a configured blocked term (via explicit `-R`/`--repo`/API/URL target or local `origin` remote), while still enforcing secrets, hardcoded paths, and triage-heading checks.
