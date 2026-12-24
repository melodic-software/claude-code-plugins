[ $lanes[] as $wf | lane_runs($wf)[] | ($ann[0][.id | tostring] // "" | records)
  | map(select(.credential.role | strings | test("\\A[A-Z0-9_]+\\z")))
  | group_by(.credential.role)[]
  | {role: .[0].credential.role,
     auth: any(.[]; .fallback.reason == "auth" or (.credential.kind == "api-key" and .class == "auth")),
     credit: any(.[]; .fallback.reason == "credit-stop" or (.credential.kind == "api-key" and .class == "credit-stop"))} ]
| group_by(.role)[]
| length as $m
| (map(select(.auth)) | length) as $a
| (map(select(.credit)) | length) as $c
| (if $a > 0 then "  KEY: \(.[0].role) auth (fallback on \($a) of \($m) runs read) — replace \(.[0].role)_CLAUDE_API_KEY" else empty end),
  (if $c > 0 then "  KEY: \(.[0].role) credit-stop (\($c) of \($m)) — rotate a spare key into \(.[0].role)" else empty end)
