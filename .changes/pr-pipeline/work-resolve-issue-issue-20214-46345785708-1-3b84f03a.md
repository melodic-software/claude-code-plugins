---
bump: patch
---

### Changed

- Every pr-unblock workflow dispatch goes through `sendDispatch` in `dispatch-record.mjs`, which owns the ref, the run-id check, the dispatch log line and the connection-lost retry. A dispatch whose connection broke (`ECONNRESET` or `UND_ERR_SOCKET`) before any answer is sent once more, unless the caller lists a run it already started; before, only the address-feedback round retried. The cleared-thread and stop-clear address-feedback dispatches now check for an unfinished run of that activity on the pull request first. The `fix-marker` dispatch in `refine-event-dispatch.mjs` uses it in place of its own copy. Their `dispatched` log lines now put the upstream run after the `workflow_run_id`.
