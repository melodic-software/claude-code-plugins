# GENERATED from lib/git-hooks/missing-tool.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=sh

checks_is_agent() {
  [ "${CLAUDECODE:-}" = 1 ] || [ -n "${AI_AGENT:-}" ]
}

checks_skip_listed() {
  [ -z "${CHECKS_UNSKIPPABLE:-}" ] || return 1
  case ",$(git config --get checks.skipmissing 2>/dev/null | tr -d '[:space:]')," in
    *",$1,"*) return 0 ;;
    *) return 1 ;;
  esac
}

checks_git_verb() {
  case "${CHECKS_EVENT:-}" in
    pre-push) printf 'push' ;;
    *) printf 'commit' ;;
  esac
}

checks_missing_tool() {
  if checks_skip_listed "$1"; then
    printf 'SKIPPED: %s (missing)\n' "$1" >&2
    exit 0
  fi
  if checks_is_agent; then
    printf 'FAIL: %s missing. Install: %s\n' "$1" "$2" >&2
    printf 'Not run: %s. Not a fix: bypassing the hook.\n' "${3:-this check}" >&2
    [ -n "${CHECKS_UNSKIPPABLE:-}" ] ||
      printf 'To skip only while %s is missing: git -c checks.skipmissing=%s %s ...\n' "$1" "$1" "$(checks_git_verb)" >&2
    exit 1
  fi
  printf 'NOTICE: %s missing, so %s did not run. Install: %s\n' "$1" "${3:-this check}" "$2" >&2
  exit 0
}

checks_require_tool() {
  command -v "$1" >/dev/null 2>&1 || checks_missing_tool "$@"
}
