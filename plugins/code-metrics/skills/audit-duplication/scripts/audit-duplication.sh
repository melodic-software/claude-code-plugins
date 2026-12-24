#!/usr/bin/env bash
set -uo pipefail

USAGE="$(
  cat <<'EOF'
/code-metrics:audit-duplication entry point: clone groups across the scope, minus the
replication the repository declares about itself.
  audit-duplication.sh [--json] [--all] [--base <ref>] [--repo <dir>] [--config <resolved.json>] [--registry <file>]... [--keep] [<path>...]
  --json                    print the code-metrics/v3 document instead of the report
  --all                     measure every file, not the change
  --base <ref>              measure the change from the merge-base with <ref>
  --repo <dir>              anchor the scan inside <dir>
  --config <resolved.json>  a resolved configuration
  --registry <file>         a sanctioned-replication registry (repeatable)
  --keep                    keep the document with --json as the next run's baseline
Exit: 0 report produced; 2 usage error; 3 a collector ran and produced nothing parseable.
EOF
)"

SCRIPT_DIR="$(cd "${BASH_SOURCE[0]%/*}" && pwd)"
PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$SCRIPT_DIR/../../.." && pwd)}"
DISPATCH="$PLUGIN_ROOT/scripts/dispatch.sh"
REPORT="$PLUGIN_ROOT/scripts/report.py"
CLUSTER="$SCRIPT_DIR/cluster-clones.py"
FILTER="$SCRIPT_DIR/registry-filter.py"
# shellcheck source=plugins/code-metrics/scripts/entry-common.sh
source "$PLUGIN_ROOT/scripts/entry-common.sh"

JSON=0
KEEP=0
CONFIG=""
CM_REPO=""
REGISTRY_ARGS=()
PASS_ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --json)
      JSON=1
      shift
      ;;
    --keep)
      KEEP=1
      shift
      ;;
    --repo)
      if [[ $# -lt 2 || -z "$2" ]]; then
        echo "audit-duplication.sh: --repo needs a directory path" >&2
        exit 2
      fi
      CM_REPO="$2"
      shift 2
      ;;
    --registry)
      if [[ $# -lt 2 ]]; then
        echo "audit-duplication.sh: --registry needs a value" >&2
        exit 2
      fi
      REGISTRY_ARGS+=("$2")
      shift 2
      ;;
    --config)
      if [[ $# -lt 2 ]]; then
        echo "audit-duplication.sh: --config needs a value" >&2
        exit 2
      fi
      CONFIG="$2"
      shift 2
      ;;
    --user-file)
      cm_set_user_file "$@" || exit 2
      shift 2
      ;;
    --help | -h)
      cm_usage_banner --usage "$USAGE"
      exit 0
      ;;
    *)
      PASS_ARGS+=("$1")
      shift
      ;;
  esac
done

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
# shellcheck source=plugins/code-metrics/scripts/python-resolve.sh
source "$PLUGIN_ROOT/scripts/python-resolve.sh"
cm_require_python audit-duplication.sh

if [[ -n "$CM_REPO" ]]; then
  [[ -z "$CONFIG" ]] || CONFIG="$(cm_abs_path "$CONFIG")"
  for i in "${!REGISTRY_ARGS[@]}"; do
    [[ ! -f "${REGISTRY_ARGS[i]}" ]] || REGISTRY_ARGS[i]="$(cm_abs_path "${REGISTRY_ARGS[i]}")"
  done
  cm_abs_forwarded_args "${PASS_ARGS[@]}"
  PASS_ARGS=("${CM_NORMALIZED_ARGS[@]}")
  cm_enter_repo "$CM_REPO"
fi

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
[[ -n "$ROOT" ]] || ROOT="$PWD"

if [[ -z "$CONFIG" ]]; then
  CONFIG="$WORK/config.json"
  cm_resolve_config "$CONFIG" || exit 2
fi

if ! "${PY[@]}" -I "$SCRIPT_DIR/read_duplication_config.py" "$CONFIG" >"$WORK/dup-fields"; then
  exit 2
fi
mapfile -t DUP <"$WORK/dup-fields"
if [[ ${#DUP[@]} -lt 6 ]]; then
  echo "audit-duplication.sh: the resolved configuration could not be read" >&2
  exit 2
fi
export CODE_METRICS_DUP_MIN_TOKENS="${DUP[0]}"
export CODE_METRICS_DUP_MIN_LINES="${DUP[1]}"
export CODE_METRICS_DUP_IGNORE="${DUP[2]}"
export CODE_METRICS_DUP_MAX_LINES="${DUP[3]}"
export CODE_METRICS_DUP_MAX_SIZE="${DUP[4]}"
ROLLUP_DEPTH="${DUP[5]}"
if ! "${PY[@]}" "$PLUGIN_ROOT/scripts/resolve-config.py" --from-json "$CONFIG" --format registries >"$WORK/registries"; then
  echo "audit-duplication.sh: the configured registries could not be read (see the message above)" >&2
  exit 2
fi
mapfile -t CONFIGURED_REGISTRIES <"$WORK/registries"

FILTER_ARGS=(--root "$ROOT")
resolve_registry() {
  if [[ -f "$1" ]]; then
    printf '%s\n' "$1"
  elif [[ -f "$ROOT/$1" ]]; then
    printf '%s\n' "$ROOT/$1"
  else
    return 1
  fi
}
for registry in "${REGISTRY_ARGS[@]:-}" "${CONFIGURED_REGISTRIES[@]:-}"; do
  [[ -n "$registry" ]] || continue
  if ! resolved="$(resolve_registry "$registry")"; then
    echo "audit-duplication.sh: registry not found: $registry" >&2
    exit 2
  fi
  FILTER_ARGS+=(--registry "$resolved")
done

bash "$DISPATCH" audit-duplication --measures duplication --config "$CONFIG" --no-anchor ${PASS_ARGS[@]+"${PASS_ARGS[@]}"} >"$WORK/report.json"
rc=$?
[[ $rc -eq 0 || $rc -eq 3 ]] || exit "$rc"

"${PY[@]}" "$CLUSTER" --root "$ROOT" <"$WORK/report.json" >"$WORK/clustered.json" || exit 2
"${PY[@]}" "$FILTER" "${FILTER_ARGS[@]}" <"$WORK/clustered.json" >"$WORK/filtered.json" || exit 2
"${PY[@]}" "$REPORT" resummarize --root "$ROOT" <"$WORK/filtered.json" >"$WORK/summed.json" || exit 2
"${PY[@]}" "$FILTER" --zero-floor --root "$ROOT" <"$WORK/summed.json" >"$WORK/final.json" || exit 2

cm_anchor_document "$WORK/final.json" || exit 2

# shellcheck source=plugins/code-metrics/scripts/persist-report.sh
source "$PLUGIN_ROOT/scripts/persist-report.sh"
if REPORT_DIR="$(cm_report_dir 2>/dev/null)" && [[ -d "$REPORT_DIR" ]]; then
  "${PY[@]}" -I "$SCRIPT_DIR/record_trend.py" "$REPORT_DIR" "$WORK/final.json" "$WORK/trend-line" 2>/dev/null || true
fi

if [[ "$JSON" -eq 1 && "$KEEP" -eq 1 ]]; then
  cm_persist_report audit-duplication "$WORK/final.json" >/dev/null || true
fi
cm_emit_document audit-duplication "$JSON" "$WORK/final.json" --rollup-depth "$ROLLUP_DEPTH" || exit 2
if [[ "$JSON" -eq 0 && -s "$WORK/trend-line" ]]; then
  cat "$WORK/trend-line"
fi
exit "$rc"
