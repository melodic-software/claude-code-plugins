#!/usr/bin/env bash
set -uo pipefail

USAGE="$(
  cat <<'EOF'
/code-metrics:audit-suppressions entry point: every lint and type-checker suppression in scope,
with its rule ids, its reason, and whether it names a listed correctness rule.
  audit-suppressions.sh [--json | --findings [--memory-dir <dir>]] [--include-configs] [--unattended] [--repo <dir>] [--all] [--base <ref>] [--config <resolved.json>] [<path>...]
  --json                    print the document (or candidate-handoff/v1 with --unattended) instead of the report
  --include-configs         also audit linter/formatter/scanner config files for rule disables and path exclusions
  --unattended              strictly read-only; writes no persisted report and emits candidate-handoff/v1 with --json
  --repo <dir>              anchor the scan inside <dir> without writing to it
  --findings                also write a review-findings file and print its path
  --memory-dir <dir>        memory dir for --findings (default .work under the repository root)
  --all                     scan whole files, not only the lines the change adds
  --base <ref>              measure the change from the merge-base with <ref>
  --config <resolved.json>  a resolved configuration
Exit 0 report produced, 2 usage error or a scan that failed.
EOF
)"

SCRIPT_DIR="$(cd "${BASH_SOURCE[0]%/*}" && pwd)"
PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$SCRIPT_DIR/../../.." && pwd)}"
DISPATCH="$PLUGIN_ROOT/scripts/dispatch.sh"
SCANNER="$SCRIPT_DIR/suppression-scan.py"
CONFIG_SCANNER="$SCRIPT_DIR/config-exclusion-scan.py"
FINDINGS_WRITER="$SCRIPT_DIR/suppression_findings.py"
HANDOFF_WRITER="$SCRIPT_DIR/suppression_handoff.py"
# shellcheck source=plugins/code-metrics/scripts/entry-common.sh
source "$PLUGIN_ROOT/scripts/entry-common.sh"

die_usage() {
  printf 'audit-suppressions.sh: %s\n' "$1" >&2
  exit 2
}

JSON=0
FINDINGS=0
INCLUDE_CONFIGS=0
UNATTENDED=0
CM_REPO=""
MEMORY_DIR=.work
ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --json)
      JSON=1
      shift
      ;;
    --include-configs)
      INCLUDE_CONFIGS=1
      shift
      ;;
    --unattended)
      UNATTENDED=1
      shift
      ;;
    --repo)
      [[ $# -ge 2 && -n "$2" ]] || die_usage "--repo needs a directory path"
      CM_REPO="$2"
      shift 2
      ;;
    --findings)
      FINDINGS=1
      shift
      ;;
    --memory-dir)
      [[ $# -ge 2 && -n "$2" ]] || die_usage "--memory-dir needs a value"
      MEMORY_DIR="$2"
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
    --)
      ARGS+=("$@")
      break
      ;;
    *)
      ARGS+=("$1")
      shift
      ;;
  esac
done

if [[ "$UNATTENDED" -eq 1 && "$FINDINGS" -eq 1 ]]; then
  die_usage "--findings writes a file and cannot be combined with --unattended"
fi

if [[ -n "$CM_REPO" ]]; then
  cm_abs_forwarded_args ${ARGS[@]+"${ARGS[@]}"}
  ARGS=(${CM_NORMALIZED_ARGS[@]+"${CM_NORMALIZED_ARGS[@]}"})
  cm_enter_repo "$CM_REPO"
fi

BRANCH=""
if [[ "$FINDINGS" -eq 1 ]]; then
  [[ "$JSON" -eq 0 ]] || die_usage "--findings prints the markdown report; drop --json"
  BRANCH="$(git branch --show-current 2>/dev/null || true)"
  [[ -n "$BRANCH" ]] || die_usage "--findings: no current branch (detached HEAD or not a git repository); no findings file written"
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
# shellcheck source=plugins/code-metrics/scripts/python-resolve.sh
source "$PLUGIN_ROOT/scripts/python-resolve.sh"
if ! cm_resolve_python; then
  die_usage "$CM_PYTHON_MISSING"
fi
START_MS=""
if [[ "$JSON" -eq 1 && "$UNATTENDED" -eq 1 ]]; then
  START_MS="$("${PY[@]}" -I -c 'import time; print(int(time.time() * 1000))')"
fi

cm_split_config ${ARGS[@]+"${ARGS[@]}"}
if [[ -z "$CM_CONFIG" ]]; then
  CM_CONFIG="$WORK/config.json"
  cm_resolve_config "$CM_CONFIG" || exit 2
fi

MODE=change
BASE=""
BASE_SET=0
set -- "${CM_PASS_ARGS[@]}"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --all) MODE=all ;;
    --base)
      [[ $# -ge 2 ]] || die_usage "--base needs a value"
      BASE="$2"
      BASE_SET=1
      shift
      ;;
    --)
      MODE=paths
      break
      ;;
    -*) die_usage "unknown option: $1" ;;
    *) [[ "$MODE" == all ]] || MODE=paths ;;
  esac
  shift
done
if ! cfg="$("${PY[@]}" -I -c '
import json, sys
try:
    scope = json.load(open(sys.argv[1], encoding="utf-8")).get("scope") or {}
    base = scope.get("base")
except (OSError, ValueError, AttributeError) as exc:
    sys.exit(f"audit-suppressions: cannot read the configuration {sys.argv[1]}: {exc}")
print(scope.get("default") or "change", base.strip() if isinstance(base, str) and base.strip() else "auto")
' "$CM_CONFIG")"; then
  exit 2
fi
read -r CFG_DEFAULT CFG_BASE <<<"$cfg"
if [[ "$MODE" == change && "$BASE_SET" -eq 0 && "$CFG_DEFAULT" == all ]]; then MODE=all; fi
[[ "$BASE_SET" -eq 1 ]] || BASE="$CFG_BASE"

BASE_SHA=""
INLINE_SKIPPED_REASON=""
skip_inline_or_die() {
  [[ "$UNATTENDED" -eq 1 && "$JSON" -eq 1 ]] || die_usage "$1; pass --base <ref>"
  INLINE_SKIPPED_REASON="$1"
}
if [[ "$MODE" == change ]]; then
  if [[ "$BASE" == auto ]]; then
    BASE="$(cm_default_branch)"
    [[ -n "$BASE" ]] || skip_inline_or_die "cannot find a default branch for the merge-base"
  fi
  if [[ -z "$INLINE_SKIPPED_REASON" ]]; then
    [[ "$BASE" != -* ]] || die_usage "a base ref must not start with '-': $BASE"
    BASE_SHA="$(git merge-base HEAD "$BASE" 2>/dev/null || true)"
    [[ -n "$BASE_SHA" ]] || skip_inline_or_die "no merge-base between HEAD and $BASE"
  fi
fi

if [[ -z "$INLINE_SKIPPED_REASON" ]]; then
  bash "$DISPATCH" audit-suppressions --measures file_lines --print-scope --config "$CM_CONFIG" \
    "${CM_PASS_ARGS[@]}" >"$WORK/languages" || exit 2
  cut -f2- "$WORK/languages" >"$WORK/scope"
else
  : >"$WORK/languages"
  : >"$WORK/scope"
fi

SCAN_ARGS=(--paths-from "$WORK/scope")
if [[ -n "$BASE_SHA" ]]; then
  SCAN_ARGS+=(--diff "$BASE_SHA")
fi

"${PY[@]}" -I -c '
import json, sys
config = json.load(open(sys.argv[1], encoding="utf-8"))
rules = (config.get("suppressions") or {}).get("correctness_rules") or []
print("\n".join(str(r) for r in rules if str(r).strip()))
' "$CM_CONFIG" >"$WORK/rules" || exit 2
SCAN_ARGS+=(--correctness-rules "$WORK/rules" --unread-to "$WORK/unread")

if [[ -z "$INLINE_SKIPPED_REASON" && -s "$WORK/scope" ]]; then
  "${PY[@]}" "$SCANNER" "${SCAN_ARGS[@]}" >"$WORK/found.json" || exit 2
else
  printf '[]\n' >"$WORK/found.json"
  : >"$WORK/unread"
fi

if [[ "$INCLUDE_CONFIGS" -eq 1 ]]; then
  "${PY[@]}" "$CONFIG_SCANNER" --repo "$PWD" --json >"$WORK/configs.json" || exit 2
else
  printf '{"config_files":[],"counts":{"exclusions":0,"unjustified":0},"exclusions":[],"gaps":[]}\n' >"$WORK/configs.json"
fi

"${PY[@]}" -I "$SCRIPT_DIR/suppression_document.py" "$CM_CONFIG" "$WORK/found.json" "$MODE" "$BASE_SHA" "$WORK/scope" "$WORK/unread" "$WORK/configs.json" "$INCLUDE_CONFIGS" >"$WORK/report.json" || exit 2

if [[ "$JSON" -eq 1 && "$UNATTENDED" -eq 1 ]]; then
  ORIGIN_URL="$(git remote get-url origin 2>/dev/null || true)"
  REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
  "${PY[@]}" -I "$HANDOFF_WRITER" "$WORK/report.json" "$WORK/configs.json" "$START_MS" "$INCLUDE_CONFIGS" \
    "$INLINE_SKIPPED_REASON" "$ORIGIN_URL" "${REPO_ROOT:-$PWD}" || exit 2
  exit 0
fi

if [[ "$JSON" -eq 1 ]]; then
  cat "$WORK/report.json"
  exit 0
fi

KEPT=""
if [[ "$UNATTENDED" -eq 0 ]]; then
  # shellcheck source=plugins/code-metrics/scripts/persist-report.sh
  source "$PLUGIN_ROOT/scripts/persist-report.sh"
  KEPT="$(cm_persist_report audit-suppressions "$WORK/report.json")" || KEPT=""
fi

"${PY[@]}" -I "$SCRIPT_DIR/suppression_report.py" "$WORK/report.json" "$KEPT" || exit 2

[[ "$FINDINGS" -eq 1 ]] || exit 0

ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || die_usage "--findings: not inside a git repository"
"${PY[@]}" -I "$FINDINGS_WRITER" "$WORK/report.json" "$BRANCH" "$ROOT" "$MEMORY_DIR" || exit 2
exit 0
