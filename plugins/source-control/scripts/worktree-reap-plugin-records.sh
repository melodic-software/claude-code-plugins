#!/usr/bin/env bash
set -uo pipefail

scripts="${WORKTREE_REAP_SCRIPTS:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
installed="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/installed_plugins.json"

canonical() {
  local path="$1" parent
  if [[ "$path" == [A-Za-z]:[/\\]* ]] && command -v cygpath >/dev/null 2>&1; then
    path="$(cygpath -u -- "$path")"
  fi
  if (cd -P -- "$path" 2>/dev/null && pwd); then
    return
  fi
  parent="$(cd -P -- "${path%/*}" 2>/dev/null && pwd)" || parent="${path%/*}"
  printf '%s/%s\n' "$parent" "${path##*/}"
}

count_records() {
  local want listed count scope path
  want="$(canonical "$1")"
  project=0 local_scope=0
  listed="$(bash "$scripts/reap-stale-plugin-records.sh" --list-paths --installed "$installed" |
    tr -d '\r' | sort | uniq -c)" || return 1
  while read -r count scope path; do
    [[ -n "$path" ]] || continue
    [[ "$(canonical "$path")" == "$want" ]] || continue
    if [[ "$scope" == local ]]; then
      local_scope=$((local_scope + count))
    else
      project=$((project + count))
    fi
  done <<<"$listed"
}

case "${1:-}" in
  check)
    count_records "$2" || exit 3
    if ((local_scope)); then
      printf 'local-plugin-records\t%s local-scope plugin record(s); run claude plugin uninstall <id> -s local --keep-data inside it first\n' "$local_scope"
      exit 1
    fi
    ((project == 0)) || printf 'leaves %s project-scope plugin record(s)\n' "$project"
    ;;
  removed)
    count_records "$2" || exit 1
    ((project)) || exit 0
    if [[ "$3" == husk ]]; then
      printf 'leaves %s project-scope plugin record(s): a husk remains\n' "$project"
      exit 0
    fi
    if out="$(bash "$scripts/reap-orphaned-plugin-records.sh" --remove-on-failure "$2" 2>&1)" &&
      ! grep -q 'nothing to reap' <<<"$out"; then
      printf 'reaped its %s project-scope plugin record(s)\n' "$project"
      exit 0
    fi
    why="$(grep -m 1 '^error: \[' <<<"$out")" || why=""
    if [[ -z "$why" ]] && grep -q 'nothing to reap' <<<"$out"; then
      why="the helper matched no record to the recreated path's spelling"
    fi
    [[ -n "$why" ]] || why="$(tail -n 1 <<<"$out")"
    printf 'leaves %s project-scope plugin record(s): %s\n' "$project" "${why:-the helper gave no reason}"
    ;;
  finish)
    shift
    exec bash "$scripts/reap-stale-plugin-records.sh" --installed "$installed" "$@"
    ;;
  *)
    printf 'usage: %s check <worktree> | removed <worktree> <removed|husk> | finish [--dry-run] <root>...\n' "${0##*/}" >&2
    exit 2
    ;;
esac
