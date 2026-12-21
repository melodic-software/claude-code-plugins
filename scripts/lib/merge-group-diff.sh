# shellcheck shell=bash

MG_DIFF_ACTIVE=0
MG_DIFF_FILES=""
# shellcheck disable=SC2034 # read by scripts sourcing this library
MG_DIFF_MATCHED=1
MG_DIFF_GLOBAL_WORKFLOW_RE='^(\.github/workflows/pr-require-checks\.yml|\.github/actions/pr-require-checks/|\.github/capabilities/pr-checks/|scripts/lib/hygiene-runner\.sh|scripts/lib/merge-group-diff\.sh)'

mg_diff::load() {
  MG_DIFF_ACTIVE=0
  MG_DIFF_FILES=""
  if [[ "${GITHUB_EVENT_NAME:-}" != merge_group || -z "${DIFF_BASE:-}" ]]; then
    return 0
  fi
  local diff_out
  if ! diff_out="$(git diff --name-only "$DIFF_BASE...HEAD" 2>/dev/null)"; then
    return 0
  fi
  MG_DIFF_FILES="$diff_out"
  MG_DIFF_ACTIVE=1
  return 0
}

mg_diff::check_match() {
  local pattern="$1"
  if [[ "${MG_DIFF_ACTIVE:-0}" -ne 1 ]]; then
    MG_DIFF_MATCHED=1
    return 0
  fi
  if [[ -n "$MG_DIFF_FILES" ]] && grep -qE -- "$pattern" <<<"$MG_DIFF_FILES"; then
    MG_DIFF_MATCHED=1
  else
    # shellcheck disable=SC2034 # read by scripts sourcing this library
    MG_DIFF_MATCHED=0
  fi
  return 0
}

mg_diff::check_gate() {
  local pattern="$1"
  mg_diff::check_match "${MG_DIFF_GLOBAL_WORKFLOW_RE}|${pattern}"
}

mg_diff::changed_plugins() {
  if [[ "${MG_DIFF_ACTIVE:-0}" -ne 1 || -z "$MG_DIFF_FILES" ]]; then
    return 0
  fi
  sed -nE 's#^(plugins/[^/]+)/.*#\1/#p' <<<"$MG_DIFF_FILES" | LC_ALL=C sort -u
}

mg_diff::existing_changed_files() {
  if [[ "${MG_DIFF_ACTIVE:-0}" -ne 1 || -z "$MG_DIFF_FILES" ]]; then
    return 0
  fi
  local path
  while IFS= read -r path; do
    [[ -n "$path" && -f "$path" ]] && printf '%s\n' "$path"
  done <<<"$MG_DIFF_FILES"
}
