#!/usr/bin/env bash
# Exit: 0 read (in --latency, nothing over budget; or envelope emitted under --unattended --json),
# 1 a Stop p95 over budget (--latency only, non-unattended),
# 2 usage error, unreadable transcript, jq missing, or no hook durations found.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/harness-ops/skills/observability/otel/handoff.sh
source "$SCRIPT_DIR/../otel/handoff.sh"

usage() {
  cat <<'EOF'
/observability hooks: per-hook durations the harness already recorded in session transcripts.
Read-only; never executes a hook. Reads only the duration, hook and event fields of the
transcripts given: never a hook's stdout, stderr or content.

Usage:
  bash hook-transcript-timing.sh [--enabled FILE] [--repo DIR] [--json] [--unattended] <transcript.jsonl>...
  bash hook-transcript-timing.sh --latency [--budget EVENT=MS]... [--repo DIR] [--json] [--unattended] <transcript.jsonl>...

  --enabled FILE    enabled hooks, one `EVENT<TAB>HOOK` per line (`#` comments), HOOK as the
                    transcript records it; each with no sample is listed as unsampled
  --latency         per-event p50/p95 instead of per-hook rows
  --budget EVENT=MS Stop p95 budget for --latency; repeatable, last wins
  --repo DIR        read root for relative paths and repo identity
  --json            emit structured JSON (with --unattended, emits candidate-handoff/v1)
  --unattended      strictly read-only; with --json emits candidate-handoff/v1 and exits 0

Exit: 0 read (in --latency, nothing over budget; or envelope emitted under --unattended --json),
1 a Stop p95 over budget (--latency only, non-unattended),
2 usage error, unreadable transcript, jq missing, or no hook durations found.
EOF
}

die() {
  printf 'hook-transcript-timing: %s\n' "$1" >&2
  exit 2
}

emit_json_gaps() {
  local gaps_csv="$1"
  if ((unattended == 1)); then
    obs_handoff_envelope "skills/observability/scripts/hook-transcript-timing.sh" "$REPO_ID" "" "$gaps_csv" "gap"
    exit 0
  fi
  printf '{"mode":"%s","repo":"%s","gaps":[%s]}\n' \
    "$(obs_json_escape "$mode")" "$(obs_json_escape "$REPO_ID")" "$gaps_csv"
  exit 2
}

mode=hooks
enabled_path=""
enabled=""
budgets="Stop=2000"
repo_dir=""
json_mode=0
unattended=0
raw_paths=()

while (($#)); do
  case "$1" in
    --enabled)
      (($# >= 2)) && [[ -n "$2" ]] || die "--enabled needs a readable file"
      enabled_path="$2"
      shift 2
      ;;
    --latency)
      mode=latency
      shift
      ;;
    --budget)
      [[ "${2:-}" =~ ^[A-Za-z]+=[0-9]+$ ]] || die "--budget needs EVENT=MS"
      budgets+=",$2"
      shift 2
      ;;
    --repo)
      (($# >= 2)) && [[ -n "$2" ]] || die "--repo needs a directory"
      repo_dir="$2"
      shift 2
      ;;
    --json)
      json_mode=1
      shift
      ;;
    --unattended)
      unattended=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    --)
      shift
      raw_paths+=("$@")
      break
      ;;
    -*) die "unknown argument: $1 (see --help)" ;;
    *)
      raw_paths+=("$1")
      shift
      ;;
  esac
done

if [[ -n "$repo_dir" ]]; then
  [[ -d "$repo_dir" && -r "$repo_dir" ]] || die "--repo is not a readable directory: $repo_dir"
fi

if [[ -n "$enabled_path" ]]; then
  enabled_path="$(obs_resolve_repo_path "$repo_dir" "$enabled_path")"
  [[ -r "$enabled_path" ]] || die "--enabled needs a readable file"
  enabled="$(tr -d '\r' <"$enabled_path")"
fi

REPO_ID="$(obs_repo_identity "${repo_dir:-$PWD}")"

if ! command -v jq >/dev/null 2>&1; then
  if ((json_mode == 1)); then
    emit_json_gaps "$(obs_handoff_gap "tool-missing" "jq" "jq is not on PATH; cannot parse session transcripts")"
  fi
  die "jq not found"
fi

if ((${#raw_paths[@]} == 0)); then
  if ((json_mode == 1 && unattended == 1)); then
    emit_json_gaps "$(obs_handoff_gap "transcript-absent" "transcripts" "no session transcript paths supplied")"
  fi
  die "needs at least one transcript path (see --help)"
fi

paths=()
pre_gaps_csv=""
for raw_t in "${raw_paths[@]}"; do
  t="$(obs_resolve_repo_path "$repo_dir" "$raw_t")"
  if [[ -r "$t" ]]; then
    paths+=("$t")
  elif ((json_mode == 1 && unattended == 1)); then
    obs_csv_append pre_gaps_csv "$(obs_handoff_gap "transcript-unreadable" "$raw_t" "cannot read transcript: $t")"
  else
    die "cannot read transcript: $t"
  fi
done

if ((${#paths[@]} == 0)); then
  emit_json_gaps "$pre_gaps_csv"
fi

if ((json_mode == 0)); then
  # shellcheck disable=SC2016 # jq program, not shell expansion
  jq -nrR --arg mode "$mode" --arg enabled "$enabled" --arg budgets "$budgets" '
def q($p): sort as $s | ($s | length) as $n | (($n - 1) * $p) as $h | ($h | floor) as $lo
  | if $lo + 1 < $n then $s[$lo] + ($h - $lo) * ($s[$lo + 1] - $s[$lo]) else $s[$lo] end;
def r: . + 0.5 | floor;
def clean: tostring | gsub("[\\p{Cc}\\p{Cf}]"; "")
  | gsub("(?<![A-Za-z0-9_-])(?<k>DATABASE_URL|CONNECTION_STRING|(AWS|GITHUB|GH)_[A-Za-z0-9_]*|([A-Za-z0-9_]*_)?(TOKEN|KEY|SECRET|PASSWORD|PASSWD|CREDENTIALS?|AUTH)|--?(?!(SORT|CACHE|PRIMARY|PARTITION|FOREIGN|IDEMPOTENCY|GROUP|HASH)-KEY=)([A-Za-z0-9]+[_-])*(TOKEN|KEY|SECRET|PASSWORD|PASSWD|CREDENTIALS?|AUTH))=(\"[^\"]*\"|\\x27[^\\x27]*\\x27|[^[:space:]\"\\x27]*)"; "\(.k)=[redacted]"; "i")
  | gsub("(?<s>[A-Za-z][A-Za-z0-9+.-]*://)[^/[:space:]@]+@"; "\(.s)[redacted]@")
  | gsub("(?=[A-Za-z+_-]*[0-9])[A-Za-z0-9+_-]{32,}={0,2}"; "[redacted-token]");
[inputs | fromjson? | objects] as $recs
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
  ] | map(select(.hooks | length > 0)) as $firings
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
      ($rows[] | ["unknown", (.event | clean), .n, .p50, .p95, (.budget // "n/a"), .reason] | @tsv),
      (if any($rows[]; .reason == "p95>budget") then "" | halt_error(1) else empty end)
  else
    ($firings | map(.event as $e | .coverage as $c | .hooks[] | .event = $e | .coverage = $c)
      | group_by([.event, .command])
      | map({event: .[0].event, command: .[0].command, coverage: .[0].coverage,
             n: length, median: (map(.ms) | q(0.5) | r)})) as $rows
    | "event\tsamples\tmedian_ms\tcoverage\thook",
      ($rows[] | [(.event | clean), .n, .median, .coverage, (.command | clean)] | @tsv),
      "",
      "slowest hook per event (hooks on one event run in parallel: never sum them)",
      "event\tmedian_ms\thook",
      ($rows | group_by(.event)[] | max_by(.median) | [(.event | clean), .median, (.command | clean)] | @tsv),
      "",
      "unsampled enabled hooks (attachment records likely skip silent successful hooks)",
      "event\thook",
      ($enabled | split("\n")[] | select(test("^[[:space:]]*(#|$)") | not) | split("\t")
        | select(length >= 2) | {event: .[0], command: (.[1:] | join("\t"))}
        | select(. as $h | $rows | any(.event == $h.event and .command == $h.command) | not)
        | [(.event | clean), (.command | clean)] | @tsv)
  end
' "${paths[@]}"
  exit $?
fi

elapsed_ms=$(($(obs_now_ms) - OBS_START_MS))
((elapsed_ms >= 0)) || elapsed_ms=0

# shellcheck disable=SC2016 # jq program, not shell expansion
jq -cnR \
  --arg mode "$mode" \
  --arg enabled "$enabled" \
  --arg budgets "$budgets" \
  --arg repo "$REPO_ID" \
  --argjson unattended "$unattended" \
  --argjson elapsed_ms "$elapsed_ms" \
  --argjson pre_gaps "[$pre_gaps_csv]" '
def q($p): sort as $s | ($s | length) as $n | (($n - 1) * $p) as $h | ($h | floor) as $lo
  | if $lo + 1 < $n then $s[$lo] + ($h - $lo) * ($s[$lo + 1] - $s[$lo]) else $s[$lo] end;
def r: . + 0.5 | floor;
def clean: tostring | gsub("[\\p{Cc}\\p{Cf}]"; "")
  | gsub("(?<![A-Za-z0-9_-])(?<k>DATABASE_URL|CONNECTION_STRING|(AWS|GITHUB|GH)_[A-Za-z0-9_]*|([A-Za-z0-9_]*_)?(TOKEN|KEY|SECRET|PASSWORD|PASSWD|CREDENTIALS?|AUTH)|--?(?!(SORT|CACHE|PRIMARY|PARTITION|FOREIGN|IDEMPOTENCY|GROUP|HASH)-KEY=)([A-Za-z0-9]+[_-])*(TOKEN|KEY|SECRET|PASSWORD|PASSWD|CREDENTIALS?|AUTH))=(\"[^\"]*\"|\\x27[^\\x27]*\\x27|[^[:space:]\"\\x27]*)"; "\(.k)=[redacted]"; "i")
  | gsub("(?<s>[A-Za-z][A-Za-z0-9+.-]*://)[^/[:space:]@]+@"; "\(.s)[redacted]@")
  | gsub("(?=[A-Za-z+_-]*[0-9])[A-Za-z0-9+_-]{32,}={0,2}"; "[redacted-token]");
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
    elapsed_ms: $elapsed_ms,
    candidates: $cands,
    gaps: $gaps
  };
[inputs | fromjson? | objects] as $recs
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
  ] | map(select(.hooks | length > 0)) as $firings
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
      | {event: (.[0].event | clean), coverage: .[0].coverage, fires: ($ms | length),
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
      | map({event: (.[0].event | clean), hook: (.[0].command | clean), raw_event: .[0].event, raw_command: .[0].command,
             coverage: .[0].coverage, samples: length, median_ms: (map(.ms) | q(0.5) | r)})) as $rows
    | ([$rows | group_by(.event)[] | max_by(.median_ms) | {event, median_ms, hook}]) as $slowest
    | ([$enabled | split("\n")[] | select(test("^[[:space:]]*(#|$)") | not) | split("\t")
        | select(length >= 2) | {event: .[0], command: (.[1:] | join("\t"))}
        | select(. as $h | $rows | any(.raw_event == $h.event and .raw_command == $h.command) | not)
        | {event: (.event | clean), hook: (.command | clean)}]) as $unsampled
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
' "${paths[@]}"
