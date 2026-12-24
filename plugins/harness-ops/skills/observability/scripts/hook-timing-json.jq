include "redact" {search: "./"};
include "hook-firings" {search: "./"};
def envelope($cands; $gaps; $status):
  {
    schema_version: "candidate-handoff/v1",
    producer: {
      plugin: "harness-ops",
      skill: "observability",
      script: "skills/observability/scripts/hook-transcript-timing.sh"
    },
    repo: $repo,
    status: $status,
    elapsed_ms: ([(now * 1000 | floor) - $start_ms, 0] | max),
    candidates: $cands,
    gaps: $gaps
  };
firings as $firings
| ([$budgets | split(",")[] | split("=") | {(.[0]): (.[1] | tonumber)}] | add) as $budget
| if ($firings | length) == 0 then
    ($pre_gaps + [{code: "no-hook-durations", surface: "transcripts", detail: "no hook durations found in supplied transcripts"}]) as $gaps
    | if $unattended == 1 then
        envelope([]; $gaps; "gap")
      else
        {mode: $mode, repo: $repo, rows: [], gaps: $gaps}, ("" | halt_error(2))
      end
  elif $mode == "latency" then
    ($firings | map(select(.keyless | not)) | group_by(.event) | map(
      (map(.hooks | map(.ms) | max)) as $ms
      | {event: (.[0].event | redact), coverage: .[0].coverage, fires: ($ms | length),
         p50_ms: ($ms | q(0.5) | r), p95_ms: ($ms | q(0.95) | r)}
      | .budget_ms = (if .coverage == "complete" then ($budget[.event] // null) else null end)
      | .reason = (if .budget_ms != null and .p95_ms > .budget_ms then "p95>budget"
                   elif .coverage == "sampled" then "sampled" else "" end))) as $rows
    | if $unattended == 1 then
        ([$rows[] | select(.reason == "p95>budget") | {
          id: ("hook-transcript-latency:" + .event),
          dimension: "hook-transcript-latency",
          summary: ("\(.event) hook transcript p95 (\(.p95_ms) ms) exceeds budget (\(.budget_ms) ms)"),
          locations: [{path: "."}],
          evidence: ("\(.fires) complete firings: p50=\(.p50_ms)ms p95=\(.p95_ms)ms budget=\(.budget_ms)ms"),
          rung: 1,
          confidence: "high",
          metrics: {
            lane: "unknown",
            hook_event: .event,
            coverage: .coverage,
            fires: .fires,
            p50_ms: .p50_ms,
            p95_ms: .p95_ms,
            budget_ms: .budget_ms,
            reason: .reason
          },
          size_hint: "M",
          human_gated: false
        }]) as $cands
        | envelope($cands; $pre_gaps; (if ($pre_gaps | length) == 0 then "ok" else "partial" end))
      else
        {
          mode: "latency",
          repo: $repo,
          rows: [$rows[] | {
            lane: "unknown",
            hook_event: .event,
            fires: .fires,
            p50_ms: .p50_ms,
            p95_ms: .p95_ms,
            budget_ms: .budget_ms,
            reason: .reason
          }]
        },
        (if any($rows[]; .reason == "p95>budget") then "" | halt_error(1) else empty end)
      end
  else
    ($firings | map(.event as $e | .coverage as $c | .hooks[] | .event = $e | .coverage = $c)
      | group_by([.event, .command])
      | map({event: (.[0].event | redact), hook: (.[0].command | hook_label), raw_event: .[0].event, raw_command: .[0].command,
             coverage: .[0].coverage, samples: length, median_ms: (map(.ms) | q(0.5) | r)})) as $rows
    | ([$rows | group_by(.event)[] | max_by(.median_ms) | {event, median_ms, hook}]) as $slowest
    | ([$enabled | split("\n")[] | select(test("^[[:space:]]*(#|$)") | not) | split("\t")
        | select(length >= 2) | {event: .[0], command: (.[1:] | join("\t"))}
        | select(. as $h | $rows | any(.raw_event == $h.event and .raw_command == $h.command) | not)
        | {event: (.event | redact), hook: (.command | hook_label)}]) as $unsampled
    | if $unattended == 1 then
        ([$rows[] | ($budget[.event] // null) as $b | select($b != null and .median_ms > $b) | {
          id: ("hook-transcript-slow-hook:" + .event + ":" + .hook),
          dimension: "hook-transcript-slow-hook",
          summary: ("\(.event) hook median (\(.median_ms) ms) exceeds budget (\($b) ms)"),
          locations: [{path: "."}],
          evidence: ("\(.samples) \(.coverage) sample(s): median=\(.median_ms)ms budget=\($b)ms hook=\(.hook)"),
          rung: 1,
          confidence: "high",
          metrics: {
            event: .event,
            samples: .samples,
            median_ms: .median_ms,
            coverage: .coverage,
            hook: .hook,
            budget_ms: $b
          },
          size_hint: "M",
          human_gated: false
        }]) as $cands
        | ($pre_gaps + (if ($unsampled | length) > 0 then [{
            code: "unsampled-hooks",
            surface: "transcripts",
            detail: ("\($unsampled | length) enabled hook(s) had no timing sample in supplied transcripts")
          }] else [] end)) as $gaps
        | envelope($cands; $gaps; (if ($gaps | length) == 0 then "ok" else "partial" end))
      else
        {
          mode: "hooks",
          repo: $repo,
          hooks: [$rows[] | {event, samples, median_ms, coverage, hook}],
          slowest_per_event: $slowest,
          unsampled_enabled: $unsampled
        }
      end
  end
