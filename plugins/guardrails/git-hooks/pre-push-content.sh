#!/bin/sh
# shellcheck shell=bash
case "$0" in
  */*) here="${0%/*}" ;;
  *) here=. ;;
esac
# shellcheck disable=SC2292 # outside-limit: POSIX sh reads this line before bash runs it, so no [[ ]]
for lib in "$here/check-lib.sh" "$here/../lib/check-lib.sh" "$here/../lib/git-hooks/check-lib.sh"; do
  [ ! -f "$lib" ] || break
done
# shellcheck source=../lib/check-lib.sh
. "$lib" || exit 1
set -uo pipefail

# shellcheck source=content-scan.sh
. "$here/content-scan.sh" || exit 1

require_scan_program "$here/push-destination.sh" || exit 1
# shellcheck source=push-destination.sh
. "$here/push-destination.sh" || exit 1

if [[ -n "${1:-}" && "$1" != --worktree ]]; then
  find_push_destination "$1" "${2:-}"
  CHECKS_PUSH_HEAD=""
  [[ -z "$destination_name" ]] || CHECKS_PUSH_HEAD="$(checks_remote_head "$destination_name")"
fi
checks_init pre-push "$@" || exit 0
content_scan_init
blocking="$CHECKS_TMP/blocking"
: >"$blocking"

if [[ "$CHECKS_MODE" == worktree ]]; then
  content_scan "$blocking"
  content_report "$blocking" 'the change (use a placeholder, an environment variable or a portable path)'
fi

commit_ranges() {
  local c=$1 p r first="" k=0
  local -a parents=("${@:2}")
  for p in "${parents[@]}"; do
    printf '%s %s\n' "$p" "$c" >"$CHECKS_TMP/push-ranges"
    : >"$CHECKS_TMP/ranges"
    : >"$CHECKS_TMP/path-ranges"
    checks_added_ranges "$CHECKS_TMP/ranges" ACMRT
    checks_added_ranges --skip-reindent "$CHECKS_TMP/path-ranges" ACMRT
    if ((k++ == 0)); then
      first="$p"
      mv "$CHECKS_TMP/ranges" "$CHECKS_TMP/ranges.all"
      mv "$CHECKS_TMP/path-ranges" "$CHECKS_TMP/path-ranges.all"
      continue
    fi
    for r in ranges path-ranges; do
      checks_intersect_ranges "$CHECKS_TMP/$r" "$CHECKS_TMP/$r.all" >"$CHECKS_TMP/$r.both" ||
        checks_tool_failed awk "$?" 'listing the lines the merge adds'
      mv "$CHECKS_TMP/$r.both" "$CHECKS_TMP/$r.all"
    done
  done
  mv "$CHECKS_TMP/ranges.all" "$CHECKS_TMP/ranges"
  mv "$CHECKS_TMP/path-ranges.all" "$CHECKS_TMP/path-ranges"
  printf '%s %s\n' "$first" "$c" >"$CHECKS_TMP/push-ranges"
  other_parents=("${parents[@]:1}")
}

rev_list_options=(--parents)
if [[ -n "$destination" && -z "$CHECKS_PUSH_HEAD" ]]; then
  list_destination_commits
else
  rev_list_options+=(--not "--remotes=${destination_name:-origin}")
fi
mv "$CHECKS_TMP/push-ranges" "$CHECKS_TMP/all-ranges"
seen=" "
run=()
scan_run() {
  ((${#run[@]})) || return 0
  content_scan_commits "$CHECKS_TMP/commit-findings" "${run[@]}"
  cat "$CHECKS_TMP/commit-findings" >>"$blocking"
  run=()
}
GITLEAKS_COMMITS_PER_SECOND=50
FALLBACK_COMMITS_PER_SECOND=13
LONG_SCAN_SECONDS=10
announce_long_scan() {
  local count=$1 rate=$FALLBACK_COMMITS_PER_SECOND
  ((gl_available == 0)) || rate=$GITLEAKS_COMMITS_PER_SECOND
  ((count > rate * LONG_SCAN_SECONDS)) || return 0
  printf 'guardrails: scanning %s commits for secrets and machine-specific paths before this push; expect about %s s. Let it finish.\n' \
    "$count" "$((count / rate))" >&2
}
pushed="$CHECKS_TMP/pushed"
: >"$pushed"
pushed_count=0
while read -r base tip <&3; do
  list_new_commits "$tip"$'\n'"^$base" "${rev_list_options[@]}" >"$CHECKS_TMP/commits"
  rc=$?
  if ((rc != 0)); then
    checks_tool_failed git "$rc" "listing the commits pushed to $tip"
    continue
  fi
  while IFS= read -r ids; do
    c="${ids%% *}"
    [[ "$seen" != *" $c "* ]] || continue
    seen+="$c "
    pushed_count=$((pushed_count + 1))
    printf '%s\n' "$ids"
  done <"$CHECKS_TMP/commits" >>"$pushed"
done 3<"$CHECKS_TMP/all-ranges"
announce_long_scan "$pushed_count"
while read -r -a ids <&4; do
  c="${ids[0]}"
  if ((${#ids[@]} < 3)); then
    run+=("$c")
    ((${#run[@]} < 100)) || scan_run
    continue
  fi
  scan_run
  commit_ranges "${ids[@]}"
  scan_commit="$c"
  content_scan "$CHECKS_TMP/commit-findings"
  scan_commit=""
  while IFS= read -r finding; do
    printf '%s (commit %s)\n' "$finding" "${c:0:12}"
  done <"$CHECKS_TMP/commit-findings" >>"$blocking"
done 4<"$pushed"
scan_run

[[ ! -s "$blocking" ]] || destination_notice
content_report "$blocking" 'the commits that add them (use a placeholder, an environment variable or a portable path, and rewrite each named commit: a later commit that deletes the text still publishes it)'
