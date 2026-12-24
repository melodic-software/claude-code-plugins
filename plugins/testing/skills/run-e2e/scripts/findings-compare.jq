def labels: ["NEW", "PRE-EXISTING", "GONE", "not checked"];
def severities: ["critical", "high", "medium", "low"];
def key($f; $p; $e): [$f, $p, $e] | tojson;
($cur[0]) as $n
| $base[0] as $b
| ($b.findings // []) as $bfindings
| ([$n.findings[].id]) as $nids
| ([$bfindings[].id]) as $bids
| ([$n.pass.entries[] | select(.outcome != "not checked")
    | key(.feature; .part; .entry_point)]) as $driven
| ([$n.pass.entries[] | select(.outcome == "not checked")
    | {key: key(.feature; .part; .entry_point), value: (.reason // "not checked")}]
    | from_entries) as $skipped
| ([$n.findings[]
    | . + {compare: (if (.id | IN($bids[])) then "PRE-EXISTING" else "NEW" end)}]
  + [$bfindings[] | select((.id | IN($nids[])) | not)
    | . as $f
    | [$f.entry_points[] | key($f.feature; $f.part; .) as $k
        | select(($k | IN($driven[])) | not)
        | {entry_point: ., reason: ($skipped[$k] // "not in the newer pass")}] as $missing
    | if ($missing | length) == 0 then $f + {compare: "GONE"}
      else $f + {compare: "not checked", not_driven: $missing} end])
| sort_by([(.compare as $c | labels | index($c)),
           (.severity as $s | severities | index($s) // 99), .id]) as $all
| {
    builds: {baseline: $b.pass.build, newer: $n.pass.build},
    counts: (labels | map({key: ., value: (. as $l | [$all[] | select(.compare == $l)] | length)})
             | from_entries),
    findings: $all
  }
