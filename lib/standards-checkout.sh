# shellcheck shell=sh
find_standards_checkout() {
  sc_raw_repo="${2##*/}"
  STANDARDS_REPOSITORY="$(printf '%s' "$2" | tr '[:upper:]' '[:lower:]')"
  STANDARDS_PROBLEM=""
  sc_name="$STANDARDS_REPOSITORY"
  if [ -n "${STANDARDS_DIR:-}" ]; then
    STANDARDS_CHECKOUT="$STANDARDS_DIR"
    checkout_origin_url
    if [ -n "$sc_url" ] && ! url_matches_standards "$sc_url"; then
      find_lefthook_checkout "$1" "$3" || return $?
    elif [ ! -f "$STANDARDS_CHECKOUT/$3" ]; then
      standards_problem "STANDARDS_DIR holds no $3" "set it to a checkout of $STANDARDS_REPOSITORY, or unset it"
      return 2
    elif [ -z "$sc_url" ]; then
      sc_rc=0
      find_lefthook_checkout "$1" "$3" || sc_rc=$?
      if [ "$sc_rc" -eq 2 ]; then
        return 2
      elif [ "$sc_rc" -ne 0 ]; then
        STANDARDS_CHECKOUT="$STANDARDS_DIR"
        STANDARDS_PROBLEM=""
      fi
    fi
  else
    find_lefthook_checkout "$1" "$3" || return $?
  fi
  [ -n "$STANDARDS_PROBLEM" ] || require_tracked_in_checkout "$3" || return 2
  [ -z "$STANDARDS_PROBLEM" ]
}

require_tracked_in_checkout() {
  if ! sc_tracked="$(git_in_checkout ls-files --full-name -- "$1")"; then
    standards_problem "git cannot read the checkout of $STANDARDS_REPOSITORY" "run git -C $STANDARDS_CHECKOUT status and correct what it reports; if it finds no repository, replace that folder with a checkout"
  elif [ "$sc_tracked" = "$1" ]; then
    return 0
  elif [ -n "$(git_in_checkout rev-parse --show-prefix)" ]; then
    standards_problem "that folder is part of another git repository" "set STANDARDS_DIR to a checkout of $STANDARDS_REPOSITORY, or unset it"
  else
    standards_problem "git does not track $1 there" "delete that file, then update the checkout of $STANDARDS_REPOSITORY"
  fi
  return 1
}

git_in_checkout() (
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
  git -c core.fsmonitor=false -c core.hooksPath=/dev/null -C "$STANDARDS_CHECKOUT" "$@" 2>/dev/null
)

find_lefthook_checkout() {
  sc_common="$(
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
    git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null | tr -d '\r'
  )"
  sc_remotes="${sc_common:-$1/.git}/info/lefthook-remotes"
  STANDARDS_CHECKOUT="$sc_remotes/${sc_raw_repo}-main"
  if [ ! -d "$STANDARDS_CHECKOUT" ] && [ "$sc_raw_repo" != "${sc_name##*/}" ] && [ -d "$sc_remotes/${sc_name##*/}-main" ]; then
    STANDARDS_CHECKOUT="$sc_remotes/${sc_name##*/}-main"
  fi
  if [ ! -d "$STANDARDS_CHECKOUT" ]; then
    standards_problem "this clone has no checkout of $STANDARDS_REPOSITORY" \
      "list it with \`ref: main\` under \`remotes\` in lefthook.yml and run \`lefthook install\`"
    return 1
  elif ! is_standards_checkout; then
    standards_problem "the folder for $STANDARDS_REPOSITORY holds another repository" \
      "delete that folder, list only $STANDARDS_REPOSITORY under \`remotes\` in lefthook.yml and run \`lefthook install\`"
    return 1
  elif [ ! -f "$STANDARDS_CHECKOUT/$2" ]; then
    standards_problem "the checkout of $STANDARDS_REPOSITORY holds no $2" \
      "run \`lefthook install\` to update it, or add the file to $STANDARDS_REPOSITORY"
    return 2
  fi
  return 0
}

checkout_declared_repository() {
  sc_declared=""
  sc_auto="$STANDARDS_CHECKOUT/automation.json"
  if [ -f "$sc_auto" ] && [ ! -L "$sc_auto" ]; then
    sc_auto_rc=1
    if command -v automation_conventions_get_line >/dev/null 2>&1; then
      sc_declared="$(automation_conventions_get_line "$sc_auto" "conventions.standardsRepository" 2>/dev/null)" && sc_auto_rc=0 || sc_auto_rc=$?
    elif command -v jq >/dev/null 2>&1; then
      sc_declared="$(jq -er '.conventions.standardsRepository | select(type == "string" or . == false) | tostring' "$sc_auto" 2>/dev/null)" && sc_auto_rc=0 || sc_auto_rc=$?
    fi
    if [ "$sc_auto_rc" -eq 0 ]; then
      sc_declared="$(printf '%s' "$sc_declared" | tr -d '\r' | tr '[:upper:]' '[:lower:]')"
      case "$sc_declared" in
        none | false | "") sc_declared="" ;;
        *) ;;
      esac
      return 0
    fi
  fi
  sc_yaml="$STANDARDS_CHECKOUT/docs/conventions/source-control.yaml"
  if [ -f "$sc_yaml" ] && [ ! -L "$sc_yaml" ]; then
    sc_declared="$(
      awk '
        {
          line = $0
          sub(/\r$/, "", line)
          if (NR == 1) sub(/^\xef\xbb\xbf/, "", line)
          if (line ~ /^["\047]?standards_repository["\047]?[[:space:]]*:[[:space:]]*["\047]?[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+["\047]?([[:space:]]+#.*|[[:space:]]*)$/) {
            sub(/^["\047]?standards_repository["\047]?[[:space:]]*:[[:space:]]*["\047]?/, "", line)
            sub(/["\047]?([[:space:]]+#.*|[[:space:]]*)$/, "", line)
            print tolower(line)
            exit
          }
        }
      ' "$sc_yaml" 2>/dev/null
    )"
  fi
}

checkout_origin_url() {
  sc_url=""
  if [ -f "$STANDARDS_CHECKOUT/.git/config" ]; then
    sc_url="$(git config --file "$STANDARDS_CHECKOUT/.git/config" --get remote.origin.url 2>/dev/null | tr -d '\r' | tr '[:upper:]' '[:lower:]')"
  elif [ -f "$STANDARDS_CHECKOUT/.git" ]; then
    sc_url="$(git_in_checkout config --get remote.origin.url | tr -d '\r' | tr '[:upper:]' '[:lower:]')"
  fi
  if [ -z "$sc_url" ]; then
    checkout_declared_repository
    case "$sc_declared" in
      */*) sc_url="/$sc_declared" ;;
      *) ;;
    esac
  fi
  sc_url="${sc_url%/}"
}

url_matches_standards() {
  case "${1%.git}" in
    *[/:]"$sc_name") return 0 ;;
    *) return 1 ;;
  esac
}

is_standards_checkout() {
  checkout_origin_url
  url_matches_standards "$sc_url"
}

standards_problem() {
  STANDARDS_PROBLEM="$1. Fix: $2. Not a fix: removing standards_repository or copying the file here. Looked in $STANDARDS_CHECKOUT"
}
