def q($p): sort as $s | ($s | length) as $n | (($n - 1) * $p) as $h | ($h | floor) as $lo
  | if $lo + 1 < $n then $s[$lo] + ($h - $lo) * ($s[$lo + 1] - $s[$lo]) else $s[$lo] end;
def r: . + 0.5 | floor;
def firings: [inputs | fromjson? | objects
    | select(.subtype? == "stop_hook_summary" or .type? == "attachment")] as $recs
| [ ($recs[] | select(.subtype? == "stop_hook_summary")
      | {event: "Stop", coverage: "complete",
         hooks: [.hookInfos[]? | objects | select(.durationMs | type == "number")
                 | {command: (.command // "?"), ms: .durationMs}]}),
    ($recs | [.[] | select(.type? == "attachment") | .attachment | objects
       | select(.type? == "hook_success" or .type? == "hook_non_blocking_error")
       | select(.durationMs | type == "number")
       | {event: (.hookEvent // (.hookName // "?" | tostring | split(":")[0])),
          command: (.command // .hookName // "?"), ms: .durationMs,
          key: .toolUseID}
       | select(.event != "Stop")]
     | (map(select(.key != null)) | group_by([.event, .key])[]
        | {event: .[0].event, coverage: "sampled", hooks: map({command, ms})}),
       (.[] | select(.key == null) | {event, coverage: "sampled", keyless: true, hooks: [{command, ms}]}))
  ] | map(select(.hooks | length > 0));
def budget_map($budgets): [$budgets | split(",")[] | split("=") | {(.[0]): (.[1] | tonumber)}] | add;
def latency_rows($budget; event_label): map(select(.keyless | not)) | group_by(.event) | map(
    (map(.hooks | map(.ms) | max)) as $ms
    | {event: (.[0].event | event_label), coverage: .[0].coverage, fires: ($ms | length),
       p50_ms: ($ms | q(0.5) | r), p95_ms: ($ms | q(0.95) | r)}
    | .budget_ms = (if .coverage == "complete" then $budget[.event] else null end)
    | .reason = (if .budget_ms != null and .p95_ms > .budget_ms then "p95>budget"
                 elif .coverage == "sampled" then "sampled" else "" end));
def hook_rows: map(.event as $e | .coverage as $c | .hooks[] | .event = $e | .coverage = $c)
  | group_by([.event, .command])
  | map({event: .[0].event, command: .[0].command, coverage: .[0].coverage,
         samples: length, median_ms: (map(.ms) | q(0.5) | r)});
def unsampled_hooks($enabled; $rows): $enabled | split("\n")[] | select(test("^[[:space:]]*(#|$)") | not) | split("\t")
  | select(length >= 2) | {event: .[0], command: (.[1:] | join("\t"))}
  | select(. as $h | $rows | any(.event == $h.event and .command == $h.command) | not);
