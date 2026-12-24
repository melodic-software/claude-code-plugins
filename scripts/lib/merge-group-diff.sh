# shellcheck shell=bash

MG_DIFF_ACTIVE=0
MG_DIFF_EVENT=""
MG_DIFF_FILES=()
MG_DIFF_MATCHED=1
MG_DIFF_GLOBAL_WORKFLOW_RE='^(\.github/workflows/pr-require-checks\.yml|\.github/actions/pr-require-checks/lint-repo/action\.yml|\.github/requirements-(ci|pyright)\.txt|\.(node|python)-version|(scripts/ci-deps/)?package-lock\.json|scripts/lib/(hygiene-runner|merge-group-diff)\.sh)'
declare -A MG_DIFF_PULL_REQUEST_GATE_SECONDS=(
  ["test-plan-corpus"]=88
  ["selector-live"]=72
  ["vocabulary"]=40
  ["contract-clause-coverage"]=13
  ["eval-upload-scan"]=12
  ["convention-yaml-schema"]=8
  ["no-magic-ids"]=3
  ["purged-em-dashes"]=3
)

mg_diff::load() {
  MG_DIFF_ACTIVE=0
  MG_DIFF_FILES=()
  MG_DIFF_EVENT="${GITHUB_EVENT_NAME:-}"
  case "$MG_DIFF_EVENT" in
    merge_group | pull_request) ;;
    *) return 0 ;;
  esac
  [[ -n "${DIFF_BASE:-}" ]] || return 0
  mapfile -d '' -t MG_DIFF_FILES < <(git diff -z --name-only --no-renames "$DIFF_BASE...HEAD" 2>/dev/null)
  if wait "$!"; then
    MG_DIFF_ACTIVE=1
  fi
  return 0
}

mg_diff::helper_files() {
  local -a queue=("$@")
  local i name seen=" "
  for ((i = 0; i < ${#queue[@]}; i++)); do
    [[ -f "${queue[i]}" ]] || continue
    while IFS= read -r name; do
      [[ "$seen" != *" $name "* ]] || continue
      seen+="$name "
      queue+=("scripts/lib/$name")
      printf 'scripts/lib/%s\n' "$name"
    done < <(grep -oE '[[:alnum:]_.-]+\.(awk|cjs|jq|js|mjs|py|sh)' "${queue[i]}")
  done
}

mg_diff::check_gate() {
  local gate="$1" pattern="${MG_DIFF_GLOBAL_WORKFLOW_RE}|$2"
  shift 2
  if [[ "${MG_DIFF_ACTIVE:-0}" -ne 1 ]] ||
    [[ "$MG_DIFF_EVENT" == pull_request && -z "${MG_DIFF_PULL_REQUEST_GATE_SECONDS[$gate]:-}" ]]; then
    MG_DIFF_MATCHED=1
    return 0
  fi
  if grep -zqE -- "$pattern" < <(printf '%s\0' "${MG_DIFF_FILES[@]}") ||
    grep -zqxFf <(mg_diff::helper_files "$@") < <(printf '%s\0' "${MG_DIFF_FILES[@]}"); then
    MG_DIFF_MATCHED=1
  else
    MG_DIFF_MATCHED=0
  fi
  return 0
}

mg_diff::run_gate() {
  local gate="$1" inputs="$2" pattern="$3"
  shift 3
  mg_diff::check_gate "$gate" "$pattern" "$@"
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No $inputs changed since $DIFF_BASE; skipping $gate on $MG_DIFF_EVENT."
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

mg_diff::run_if_changed() {
  local notice="$1"
  local -a paths=()
  shift
  while [[ "$1" != -- ]]; do
    paths+=("$1")
    shift
  done
  shift
  if mg_diff::unchanged_since_base "${paths[@]}"; then
    echo "::notice::$notice"
    return 0
  fi
  "$@"
}

mg_diff::changed_plugins() {
  local path
  for path in "${MG_DIFF_FILES[@]}"; do
    if [[ "$path" =~ ^plugins/[^/]+/ ]]; then printf '%s\n' "${BASH_REMATCH[0]}"; fi
  done | LC_ALL=C sort -u
}

mg_diff::existing_changed_files() {
  local path
  for path in "${MG_DIFF_FILES[@]}"; do
    if [[ -f "$path" ]]; then printf '%s\0' "$path"; fi
  done
}
