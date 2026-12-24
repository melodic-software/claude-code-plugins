def usd: (. * 100 | round) as $c | "\($c / 100 | floor).\($c % 100 | tostring | if length == 1 then "0" + . else . end)";
[ $lanes[] as $wf | lane_runs($wf) as $r | $r[]
  | ($ann[0][.id | tostring] // "" | records)[]
  | select(.credential.kind == "api-key" and (.credential.role | strings | test("\\A[A-Z0-9_]+\\z")))
  | {wf: $wf, runs: ($r | length), role: .credential.role,
     cost: (.costUsd | if type == "number" and . >= 0 and . < 1e6 then (if . == 0 then 0 else . end) else null end)} + {ok: (.outcome == "success" and .class != "credit-stop")} ]
| group_by(.role)[]
| length as $n
| (map(select(.ok) | .cost | numbers) | sort | median) as $med
| (unique_by(.wf) | map(.runs) | add) as $runs
| (map(.cost | numbers) | add) as $sum
| if $med == null then "  SPEND: \(.[0].role) cost not recorded (n=\($n))"
  else "  SPEND: \(.[0].role) ~$\($med * $runs / $days | usd)/day (list price, n=\($n)) — estimate: median $\($med | usd) per successful key leg × \($runs) runs over \($days)d; $\($sum | usd) summed over the legs read" end
