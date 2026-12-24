$meta[0] as $m
| (if $forced != "" then {reason: $forced, kind: $fkind}
   else ($raw | fromjson? // {}) as $e
   | if ($e | type) != "object" then null
     elif $e.subtype == "error_max_budget_usd" then {reason: "the judge hit its $\($m.budget) malfunction budget", kind: "budget"}
     elif ($e.result | type) == "string" then
       ($e.result | (index("{") // -1) as $i | (rindex("}") // -1) as $j
         | if $i < 0 or $j < $i then null else .[$i:$j + 1] | fromjson? end) as $v
       | if ($v | type) == "object" then {verdicts: [$v.verdicts[]? | objects],
           denied: (($e.permission_denials | arrays | length > 0) // false)} else null end
     else null end end) as $r
| if $r == null then empty else
  [$m.keys[] as $k
   | (if $r.reason then {verdict: "UNKNOWN", reason: $r.reason}
      else [$r.verdicts[] | select(.name == $k.name and ((.ordinal // $k.ordinal) | tostring) == ($k.ordinal | tostring))][0] end)
   | select(. != null) | {k: $k, v: .}] as $kv
  | if $r.denied == true and all($kv[]; .v.verdict | IN("FLAG", "PASS") | not) then "! muted" else
  $kv[] | .k as $k | .v as $v
  | ($v.verdict | IN("FLAG", "PASS", "UNKNOWN")) as $ok
  | (if $ok then $v.verdict else "UNKNOWN" end) as $verdict
  | "\($k.kh) \({file: $m.file, repo: $m.repo, name: $k.name, ordinal: $k.ordinal, start: $k.start, end: $k.end,
      verdict: $verdict,
      evidence: [$v.evidence[]? | strings], source: ($v.source // "" | tostring), diff: ($v.diff // "" | tostring),
      reason: (if $ok then ($v.reason // "" | tostring) else "the judge returned no valid verdict" end),
      model: $m.model, effort: $m.effort, blob: ($m.blob // ""), judged_at: (now | todate)}
    + (if $verdict != "UNKNOWN" then {}
       elif $r.reason then {reason_kind: $r.kind, origin: ""}
       elif $ok then {reason_kind: "judge", origin: "UNKNOWN"}
       else {reason_kind: "invalid", origin: ""} end) | tojson)"
  end end
