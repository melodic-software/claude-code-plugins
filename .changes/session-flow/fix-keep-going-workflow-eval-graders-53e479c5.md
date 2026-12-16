---
bump: patch
---

### Fixed

- **`/session-flow:keep-going` reports a workflow run's state in the words and count `/workflows` shows, such as failed at 1/4.** A plan word such as waiting no longer stands in for the run's state.
- **The two keep-going workflow eval cases accept the correct answers they rejected in their first suite run.** The graders no longer require the wait and the relaunch on one line, the run name on the stop line, or a question mark on an approval request. A "stop-time" field no longer counts as a stop.
