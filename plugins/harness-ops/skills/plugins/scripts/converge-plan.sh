#!/usr/bin/env bash
# Exit codes:
#   0  plan emitted (an empty plan is success)
#   1  a marketplace run could not be resolved (fleet-state.sh exit 1, or an error
#      block in the report)
#   2  usage error, jq missing, or an unusable report

set -uo pipefail

unset GIT_DIR GIT_WORK_TREE

script_src="${BASH_SOURCE[0]}"
case "$script_src" in
  */*) script_src_dir="${script_src%/*}" ;;
  *) script_src_dir="." ;;
esac

JQ_CAPTURE="$script_src_dir/jq-capture.sh"
if [[ -f "$JQ_CAPTURE" ]]; then
  # shellcheck source=jq-capture.sh
  builtin source "$JQ_CAPTURE"
else
  echo "ERROR: jq-capture.sh not found at $JQ_CAPTURE" >&2
  exit 2
fi

usage() {
  local text
  IFS= read -r -d '' text <<'EOF' || true
converge-plan.sh: read-only converge plan, one row per lagging (projectPath, id), as JSON.

Usage:
  converge-plan.sh [--marketplace <name>]
  converge-plan.sh --from <report.json> [--marketplace <name>]

Runs fleet-state.sh unless --from names a saved single-marketplace report.
Classes: actionable, worktree, blocked-absent, blocked-home, blocked-catalog.

Exit: 0 plan emitted; 1 marketplace could not be resolved; 2 usage error, jq
missing, or an unusable report.

The output shape is in context/script-contracts.md, and the rules behind a row are in
context/converge-rules.md.
EOF
  printf '%s\n' "$text"
}

TARGET=""
FROM_REPORT=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --marketplace)
      TARGET="${2:-}"
      if [[ -z "$TARGET" ]]; then
        echo "ERROR: --marketplace requires a name" >&2
        exit 2
      fi
      shift 2
      ;;
    --from)
      FROM_REPORT="${2:-}"
      if [[ -z "$FROM_REPORT" ]]; then
        echo "ERROR: --from requires a report path" >&2
        exit 2
      fi
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: unknown argument: $1 (see --help)" >&2
      exit 2
      ;;
  esac
done

if ! command -v jq >/dev/null 2>&1; then
  echo "ERROR: jq required (install with: winget install jqlang.jq | apt install jq | brew install jq)" >&2
  exit 2
fi

report=""
if [[ -n "$FROM_REPORT" ]]; then
  if [[ ! -f "$FROM_REPORT" ]]; then
    echo "ERROR: --from report not found: $FROM_REPORT" >&2
    exit 2
  fi
  report=$(<"$FROM_REPORT")
else
  fs_args=()
  [[ -n "$TARGET" ]] && fs_args+=(--marketplace "$TARGET")
  fs_rc=0
  report=$("$script_src_dir/fleet-state.sh" ${fs_args[@]+"${fs_args[@]}"}) || fs_rc=$?
  if ((fs_rc != 0)); then
    echo "ERROR: fleet-state.sh failed (exit $fs_rc)" >&2
    exit $((fs_rc == 1 ? 1 : 2))
  fi
fi

shape=""
# shellcheck disable=SC2016  # a jq program: every $var is a jq variable
if ! jq_to shape -r '
      if type != "object" then "err:not a JSON object"
      elif has("marketplaces") then "err:this is an --all envelope, not a single-marketplace report"
      elif (.marketplace | type) != "object" then "err:missing field .marketplace"
      elif (.marketplace.error // null) != null then "fail:" + (.marketplace.error | tostring)
      elif (.marketplace.name | type) != "string" then "err:missing or wrong-typed field .marketplace.name"
      elif (.divergences | type) != "array" then "err:missing or wrong-typed field .divergences (expected an array)"
      elif (.catalog_versions | type) != "object" then "err:missing or wrong-typed field .catalog_versions (expected an object)"
      else "ok:" + .marketplace.name end' <<<"$report" 2>/dev/null; then
  shape="err:not valid JSON"
fi
case "$shape" in
  ok:*) ;;
  fail:*)
    echo "ERROR: marketplace could not be resolved: ${shape#fail:}" >&2
    exit 1
    ;;
  *)
    echo "ERROR: not a usable fleet-state report: ${shape#err:}" >&2
    exit 2
    ;;
esac
if [[ -n "$TARGET" && "$TARGET" != "${shape#ok:}" ]]; then
  echo "ERROR: report is for marketplace '${shape#ok:}', not '$TARGET'" >&2
  exit 2
fi

paths_needed=""
if ! jq_to paths_needed -r -f "$script_src_dir/converge-paths.jq" <<<"$report"; then
  echo "ERROR: could not plan the report" >&2
  exit 2
fi

committed_body=""
path_json=""
while IFS= read -r p; do
  [[ -n "$p" ]] || continue
  state='"unknown"'
  ls_rc=0
  git -C "${p//\\//}" ls-files --error-unmatch .claude/settings.json >/dev/null 2>&1 || ls_rc=$?
  if ((ls_rc == 1)); then
    state='"untracked"'
  elif ((ls_rc == 0)); then
    state='"tracked"'
  fi
  LC_ALL=C json_string_to path_json "$p"
  [[ -z "$committed_body" ]] || committed_body+=","
  committed_body+="$path_json:$state"
done <<<"$paths_needed"
committed="{$committed_body}"

plan=""
if ! jq_to plan -c -f "$script_src_dir/converge-plan.jq" --argjson committed "$committed" <<<"$report"; then
  echo "ERROR: could not plan the report" >&2
  exit 2
fi
printf '%s\n' "$plan"
