# GENERATED from lib/check-rollup.jq by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# https://github.com/cli/cli/blob/trunk/pkg/cmd/pr/checks/aggregate.go
def bucket:
  (if .kind == "status" then .state
   elif ((.status // "") | ascii_upcase) == "COMPLETED" then .conclusion
   else .status end) // ""
  | ascii_upcase
  | {SUCCESS: "pass", SKIPPED: "skipping", NEUTRAL: "skipping", CANCELLED: "cancel", ERROR: "fail", FAILURE: "fail",
     TIMED_OUT: "fail", ACTION_REQUIRED: "fail", STALE: "fail", STARTUP_FAILURE: "fail"}[.]
  // "pending";

def at: [.started_at, .created_at, .completed_at | select(. != null and . != "")][0] // "";
def order: [(.id | tonumber? // -1), at];

# The combined-status endpoint states no order: https://docs.github.com/en/rest/commits/statuses
[to_entries[] | .value + {i: .key}]
| group_by(if .kind == "status" then [.kind, .name] else [.kind, .name, .workflow, .event, .app] end)
| map(if .[0].kind == "status" then max_by([.created_at // "", -.i]) else max_by(order + [.i]) end)
| sort_by(.i)
| map({i, bucket: bucket})
