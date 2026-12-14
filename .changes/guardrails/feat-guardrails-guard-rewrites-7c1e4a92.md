---
bump: minor
---

### Changed

- block-foreground-wait moves a foreground `until` or `--watch` Bash call to the background instead of refusing it: it returns `updatedInput` with `run_in_background` set to true, no `permissionDecision`, and a note that the wait moved. It still refuses an injected skill command, a call made while `CLAUDE_CODE_DISABLE_BACKGROUND_TASKS` is set, and a command that runs `gh`, since block-pr-poller judges that call as sent, in the foreground, on another hooks.json row, and refuses a pull-request poll loop in the background; and a command that names `monitor-poll.sh`, since source-control's monitor-poll-background-gate judges that call as sent and refuses the script in the background without `--once`.
- block-pr-poller rewrites a Bash `gh event listen` on a pull request that has one partial `--event` list to the full event set, instead of refusing it. The list and the pull request URL must be arguments of the listen itself, and the listen's other arguments and the text before it must hold no quotes, expansions, comments or redirects. Two lists, no list, a list from a variable, an `--event` on another command, a listen inside quotes, a comment or a heredoc, Monitor and an injected skill command are still refused.
- `run-guards.sh` carries a guard's `updatedInput` only when that guard is the one rewrite on the row, the run exits 0, and no guard returned `deny` or `ask`. Otherwise it refuses the call with that guard's own reason.
