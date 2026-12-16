---
bump: patch
---

### Fixed

- **`/session-flow:keep-going` resumes a workflow agent that died on an account or credential error.** An agent killed by an account switch now takes the same resume path as a rate-limited agent, never a replacement spawn.
- **`/session-flow:keep-going` has a procedure for a workflow run with failed and still-running agents.** It waits while a live agent progresses without needing a failed agent's result, and otherwise stops the run and resumes it. Before resuming, a call whose work already landed outside the run is edited to return the recorded result, so the resume pushes nothing twice.
- **`/session-flow:keep-going` reports each workflow run's state as `/workflows` shows it, with every failed agent and its cause,** so a red run no longer reads as healthy because one branch is alive.
