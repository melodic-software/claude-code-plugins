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

# The latest-started run stands, as in gh's eliminateDuplicates:
# https://github.com/cli/cli/blob/trunk/pkg/cmd/pr/checks/aggregate.go
# A run not started yet (queued, waiting) is newer than any that started. Check-run ids rise over time, so a tie
# goes to the higher id, then to the later row.
def at: [.started_at, .created_at, .completed_at | select(. != null and . != "")][0] // "";
def order: [(if (.started_at // "") == "" and (.completed_at // "") == "" then 1 else 0 end), at, (.id | tonumber? // 0)];

# Runs of one workflow on two events, or from two apps, are separate checks. A context's latest-created status
# stands, since the combined-status endpoint states no order: https://docs.github.com/en/rest/commits/statuses
[to_entries[] | .value + {i: .key}]
| group_by(if .kind == "status" then [.kind, .name] else [.kind, .name, .workflow, .event, .app] end)
| map(if .[0].kind == "status" then max_by([.created_at // "", -.i]) else max_by(order + [.i]) end)
| sort_by(.i)
| map({i, bucket: bucket})
