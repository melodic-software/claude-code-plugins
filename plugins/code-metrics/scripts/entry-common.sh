# shellcheck shell=bash
# shellcheck disable=SC2154 # outside-limit: the script that sources this file sets PY and CM_PYTHON_MISSING through python-resolve.sh

CM_ENTRY_LIB_DIR="$(cd "${BASH_SOURCE[0]%/*}" && pwd)"

cm_usage_banner() {
  printf '%s\n' "$2" >&2
}

# shellcheck disable=SC2034 # outside-limit: only the scripts that source this file read JSON, CM_REPO and ARGS
cm_entry_args() {
  local usage_flag="$1" usage="$2"
  shift 2
  JSON=0
  CM_REPO=""
  ARGS=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --json)
        JSON=1
        shift
        ;;
      --repo)
        if [[ $# -lt 2 || -z "$2" ]]; then
          echo "--repo needs a directory path" >&2
          exit 2
        fi
        CM_REPO="$2"
        shift 2
        ;;
      --user-file)
        cm_set_user_file "$@" || exit 2
        shift 2
        ;;
      --help | -h)
        cm_usage_banner "$usage_flag" "$usage"
        exit 0
        ;;
      *)
        ARGS+=("$1")
        shift
        ;;
    esac
  done
}

cm_abs_path() {
  local p="$1"
  [[ -n "$p" ]] || return 0
  if [[ "$p" == /* || "$p" == [A-Za-z]:/* || "$p" == [A-Za-z]:\\* ]]; then
    printf '%s\n' "$p"
  else
    printf '%s/%s\n' "$PWD" "$p"
  fi
}

cm_abs_forwarded_args() {
  CM_NORMALIZED_ARGS=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --)
        CM_NORMALIZED_ARGS+=("$@")
        break
        ;;
      --scope-file | --ladder | --config | --scope-json | --scope-list)
        if [[ $# -ge 2 ]]; then
          CM_NORMALIZED_ARGS+=("$1" "$(cm_abs_path "$2")")
          shift 2
          continue
        fi
        ;;
      *) ;;
    esac
    CM_NORMALIZED_ARGS+=("$1")
    shift
  done
}

# shellcheck disable=SC2034 # outside-limit: only the scripts that source this file read CM_REPO
cm_repo_from_paths() {
  local value_opts=" $1 " work="$2" top="" here dir previous="" found i entry scope_at=-1
  shift 2
  CM_NORMALIZED_ARGS=("$@")
  local -a path_at=() candidates=() entries=()
  local after_dashes=0
  for ((i = 0; i < ${#CM_NORMALIZED_ARGS[@]}; i++)); do
    local arg="${CM_NORMALIZED_ARGS[i]}"
    if [[ "$after_dashes" -eq 0 && "$arg" == "--" ]]; then
      after_dashes=1
    elif [[ "$after_dashes" -eq 0 && "$value_opts" == *" $arg "* ]]; then
      [[ "$arg" != --scope-file ]] || scope_at=$((i + 1))
      i=$((i + 1))
    elif [[ "$after_dashes" -eq 1 || "$arg" != -* ]]; then
      path_at+=("$i")
      candidates+=("${CM_NORMALIZED_ARGS[i]}")
    fi
  done
  if [[ "$scope_at" -ge 0 ]]; then
    [[ -f "${CM_NORMALIZED_ARGS[scope_at]-}" ]] || return 0
    while IFS= read -r entry; do
      entry="${entry%$'\r'}"
      [[ -n "$entry" ]] && entries+=("$entry")
    done <"${CM_NORMALIZED_ARGS[scope_at]}"
    candidates+=(${entries[@]+"${entries[@]}"})
  fi
  [[ ${#candidates[@]} -gt 0 ]] || return 0
  for entry in "${candidates[@]}"; do
    dir="$entry"
    [[ -d "$dir" ]] || dir="$(dirname -- "$dir")"
    [[ -z "$top" || "$dir" != "$previous" ]] || continue
    previous="$dir"
    found="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" || return 0
    found="${found%$'\r'}"
    [[ -n "$found" && (-z "$top" || "$found" == "$top") ]] || return 0
    top="$found"
  done
  here="$(git rev-parse --show-toplevel 2>/dev/null || true)"
  [[ "${here%$'\r'}" != "$top" ]] || return 0
  for i in ${path_at[@]+"${path_at[@]}"}; do
    CM_NORMALIZED_ARGS[i]="$(cm_abs_path "${CM_NORMALIZED_ARGS[i]}")"
  done
  if [[ "$scope_at" -ge 0 ]]; then
    for entry in ${entries[@]+"${entries[@]}"}; do cm_abs_path "$entry"; done >"$work/scope-abs.txt" || return 0
    CM_NORMALIZED_ARGS[scope_at]="$work/scope-abs.txt"
  fi
  CM_REPO="$top"
}

cm_enter_repo() {
  local target="$1"
  [[ -n "$target" ]] || return 0
  if [[ ! -d "$target" ]]; then
    echo "--repo directory does not exist: $target" >&2
    exit 2
  fi
  if [[ -n "${CODE_METRICS_USER_FILE:-}" ]]; then
    CODE_METRICS_USER_FILE="$(cm_abs_path "$CODE_METRICS_USER_FILE")"
    export CODE_METRICS_USER_FILE
  fi
  cd "$target" || exit 2
}

cm_default_branch() {
  local ref
  if ref="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)"; then
    printf '%s\n' "$ref"
    return 0
  fi
  for ref in origin/main origin/master main master; do # portability-ok: probed only after the origin/HEAD symbolic-ref read above finds nothing; --base overrides
    if git rev-parse --verify --quiet "$ref" >/dev/null; then
      printf '%s\n' "$ref"
      return 0
    fi
  done
}

cm_set_user_file() {
  if [[ $# -lt 2 ]]; then
    echo "$1 needs a value: the config_file option's value" >&2
    return 2
  fi
  export CODE_METRICS_USER_FILE="$2"
}

cm_require_python() {
  if ! cm_resolve_python; then
    echo "$1: $CM_PYTHON_MISSING" >&2
    exit 2
  fi
}

# shellcheck disable=SC2034 # outside-limit: only the scripts that source this file read CM_CONFIG and CM_PASS_ARGS
cm_split_config() {
  CM_CONFIG=""
  CM_PASS_ARGS=()
  while [[ $# -gt 0 ]]; do
    if [[ "$1" == "--config" && $# -gt 1 ]]; then
      CM_CONFIG="$2"
      shift 2
      continue
    fi
    CM_PASS_ARGS+=("$1")
    shift
  done
}

cm_resolve_config() {
  local org_records rc=0
  org_records="$(bash "$CM_ENTRY_LIB_DIR/../reference/ecosystem-org-record.sh" --folder 2>/dev/null)" || rc=$?
  ((rc == 0 || rc == 3)) || bash "$CM_ENTRY_LIB_DIR/../reference/ecosystem-org-record.sh" --folder >/dev/null || :
  "${PY[@]}" "$CM_ENTRY_LIB_DIR/resolve-config.py" \
    --ladder "${2:-$CM_ENTRY_LIB_DIR/collector-ladder.tsv}" \
    --home "${CODE_METRICS_HOME:-${HOME:-/}}" \
    --org-records "$org_records" \
    --user-file "${CODE_METRICS_USER_FILE:-}" >"$1"
}

cm_anchor_document() {
  local document="$1" kind="directory" root top anchored
  root="$(pwd -W 2>/dev/null || pwd -P)"
  if top="$(git rev-parse --show-toplevel 2>/dev/null)" && top="${top%$'\r'}" && [[ -n "$top" ]]; then
    kind="repository"
    root="$top"
  fi
  anchored="$(mktemp)"
  if ! "${PY[@]}" "$CM_ENTRY_LIB_DIR/report.py" anchor --root "$root" --kind "$kind" <"$document" >"$anchored"; then
    rm -f "$anchored"
    return 2
  fi
  mv "$anchored" "$document"
}

cm_emit_document() {
  local skill="$1" json="$2" document="$3" persisted
  shift 3
  if [[ "$json" -eq 1 ]]; then
    cat "$document"
    return 0
  fi
  local render_args=("$@")
  # shellcheck source=persist-report.sh
  source "$CM_ENTRY_LIB_DIR/persist-report.sh"
  if persisted="$(cm_persist_report "$skill" "$document")"; then
    render_args+=(--document "$persisted")
  fi
  "${PY[@]}" "$CM_ENTRY_LIB_DIR/report.py" render "${render_args[@]}" <"$document"
}
