#!/usr/bin/env bash
# Exit codes:
#   0  the OTEL store lines or JSON output were emitted
#   3  invalid or missing argument

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/harness-ops/skills/observability/otel/handoff.sh
source "$SCRIPT_DIR/../otel/handoff.sh"

err() { printf 'ERROR: %s\n' "$*" >&2; }

usage() {
  cat <<'EOF'
probe-observability-state.sh: report the OTEL store's state for the observability skill.

Usage:
  probe-observability-state.sh --otel-store [--repo DIR] [--json] [--unattended]
  probe-observability-state.sh --json [--unattended] [--repo DIR]

  --otel-store   six lines: each OTEL store file's size, the cold tier, last prune, prune task
  --repo DIR     read root for default OTEL store discovery and repo identity
  --json         emit structured JSON (with --unattended, emits candidate-handoff/v1)
  --unattended   read-only unattended mode; missing stores become gaps[] with --json

Exit codes:
  0  the OTEL store state was emitted
  3  invalid or missing argument
EOF
}

is_windows() { [[ "${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin* || "${OSTYPE:-}" == win* ]]; }

if (($# == 0)); then
  err "a mode is required: --otel-store (see --help)"
  exit 3
fi

otel_store_mode=0
json_mode=0
unattended=0
repo_dir=""

while (($#)); do
  case "$1" in
    --otel-store)
      otel_store_mode=1
      shift
      ;;
    --repo)
      if (($# < 2)) || [[ -z "$2" ]]; then
        err "--repo needs a directory (see --help)"
        exit 3
      fi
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
    *)
      err "unknown argument: $1 (see --help)"
      exit 3
      ;;
  esac
done

if ((otel_store_mode == 0 && json_mode == 0 && unattended == 0)); then
  err "a mode is required: --otel-store (see --help)"
  exit 3
fi

if [[ -n "$repo_dir" ]]; then
  if [[ ! -d "$repo_dir" || ! -r "$repo_dir" ]]; then
    err "--repo is not a readable directory: $repo_dir"
    exit 3
  fi
fi

repo_root() {
  local root=""
  if [[ -n "$repo_dir" ]]; then
    root="$(git -C "$repo_dir" rev-parse --show-toplevel 2>/dev/null | tr -d '\r' || true)"
    if [[ -z "$root" ]]; then
      root="$(cd "$repo_dir" 2>/dev/null && pwd -P)"
    fi
    printf '%s\n' "${root:-$repo_dir}"
  else
    root="$(git rev-parse --show-toplevel 2>/dev/null | tr -d '\r' || true)"
    printf '%s\n' "${root:-$PWD}"
  fi
}

prune_task_state() {
  if ! is_windows; then
    printf 'n/a (not Windows)'
    return 0
  fi
  if ! command -v schtasks >/dev/null 2>&1; then
    printf 'unknown (schtasks not found)'
    return 0
  fi
  local xml command arguments path
  if ! xml="$(MSYS2_ARG_CONV_EXCL='*' schtasks /query /tn ClaudeCodeOtelPrune /xml 2>/dev/null | tr -d '\r')"; then
    printf 'missing'
    return 0
  fi
  if [[ "$xml" == *'<Enabled>false</Enabled>'* ]]; then
    printf 'disabled'
    return 0
  fi
  command="$(sed -n 's:.*<Command>\(.*\)</Command>.*:\1:p' <<<"$xml" | head -n 1)"
  arguments="$(sed -n 's:.*<Arguments>\(.*\)</Arguments>.*:\1:p' <<<"$xml" | head -n 1)"
  if [[ "$command" == *pwsh.exe && "$arguments" == *installed_plugins.json* &&
    "$arguments" == *harness-ops@* && "$arguments" == *skills/observability/scripts/prune-otel-store.sh* ]]; then
    printf 'provisioned'
    return 0
  fi
  path="$(grep -o '[^";]*prune-otel-store\.sh' <<<"$arguments" | head -n 1)"
  path="${path//\\//}"
  if [[ -z "$path" || "$path" == //* ]]; then
    printf 'unrecognized action'
  elif [[ -f "$path" ]]; then
    printf 'hand-registered'
  else
    printf 'stale path'
  fi
}

RESOLVED_ROOT="$(repo_root)"
STORE="${CC_OTEL_STORE:-$RESOLVED_ROOT/.claude/observability/otel}"
is_windows && STORE="${STORE//\\//}"

declare -A hot_present=()
declare -A hot_bytes=()
hot_total_bytes=0
hot_present_count=0
for name in cc-logs.json cc-metrics.json cc-traces.json; do
  if [[ -f "$STORE/$name" ]]; then
    sz="$(wc -c <"$STORE/$name" 2>/dev/null | tr -d ' ' || echo 0)"
    hot_present["$name"]=1
    hot_bytes["$name"]="${sz:-0}"
    hot_total_bytes=$((hot_total_bytes + ${sz:-0}))
    hot_present_count=$((hot_present_count + 1))
  else
    hot_present["$name"]=0
    hot_bytes["$name"]=0
  fi
done

cold_bytes=0
cold_files=0
shopt -s nullglob
for f in "$STORE"/cold/*.parquet; do
  sz="$(wc -c <"$f" 2>/dev/null | tr -d ' ' || echo 0)"
  cold_bytes=$((cold_bytes + ${sz:-0}))
  cold_files=$((cold_files + 1))
done
shopt -u nullglob

stamp=""
[[ -f "$STORE/.last-prune" ]] && read -r stamp <"$STORE/.last-prune" 2>/dev/null
stamp="${stamp%$'\r'}"
stamp_epoch=""
if [[ -n "$stamp" ]]; then
  stamp_epoch="$(date -u -d "$stamp" +%s 2>/dev/null || date -j -u -f %Y-%m-%dT%H:%M:%SZ "$stamp" +%s 2>/dev/null || true)" # portability-ok: BSD date -j fallback on the same line
fi
age=""
age_txt=""
if [[ -n "$stamp_epoch" ]]; then
  age=$(($(date +%s) - stamp_epoch))
  ((age < 0)) && age=0
  if ((age >= 172800)); then age_txt="$((age / 86400))d"; else age_txt="$((age / 3600))h"; fi
fi
task_state="$(prune_task_state)"

if ((json_mode == 0)); then
  for name in cc-logs.json cc-metrics.json cc-traces.json; do
    if ((hot_present["$name"] == 1)); then
      printf '%s:%sB\n' "$name" "$(wc -c <"$STORE/$name" 2>/dev/null || echo 0)"
    else
      printf '%s:absent\n' "$name"
    fi
  done
  if ((cold_files)); then
    printf 'cold:%sB (%s files)\n' "$cold_bytes" "$cold_files"
  else
    printf 'cold:absent\n'
  fi
  if [[ -n "$stamp_epoch" ]]; then
    printf 'last-prune:%s (%s)\n' "$stamp" "$age_txt"
  else
    printf 'last-prune:never\n'
  fi
  printf 'prune-task:%s\n' "$task_state"
  exit 0
fi

REPO_ID="$(obs_repo_identity "${repo_dir:-$RESOLVED_ROOT}")"

if ((unattended == 0)); then
  logs_bool=$([[ "${hot_present["cc-logs.json"]}" -eq 1 ]] && printf 'true' || printf 'false')
  metrics_bool=$([[ "${hot_present["cc-metrics.json"]}" -eq 1 ]] && printf 'true' || printf 'false')
  traces_bool=$([[ "${hot_present["cc-traces.json"]}" -eq 1 ]] && printf 'true' || printf 'false')
  cold_bool=$([[ "$cold_files" -gt 0 ]] && printf 'true' || printf 'false')
  if [[ -n "$stamp_epoch" ]]; then
    last_prune_json="$(printf '{"stamp":"%s","age":"%s","age_seconds":%s}' \
      "$(obs_json_escape "$stamp")" "$(obs_json_escape "$age_txt")" "$age")"
  else
    last_prune_json='{"stamp":null,"age":null,"age_seconds":null}'
  fi
  printf '{"store":"%s","repo":"%s","hot":{"cc-logs.json":{"present":%s,"bytes":%s},"cc-metrics.json":{"present":%s,"bytes":%s},"cc-traces.json":{"present":%s,"bytes":%s}},"hot_total_bytes":%s,"cold":{"present":%s,"bytes":%s,"files":%s},"last_prune":%s,"prune_task":"%s"}\n' \
    "$(obs_json_escape "$STORE")" \
    "$(obs_json_escape "$REPO_ID")" \
    "$logs_bool" "${hot_bytes["cc-logs.json"]}" \
    "$metrics_bool" "${hot_bytes["cc-metrics.json"]}" \
    "$traces_bool" "${hot_bytes["cc-traces.json"]}" \
    "$hot_total_bytes" \
    "$cold_bool" "$cold_bytes" "$cold_files" \
    "$last_prune_json" \
    "$(obs_json_escape "$task_state")"
  exit 0
fi

candidates_csv=""
gaps_csv=""
if ((hot_present_count == 0 && cold_files == 0)); then
  obs_csv_append gaps_csv "$(obs_handoff_gap "otel-store-absent" "$STORE" "no OTEL hot store files or cold parquet files found at $STORE")"
  obs_handoff_envelope "skills/observability/scripts/probe-observability-state.sh" "$REPO_ID" "" "$gaps_csv" "gap"
  exit 0
fi

for name in cc-logs.json cc-metrics.json cc-traces.json; do
  if ((hot_present["$name"] == 0)); then
    obs_csv_append gaps_csv "$(obs_handoff_gap "otel-file-absent" "$STORE/$name" "OTEL store file $name is absent at $STORE/$name")"
  fi
done

if is_windows; then
  if [[ "$task_state" != "provisioned" ]]; then
    cand="$(printf '{"id":"otel-prune-task:%s","dimension":"otel-prune-task","summary":"Windows OTEL prune scheduled task state is %s","locations":[{"path":"."}],"evidence":"prune-task:%s (expected provisioned on Windows)","rung":3,"confidence":"%s","metrics":{"prune_task":"%s","hot_total_bytes":%s},"size_hint":"S","human_gated":true}' \
      "$(obs_json_escape "${task_state// /-}")" \
      "$(obs_json_escape "$task_state")" \
      "$(obs_json_escape "$task_state")" \
      "medium-low" \
      "$(obs_json_escape "$task_state")" \
      "$hot_total_bytes")"
    obs_csv_append candidates_csv "$cand"
  fi
  if [[ -z "$stamp_epoch" ]] || ((age >= 172800)); then
    detail_age="${age_txt:-never}"
    cand="$(printf '{"id":"otel-prune-overdue:windows","dimension":"otel-prune-overdue","summary":"Windows OTEL store prune is overdue (last-prune: %s)","locations":[{"path":"."}],"evidence":"last-prune:%s with %sB hot store","rung":1,"confidence":"high","metrics":{"hot_total_bytes":%s,"last_prune_age":"%s"},"size_hint":"S","human_gated":true}' \
      "$(obs_json_escape "$detail_age")" \
      "$(obs_json_escape "$detail_age")" \
      "$hot_total_bytes" \
      "$hot_total_bytes" \
      "$(obs_json_escape "$detail_age")")"
    obs_csv_append candidates_csv "$cand"
  fi
fi

status="ok"
[[ -n "$gaps_csv" ]] && status="partial"
obs_handoff_envelope "skills/observability/scripts/probe-observability-state.sh" "$REPO_ID" "$candidates_csv" "$gaps_csv" "$status"
