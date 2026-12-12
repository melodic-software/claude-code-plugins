# GENERATED from lib/merge-readiness-checks.jq by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# The merge guard's hold policy for a commit's check runs, applied to the rollup rule's winners.
# --arg mode judge, input (slurped): [raw runs, rule output], where the rule saw each raw run twice: first as
# itself, then alone under a workflow no real run carries, for its own bucket. Output: "sup" US CI-status ids US
# done US all US runs when a failed CI Status run may be superseded, else "ok" US done US holds.
# --arg mode supersede --argjson sup {CI-status id: superseding run id}, input (slurped): [all, runs] from "sup".
# Output: holds. holds is failed names US pending names US failed names JSON US failed {name, slug, run} JSON.

# `order` must stay identical to check-rollup.jq's, so the policy orders runs as the rule does.
def at: [.started_at, .created_at, .completed_at | select(. != null and . != "")][0] // "";
def order: [(.id | tonumber? // -1), at];
def actions_run: (.details_url // "") | if type == "string" then (capture("/actions/runs/(?<r>[0-9]+)(/|$)").r // "") else "" end;
def holds:
  [.[] | select(._b | IN("fail","cancel"))] as $fr
  | [$fr[] | .name] as $f
  | [.[] | select(._b == "pending") | .name] as $p
  | [$fr[] | {name, slug: (.app.slug // ""), run: actions_run}] as $fi
  | "\($f | join(", "))\u001f\($p | join(", "))\u001f\($f | tojson)\u001f\($fi | tojson)";

def judge:
  .[0] as $raw | .[1] as $v | ($raw | length) as $n
  | ([$v[] | select(.i >= $n) | {key: (.i - $n | tostring), value: .bucket}] | from_entries) as $b
  | if ($b | length) != $n then error("the rollup rule left a check run without a bucket") else . end
  | [$raw | to_entries[] | .value + {_b: $b[.key | tostring], _k: ((.value | order) + [.key])}] as $all
  | [$v[] | select(.i < $n) | $all[.i] as $w
    | if $w._b == "skipping"
      then ([$all[] | select(.name == $w.name and (.app.id // 0) == ($w.app.id // 0) and .status == "completed"
          and (.conclusion | IN("skipped","neutral","cancelled") | not))] | max_by(._k)) // $w
      else $w end
    | select(. as $c | $c._b == "cancel"
        and any($all[]; (.app.id // 0) == ($c.app.id // 0) and ._k > $c._k and .check_suite.id != $c.check_suite.id
          and ._b == "pass" and (.name | startswith($c.name + " ("))) | not)] as $runs
  | (([$runs[] | select(.name == "CI Status" and .app.slug == "github-actions")] | if length > 0 then . else null end)
      // [$runs[] | select(.name == "ci-status" and .app.slug == "github-actions")]
      | [.[] | select(.status == "completed" and .conclusion == "failure") | .id][:3]) as $cids
  | ([$all[] | select(.status == "completed") | .completed_at // empty | fromdateiso8601?] | max // "") as $done
  | if ($cids | length) > 0 then
      "sup\u001f\($cids | map(tostring) | join(" "))\u001f\($done)\u001f\($all | tojson)\u001f\($runs | tojson)"
    else
      "ok\u001f\($done)\u001f\($runs | holds)"
    end;

def supersede($sup):
  .[0] as $all | .[1] as $raw_runs
  | ($raw_runs | map(select(.name == "CI Status" and $sup[.id | tostring] and actions_run != "") | {key: actions_run, value: $sup[.id | tostring]}) | from_entries) as $by
  | (reduce ($raw_runs[] | select(.name == "ci-status" and .app.slug == "github-actions" and .status == "completed" and .conclusion == "failure")) as $a
      ($sup; ($a | actions_run) as $r | if $r != "" and $by[$r] then .[$a.id | tostring] = $by[$r] else . end)) as $fsup
  | $raw_runs
  | map(if $fsup[.id | tostring] then (. as $c | "/actions/runs/\($fsup[$c.id | tostring])/" as $u
      | ($all | map(select(.name == $c.name and (.app.id // 0) == ($c.app.id // 0) and ((.details_url // "") | contains($u))))
        | max_by(._k)) // ($c + {status: "in_progress", conclusion: null, _b: "pending"}))
    else . end)
  | holds;

if $mode == "judge" then judge else supersede($ARGS.named.sup) end
