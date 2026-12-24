include "redact" {search: "./"};
include "hook-firings" {search: "./"};
firings as $firings
| if ($firings | length) == 0 then "no hook durations found\n" | halt_error(2) else . end
| if $mode == "latency" then
    ([$budgets | split(",")[] | split("=") | {(.[0]): (.[1] | tonumber)}] | add) as $budget
    | ($firings | map(select(.keyless | not)) | group_by(.event) | map(
        (map(.hooks | map(.ms) | max)) as $ms
        | {event: .[0].event, coverage: .[0].coverage, n: ($ms | length),
           p50: ($ms | q(0.5) | r), p95: ($ms | q(0.95) | r)}
        | .budget = (if .coverage == "complete" then $budget[.event] else null end)
        | .reason = (if .budget != null and .p95 > .budget then "p95>budget"
                     elif .coverage == "sampled" then "sampled" else "" end))) as $rows
    | (["lane", "hook_event", "fires", "p50", "p95", "budget", "reason"] | @tsv),
      ($rows[] | ["unknown", (.event | redact), .n, .p50, .p95, (.budget // "n/a"), .reason] | @tsv),
      (if any($rows[]; .reason == "p95>budget") then "" | halt_error(1) else empty end)
  else
    ($firings | map(.event as $e | .coverage as $c | .hooks[] | .event = $e | .coverage = $c)
      | group_by([.event, .command])
      | map({event: .[0].event, command: .[0].command, coverage: .[0].coverage,
             n: length, median: (map(.ms) | q(0.5) | r)})) as $rows
    | "event\tsamples\tmedian_ms\tcoverage\thook",
      ($rows[] | [(.event | redact), .n, .median, .coverage, (.command | hook_label)] | @tsv),
      "",
      "slowest hook per event (hooks on one event run in parallel: never sum them)",
      "event\tmedian_ms\thook",
      ($rows | group_by(.event)[] | max_by(.median) | [(.event | redact), .median, (.command | hook_label)] | @tsv),
      "",
      "unsampled enabled hooks (attachment records likely skip silent successful hooks)",
      "event\thook",
      ($enabled | split("\n")[] | select(test("^[[:space:]]*(#|$)") | not) | split("\t")
        | select(length >= 2) | {event: .[0], command: (.[1:] | join("\t"))}
        | select(. as $h | $rows | any(.event == $h.event and .command == $h.command) | not)
        | [(.event | redact), (.command | hook_label)] | @tsv)
  end
