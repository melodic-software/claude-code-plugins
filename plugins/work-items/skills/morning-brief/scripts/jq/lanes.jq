$lanes[]
| . as $wf
| lane_runs($wf) as $r
| ($r | map(select(.failed))) as $f
| ($f | n_class("rate-limit")) as $stops
| ($r | group_by(.key) | map(sort_by(.created_at))) as $items
| ([ $items[] | . as $g | range(1; length) | select($g[. - 1].class == "rate-limit") ] | length) as $restarts
| [ $items[] | select(n_class("rate-limit") >= 3)
    | {n: n_class("rate-limit"), title: .[0].display_title, sha: (.[0].head_sha // "")[0:7], head: .[0].head} ] as $repeat
| ($r | map(.turns | numbers) | sort) as $ts
| ($r | sort_by(.created_at) | map(.cap | numbers) | last) as $cap
| (if ($ts | length) > 0 then $ts[((($ts | length) * 0.9) | ceil) - 1] else null end) as $p90
| ($f | n_class("max-turns")) as $maxturns
| ($f | n_class("review-unposted")) as $unposted
| ($f | n_class("unread")) as $unread
| ($r | map(select(.shell)) | length) as $shell
| "  \($wf)  runs=\($r | length)  failed=\($f | length) [rate-limit \($stops), max-turns \($maxturns), auth \($f | n_class("auth")), other \($f | n_class("other"))\(if $unposted > 0 then ", review-unposted \($unposted)" else "" end)\(if $unread > 0 then ", unread \($unread)" else "" end)]  limit-stops=\($stops)  restarts=\($restarts)\(if $shell > 0 then "  shell-failed=\($shell)" else "" end)",
  (if ($ts | length) > 0 then
     "    turns: max=\($ts | last) p90=\($p90) cap=\($cap // "?") (\($ts | length) runs)"
     + (if $maxturns > 0 or ($p90 | hot($cap)) then "  CHECK: " + ([ (if $maxturns > 0 then "\($maxturns) max-turns failure(s)" else empty end), (if ($p90 | hot($cap)) then "p90 at or above 80% of the cap" else empty end) ] | join("; ")) + "; raise the cap or inspect the runs" else "" end)
   elif $maxturns > 0 then "    turns: none recorded  CHECK: \($maxturns) max-turns failure(s); raise the cap or inspect the runs"
   else empty end),
  ($r | map(select(.class == "max-turns" or ((.cap // $cap) as $c | .turns | hot($c)))) | sort_by(.created_at) | reverse | .[:5][] | "      \(.html_url)"),
  ($repeat[] | "    \(.n) limit stops on one \(if .head then "head" else "item" end): \(.title)\(if .head and .sha != "" then " @ \(.sha)" else "" end)")
