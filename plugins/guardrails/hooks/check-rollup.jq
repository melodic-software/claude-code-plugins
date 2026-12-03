# GENERATED from lib/check-rollup.jq by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# The check rollup rule: which result stands for each check on a commit.
# Input: an array of rows {kind: "run"|"status", name, workflow, event, app, id, status, conclusion, state,
# started_at, completed_at, created_at}, absent fields "". Output: [{i, bucket}] for each winning row, i its
# input index, in input order. Buckets are gh's: https://github.com/cli/cli/blob/trunk/pkg/cmd/pr/checks/aggregate.go
def bucket:
  (if .kind == "status" then .state
   elif ((.status // "") | ascii_upcase) == "COMPLETED" then .conclusion
   else .status end) // ""
  | ascii_upcase
  | {SUCCESS: "pass", SKIPPED: "skipping", NEUTRAL: "skipping", CANCELLED: "cancel", ERROR: "fail", FAILURE: "fail",
     TIMED_OUT: "fail", ACTION_REQUIRED: "fail", STALE: "fail", STARTUP_FAILURE: "fail"}[.]
  // "pending";

# GitHub's own "latest" check run is the last completed: https://docs.github.com/en/rest/checks/runs
def at: [.completed_at, .started_at, .created_at | select(. != null and . != "")][0] // "";

# Runs of one workflow on two events, or from two apps, are separate checks. A context's first status is its
# latest: https://docs.github.com/en/rest/commits/statuses
[to_entries[] | .value + {i: .key}]
| group_by(if .kind == "status" then [.kind, .name] else [.kind, .name, .workflow, .event, .app] end)
| map(if .[0].kind == "status" then min_by(.i) else max_by([at, .i]) end)
| sort_by(.i)
| map({i, bucket: bucket})
