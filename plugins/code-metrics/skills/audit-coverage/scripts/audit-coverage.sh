#!/usr/bin/env bash
set -uo pipefail

USAGE="$(
  cat <<'EOF'
/code-metrics:audit-coverage entry point: line coverage per file and function, and CRAP per
function, read from coverage artifacts a build already produced.
  audit-coverage.sh [--json] [--all] [--base <ref>] [--repo <dir>] [--config <resolved.json>] [--artifacts <path>]... [<path>...]
  --json                    print the code-metrics/v3 document instead of the report
  --all                     measure every file, not the change
  --base <ref>              measure the change from the merge-base with <ref>
  --repo <dir>              anchor the scan inside <dir>
  --config <resolved.json>  a resolved configuration
  --artifacts <path>        a coverage artifact to read (repeatable)
Exit: 0 report produced, including an empty one; 2 usage error, including a named artifact or
scope path that does not exist; 3 a collector ran and produced nothing parseable.
EOF
)"

SCRIPT_DIR="$(cd "${BASH_SOURCE[0]%/*}" && pwd)"
PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$SCRIPT_DIR/../../.." && pwd)}"
REPORT="$PLUGIN_ROOT/scripts/report.py"
PARSERS="$PLUGIN_ROOT/scripts/parsers"
COMPLEXITY="$PLUGIN_ROOT/skills/audit/scripts/audit-complexity.sh"
WELL_KNOWN=(coverage/lcov.info lcov.info coverage.xml cobertura.xml coverage.json coverage.out cover.out)
# shellcheck source=plugins/code-metrics/scripts/entry-common.sh
source "$PLUGIN_ROOT/scripts/entry-common.sh"

JSON=0
CONFIG=""
CM_REPO=""
NAMED=()
ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --json)
      JSON=1
      shift
      ;;
    --repo)
      if [[ $# -lt 2 || -z "$2" ]]; then
        echo "audit-coverage.sh: --repo needs a directory path" >&2
        exit 2
      fi
      CM_REPO="$2"
      shift 2
      ;;
    --artifacts)
      if [[ $# -lt 2 ]]; then
        echo "audit-coverage.sh: --artifacts needs a path" >&2
        exit 2
      fi
      NAMED+=("$2")
      shift 2
      ;;
    --config)
      if [[ $# -lt 2 ]]; then
        echo "audit-coverage.sh: --config needs a path" >&2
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
      ARGS+=("$1")
      shift
      ;;
  esac
done

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
# shellcheck source=plugins/code-metrics/scripts/python-resolve.sh
source "$PLUGIN_ROOT/scripts/python-resolve.sh"
cm_require_python audit-coverage.sh

if [[ -n "$CM_REPO" ]]; then
  [[ -z "$CONFIG" ]] || CONFIG="$(cm_abs_path "$CONFIG")"
  if [[ ${#NAMED[@]} -gt 0 ]]; then
    ABS_NAMED=()
    for n in "${NAMED[@]}"; do
      if [[ -f "$n" ]]; then
        ABS_NAMED+=("$(cm_abs_path "$n")")
      else
        ABS_NAMED+=("$n")
      fi
    done
    NAMED=("${ABS_NAMED[@]}")
  fi
  cm_abs_forwarded_args "${ARGS[@]}"
  ARGS=("${CM_NORMALIZED_ARGS[@]}")
  cm_enter_repo "$CM_REPO"
fi

if [[ -z "$CONFIG" ]]; then
  CONFIG="$WORK/config.json"
  cm_resolve_config "$CONFIG" || exit 2
fi

ROOT="$(git rev-parse --show-toplevel 2>/dev/null)"
[[ -n "$ROOT" ]] || ROOT="$PWD"

config_list() {
  "${PY[@]}" -I -c '
import json, sys
document = json.load(open(sys.argv[1]))
node = document.get("coverage") or {}
for entry in node.get(sys.argv[2]) or []:
    print(entry)
' "$CONFIG" "$1"
}

while IFS= read -r line; do
  [[ -n "$line" ]] && NAMED+=("$line")
done < <(config_list artifacts)

PREFIX_ARGS=()
while IFS= read -r line; do
  [[ -n "$line" ]] && PREFIX_ARGS+=(--prefix-strip "$line")
done < <(config_list path_prefix_strip)

ARTIFACT_PATHS=()
SEARCHED=()
for named in ${NAMED[@]+"${NAMED[@]}"}; do
  candidate="$named"
  [[ "$candidate" == /* || -e "$candidate" ]] || candidate="$ROOT/$named"
  if [[ ! -f "$candidate" ]]; then
    echo "audit-coverage.sh: named coverage artifact does not exist: $named" >&2
    exit 2
  fi
  ARTIFACT_PATHS+=("$candidate")
  SEARCHED+=("$named")
done

if [[ ${#ARTIFACT_PATHS[@]} -eq 0 ]]; then
  FIND_PRED=()
  for name in "${WELL_KNOWN[@]}"; do
    SEARCHED+=("$name")
    [[ ${#FIND_PRED[@]} -eq 0 ]] || FIND_PRED+=(-o)
    FIND_PRED+=(-path "*/$name")
  done
  while IFS= read -r found; do
    [[ -n "$found" ]] && ARTIFACT_PATHS+=("$found")
  done < <(find "$ROOT" -maxdepth 3 \
    \( -name node_modules -o -name .git -o -name vendor \) -prune -o \
    -type f \( "${FIND_PRED[@]}" \) -print 2>/dev/null)
fi

detect_format() {
  local artifact="$1" first
  first="$(grep -v '^[[:space:]]*$' "$artifact" 2>/dev/null | head -n 1)"
  if [[ "$first" == mode:* ]]; then
    printf 'go_cover\n'
    return 0
  fi
  if grep -qE '^(SF|TN):' < <(head -n 200 "$artifact"); then
    printf 'lcov\n'
    return 0
  fi
  if grep -q '<coverage' < <(head -n 200 "$artifact"); then
    printf 'cobertura\n'
    return 0
  fi
  if grep -q '"files"' < <(head -c 4096 "$artifact") && grep -q '"meta"' < <(head -c 4096 "$artifact"); then
    printf 'coverage_py_json\n'
    return 0
  fi
  return 1
}

ARTIFACT_ARGS=()
index=0
for artifact in ${ARTIFACT_PATHS[@]+"${ARTIFACT_PATHS[@]}"}; do
  format="$(detect_format "$artifact")"
  if [[ -z "$format" ]]; then
    echo "audit-coverage.sh: unrecognized coverage format, skipped: $artifact" >&2
    continue
  fi
  parsed="$WORK/parsed-$index.json"
  if ! CODE_METRICS_SCAN_ROOT="$ROOT" "${PY[@]}" "$PARSERS/$format.py" "$artifact" >"$parsed"; then
    echo "audit-coverage.sh: $format parser produced nothing for $artifact, skipped" >&2
    continue
  fi
  ARTIFACT_ARGS+=(--artifacts "$format:$parsed")
  index=$((index + 1))
done

SEARCHED_ARGS=()
for entry in ${SEARCHED[@]+"${SEARCHED[@]}"}; do
  SEARCHED_ARGS+=(--searched "$entry")
done

if [[ ${#ARTIFACT_ARGS[@]} -eq 0 ]]; then
  printf '{"measures": [], "run": []}\n' >"$WORK/complexity.json"
  bash "$PLUGIN_ROOT/scripts/dispatch.sh" audit-coverage --measures coverage --config "$CONFIG" \
    --print-scope --scope-json "$WORK/scope.json" ${ARGS[@]+"${ARGS[@]}"} >"$WORK/scope-files.txt"
  rc=$?
  [[ $rc -eq 0 ]] || exit "$rc"
else
  bash "$COMPLEXITY" --json --config "$CONFIG" --no-collapse --no-anchor ${ARGS[@]+"${ARGS[@]}"} >"$WORK/complexity.json"
  rc=$?
  if [[ $rc -ne 0 && $rc -ne 3 ]]; then
    exit "$rc"
  fi
  "${PY[@]}" -I -c '
import json, sys
document = json.load(open(sys.argv[1]))
json.dump(document.get("scope") or {}, open(sys.argv[2], "w"))
' "$WORK/complexity.json" "$WORK/scope.json" || exit 2
  bash "$PLUGIN_ROOT/scripts/dispatch.sh" audit-coverage --measures coverage --config "$CONFIG" \
    --print-scope ${ARGS[@]+"${ARGS[@]}"} >"$WORK/scope-files.txt" || exit 2
fi

"${PY[@]}" "$SCRIPT_DIR/join.py" --complexity "$WORK/complexity.json" \
  --scope "$WORK/scope-files.txt" --root "$ROOT" \
  ${PREFIX_ARGS[@]+"${PREFIX_ARGS[@]}"} ${ARTIFACT_ARGS[@]+"${ARTIFACT_ARGS[@]}"} \
  ${SEARCHED_ARGS[@]+"${SEARCHED_ARGS[@]}"} \
  --measures-out "$WORK/rows.jsonl" --run-out "$WORK/run.jsonl" >/dev/null || exit 2

"${PY[@]}" "$REPORT" thresholds --config "$CONFIG" --measures coverage,crap >"$WORK/thresholds.json" || exit 2
"${PY[@]}" "$REPORT" assemble --skill audit-coverage --scope "$WORK/scope.json" \
  --run "$WORK/run.jsonl" --measures "$WORK/rows.jsonl" \
  --thresholds "$WORK/thresholds.json" >"$WORK/assembled.json" || exit 2
# shellcheck source=plugins/code-metrics/scripts/replica-collapse.sh
source "$PLUGIN_ROOT/scripts/replica-collapse.sh"
cm_collapse_replicas "$CONFIG" "$WORK/assembled.json" "$WORK/report.json" || exit 2

cm_anchor_document "$WORK/report.json" || exit 2
cm_emit_document audit-coverage "$JSON" "$WORK/report.json" || exit 2
exit "$rc"
