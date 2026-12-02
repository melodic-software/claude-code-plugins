#!/usr/bin/env bash
# Exit codes:
#   0  the OTEL store lines were emitted
#   3  invalid or missing argument

set -uo pipefail

err() { printf 'ERROR: %s\n' "$*" >&2; }

usage() {
  cat <<'EOF'
probe-observability-state.sh: report the OTEL store's state for the observability skill.

Usage:
  probe-observability-state.sh --otel-store

  --otel-store   six lines: each OTEL store file's size, the cold tier, last prune, prune task

Exit codes:
  0  the OTEL store lines were emitted
  3  invalid or missing argument
EOF
}

is_windows() { [[ "${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin* || "${OSTYPE:-}" == win* ]]; }

case "${1:-}" in
  --otel-store) ;;
  -h | --help)
    usage
    exit 0
    ;;
  "")
    err "a mode is required: --otel-store (see --help)"
    exit 3
    ;;
  *)
    err "unknown argument: $1 (see --help)"
    exit 3
    ;;
esac
if (($# > 1)); then
  err "unknown argument: $2 (see --help)"
  exit 3
fi

repo_root() {
  local root
  root="$(git rev-parse --show-toplevel 2>/dev/null | tr -d '\r')"
  printf '%s\n' "${root:-$PWD}"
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
    "$arguments" == *harness-ops@* &&
    ("$arguments" == *skills/observability/otel/prune-otel-store.sh* ||
    "$arguments" == *skills/observability/scripts/prune-otel-store.sh*) ]]; then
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

STORE="${CC_OTEL_STORE:-$(repo_root)/.claude/observability/otel}"
is_windows && STORE="${STORE//\\//}"
for name in cc-logs.json cc-metrics.json cc-traces.json; do
  if [[ -f "$STORE/$name" ]]; then
    printf '%s:%sB\n' "$name" "$(wc -c <"$STORE/$name" 2>/dev/null || echo 0)"
  else
    printf '%s:absent\n' "$name"
  fi
done
cold_bytes=0
cold_files=0
shopt -s nullglob
for f in "$STORE"/cold/*.parquet; do
  cold_bytes=$((cold_bytes + $(wc -c <"$f" 2>/dev/null || echo 0)))
  cold_files=$((cold_files + 1))
done
shopt -u nullglob
if ((cold_files)); then
  printf 'cold:%sB (%s files)\n' "$cold_bytes" "$cold_files"
else
  printf 'cold:absent\n'
fi
stamp=""
[[ -f "$STORE/.last-prune" ]] && read -r stamp <"$STORE/.last-prune" 2>/dev/null
stamp="${stamp%$'\r'}"
stamp_epoch=""
if [[ -n "$stamp" ]]; then
  stamp_epoch="$(date -u -d "$stamp" +%s 2>/dev/null || date -j -u -f %Y-%m-%dT%H:%M:%SZ "$stamp" +%s 2>/dev/null || true)" # portability-ok: BSD date -j fallback on the same line
fi
if [[ -n "$stamp_epoch" ]]; then
  age=$(($(date +%s) - stamp_epoch))
  ((age < 0)) && age=0
  if ((age >= 172800)); then age_txt="$((age / 86400))d"; else age_txt="$((age / 3600))h"; fi
  printf 'last-prune:%s (%s)\n' "$stamp" "$age_txt"
else
  printf 'last-prune:never\n'
fi
printf 'prune-task:%s\n' "$(prune_task_state)"
