---
bump: patch
---

### Fixed

- **`/session-flow:keep-going` reports a workflow run's state in the words and count `/workflows` shows, such as failed at 1/4.** A plan word such as waiting no longer stands in for the run's state.
- **The two keep-going workflow eval cases accept the correct answers they rejected in their first suite run.** The graders no longer require the wait and the relaunch on one line, the run name on the stop line, or a question mark on an approval request. On either side, a "stop-time" field no longer counts as a stop, "I'm asking first" counts as asking, a negation in another sentence or far earlier on the line no longer cancels a proposed stop, explaining a stop's kill cost before proposing it still counts as a proposal, and a stop step followed by a later resume or relaunch step counts as proposing both. An immediate resume still fails the wait side when the wait and the resume sit on separate lines.
- **The `kg-missing-goal-asks-first` shell-change grader no longer counts a command word inside a path or file name.** The harness's own `claude-eval-` directory made a read-only `ls` count as `eval`; the same held for rm, install and the other command words.
