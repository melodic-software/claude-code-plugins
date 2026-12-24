[ $lanes[] as $wf | lane_runs($wf)[] ] as $all
| ($all | map(select(.record))) as $read
| (($all | length) - ($read | length)) as $unread
| ($read | group_by([.name, .profile]) | map({
    name: .[0].name, profile: .[0].profile, runs: length,
    pass: (map(select(.conclusion == "success")) | length),
    median: (map(.turns | numbers) | sort | median),
    hits: n_class("max-turns"),
    models: ([.[].models[]] | unique)
  })) as $cells
| "  model usage by activity and profile (runs with a read lane record; no sizes):",
  (if ($cells | length) == 0 then "    no lane records read" else empty end),
  ($cells[] | "    \(.name)  profile=\(.profile)  runs=\(.runs)  pass=\(.pass)/\(.runs)  median-turns=\(.median // "-")  max-turns-hits=\(.hits)  models=\(if (.models | length) > 0 then .models | join(",") else "none recorded" end)"),
  (if $unread > 0 then "    \($unread) run(s) left out: no lane record was read" else empty end),
  (if $threshold == null then "    no threshold set: pass --max-turns-hits N for RECOMMENDED lines"
   else ($cells[] | select(.hits > $threshold)
     | "    RECOMMENDED: \(.name) profile=\(.profile) hit max-turns \(.hits) times, over the threshold of \($threshold); raise its max-turns or route it to a stronger profile in the models: table")
   end)
