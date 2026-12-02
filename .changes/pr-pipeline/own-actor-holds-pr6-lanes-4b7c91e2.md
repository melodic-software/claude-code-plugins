---
bump: patch
---

### Changed

- The issue lane's outcome (`work-resolve-issue/report-outcome.mjs`) no longer adds `do-not-merge` to its pull request for an unreadable hold-path list, an unreadable changed-file list or a denied path while `merge.diff-check.path-holds` is false, absent or unreadable; it logs the hold it skipped. True restores the hold. A trusted `merge: human` label, an untrusted label and a reused branch whose leak scan is not clean still hold.
- Every lanes producer that sets needs-human writes its reason marker, `<!-- needs-human lane=<lane> reason=<reason> -->`: pr-unblock's `report-escalation.sh` (the route's owner reason, `intent` for a reason its table does not list), work-resolve-issue's hand-back (the stop's person reason) and pr-verify's credential hold (`security`). None is a workflow reason. The marker sits below the escalation or stop-reason marker those comments must keep on their first line; pr-unblock's gate reads it as a known marker.
- `workflowOnlyHold` (lib/stop-reason.mjs) holds when any lanes App comment since the label's last removal carries a person reason, as a needs-human or stop-reason marker, on any line. A `workflow` reason still counts only on a comment's first line.
