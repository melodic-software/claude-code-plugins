include "redact" {search: "./"};
include "hook-firings" {search: "./"};
firings as $firings
| if ($firings | length) == 0 then "no hook durations found\n" | halt_error(2) else . end
| if $mode == "latency" then
    ($firings | latency_rows(budget_map($budgets); .)) as $rows
    | (["lane", "hook_event", "fires", "p50", "p95", "budget", "reason"] | @tsv),
      ($rows[] | ["unknown", (.event | redact), .fires, .p50_ms, .p95_ms, (.budget_ms // "n/a"), .reason] | @tsv),
      (if any($rows[]; .reason == "p95>budget") then "" | halt_error(1) else empty end)
  else
    ($firings | hook_rows) as $rows
    | "event\tsamples\tmedian_ms\tcoverage\thook",
      ($rows[] | [(.event | redact), .samples, .median_ms, .coverage, (.command | hook_label)] | @tsv),
      "",
      "slowest hook per event (hooks on one event run in parallel: never sum them)",
      "event\tmedian_ms\thook",
      ($rows | group_by(.event)[] | max_by(.median_ms) | [(.event | redact), .median_ms, (.command | hook_label)] | @tsv),
      "",
      "unsampled enabled hooks (attachment records likely skip silent successful hooks)",
      "event\thook",
      (unsampled_hooks($enabled; $rows)
        | [(.event | redact), (.command | hook_label)] | @tsv)
  end
