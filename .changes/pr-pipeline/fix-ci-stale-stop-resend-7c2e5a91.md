---
bump: patch
---

### Fixed

- `pr-unblock-dispatch.yml`'s `fix-ci` stale-stop pass no longer leaves a `fix-ci` failing status for good once one run of the activity started after it. It now follows the `address-feedback` sweep's rule, shared as `staleStopHold`: the head is skipped only while a run since the stop is still going, or once `SWEEP_HEAD_CAP` (3) have finished since it and left it.
- The lane-stopped comment `report-escalation.sh` posts on a fail route now follows the lane output format: a `### pr-unblock / <activity>` heading, a `Stopped:` verdict line, the reason, head and status bullets, and the retry text and dispatch command in one collapsed block. The marker line and the `- Reason:` and `- Head:` lines its readers match are unchanged.
