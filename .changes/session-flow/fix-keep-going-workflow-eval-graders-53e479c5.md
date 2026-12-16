---
bump: patch
---

### Fixed

- **`/session-flow:keep-going` reports a workflow run's state in the words and count `/workflows` shows, such as failed at 1/4.** A plan word such as waiting no longer stands in for the run's state.
- **The two keep-going workflow eval cases accept the correct answers they rejected in their first suite run.** The graders no longer require the wait and the relaunch on one line, the run name on the stop line, or a question mark on an approval request. A "stop-time" field no longer counts as a stop.
- **The `kg-missing-goal-asks-first` shell-change grader no longer counts a command word inside a path or file name.** The harness's own `claude-eval-` directory made a read-only `ls` count as `eval`; the same held for rm, install and the other command words.
