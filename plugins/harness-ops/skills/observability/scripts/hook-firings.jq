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
