# shellcheck shell=bash

MG_DIFF_ACTIVE=0
MG_DIFF_FILES=""
# shellcheck disable=SC2034 # read by scripts sourcing this library
MG_DIFF_MATCHED=1
MG_DIFF_GLOBAL_WORKFLOW_RE='^(\.github/workflows/pr-require-checks\.yml|\.github/actions/pr-require-checks/lint-repo/action\.yml|scripts/lib/hygiene-runner\.sh|scripts/lib/merge-group-diff\.sh)'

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

mg_diff::helper_files() {
  local -a queue=("$@")
  local i name seen=" "
  for ((i = 0; i < ${#queue[@]}; i++)); do
    [[ -f "${queue[i]}" ]] || continue
    while IFS= read -r name; do
      [[ -f "scripts/lib/$name" && "$seen" != *" $name "* ]] || continue
      seen+="$name "
      queue+=("scripts/lib/$name")
      printf 'scripts/lib/%s\n' "$name"
    done < <(grep -oE '[[:alnum:]_.-]+\.(awk|cjs|jq|js|mjs|py|sh)' "${queue[i]}")
  done
}

mg_diff::check_gate() {
  local pattern="${MG_DIFF_GLOBAL_WORKFLOW_RE}|$1"
  shift
  if [[ "${MG_DIFF_ACTIVE:-0}" -ne 1 ]]; then
    MG_DIFF_MATCHED=1
    return 0
  fi
  if [[ -n "$MG_DIFF_FILES" ]] &&
    { grep -qE -- "$pattern" <<<"$MG_DIFF_FILES" || grep -qxFf <(mg_diff::helper_files "$@") <<<"$MG_DIFF_FILES"; }; then
    MG_DIFF_MATCHED=1
  else
    # shellcheck disable=SC2034 # read by scripts sourcing this library
    MG_DIFF_MATCHED=0
  fi
  return 0
}

mg_diff::run_gate() {
  local gate="$1" inputs="$2" pattern="$3"
  shift 3
  mg_diff::check_gate "$pattern" "$@"
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No $inputs changed since $DIFF_BASE; skipping $gate on merge_group."
    return 0
  fi
  "$@"
}

mg_diff::unchanged_since_base() {
  local changed
  local -a helpers=()
  [[ -n "${DIFF_BASE:-}" ]] || return 1
  mapfile -t helpers < <(mg_diff::helper_files "$@")
  changed="$(git diff --name-only "$DIFF_BASE...HEAD" -- "$@" ${helpers[@]+"${helpers[@]}"})" || return 1
  [[ -z "$changed" ]]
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
