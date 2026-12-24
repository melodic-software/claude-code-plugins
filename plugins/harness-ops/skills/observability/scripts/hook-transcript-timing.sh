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
  jq -nrR -f "$SCRIPT_DIR/hook-timing-table.jq" --arg mode "$mode" --arg enabled "$enabled" --arg budgets "$budgets" "${paths[@]}"
  exit $?
fi

elapsed_ms=$(($(obs_now_ms) - OBS_START_MS))
((elapsed_ms >= 0)) || elapsed_ms=0

jq -cnR -f "$SCRIPT_DIR/hook-timing-json.jq" \
  --arg mode "$mode" \
  --arg enabled "$enabled" \
  --arg budgets "$budgets" \
  --arg repo "$REPO_ID" \
  --argjson unattended "$unattended" \
  --argjson elapsed_ms "$elapsed_ms" \
  --argjson pre_gaps "[$pre_gaps_csv]" "${paths[@]}"
