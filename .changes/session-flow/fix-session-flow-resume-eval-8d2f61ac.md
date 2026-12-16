---
bump: patch
---

### Fixed

- The resume eval harness excludes a run that ended without a result, with a failed Codex turn or with an error result as an infrastructure failure instead of grading it, and counts a Claude turn stopped at its cap as a non-delivery.
- A Claude run that ended with an API error of status 401, 403, 429 or 5xx, or because the connection failed, is excluded as an infrastructure failure too. A run left without a grade is started again at most `--max-reruns` times (default 3); the output counts the runs at that cap, `run` exits 7, and `report` fails on a started run that wrote no row.
- The harness and the hop chain stop a child call past its time limit together with what it started: SIGTERM first, then SIGKILL. The resume eval also stops what a call left in its process group after it ended. Its limit is `--timeout-seconds` (default 900), and an interrupt, SIGTERM or SIGHUP to a batch stops every running call.
- Claude readers run under the turn caps their case sets, and both Codex reader turns ignore the user's Codex configuration.
- The harness's children no longer receive credential variables or a subscription token from the environment, and see an empty Anthropic configuration directory, so they use the saved logins and no saved profile takes over when one lapses.
- `run` and `calibrate` refuse to start, and stop before any later `claude` or `codex` call, unless `claude auth status` reports a claude.ai login and, with a Codex reader, `codex login status` reports only a ChatGPT login; a status that cannot be read refuses too.
- The harness calls `claude`, `codex` and `git` by the absolute paths found on its own `PATH` at the start, keeps each run's `--settings`, `--mcp-config` and stub `gh` and the judge's folder outside what a run can write, turns off git hooks and fsmonitor for every git call, denies Claude Code's file tools edits to those folders, the plugin copies and every run repository's git and Claude Code configuration, keeps sandboxed commands off the bare origin's configuration and hooks, reads a run's output only from regular files that are not links and resolve inside the run's folder and writes no kept copy through a link, stops the batch before a `claude` or `codex` call in a repository whose git data a run redirected (`commondir`, `modules`, a nested repository or `.gitmodules`), and refuses a `--root`, `--out`, `--copy` or `PATH` entry a run's sandbox can write, a `--tmpdir` inside `--root`, or a `--tmpdir` or `--root` inside `--out`; `report` refuses an `--out` under `/tmp`.
- A command a call started in a session of its own, as Claude Code and Codex do, is killed with the call: each call marks its environment, and on Linux the harness kills what still carries the mark once the call ends.
