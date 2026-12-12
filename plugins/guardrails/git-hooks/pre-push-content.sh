#!/bin/sh
# shellcheck shell=bash
case "$0" in
*/*) here="${0%/*}" ;;
*) here=. ;;
esac
lib="$here/check-lib.sh"
# shellcheck disable=SC2292 # still POSIX sh: no [[ ]]
[ -f "$lib" ] || lib="$here/../lib/git-hooks/check-lib.sh"
# shellcheck source=../lib/git-hooks/check-lib.sh
. "$lib" || exit 1
set -uo pipefail

declined="$(git config --type=bool --get checks.guardrails.pre-push-content.declined 2>/dev/null)"
[[ $? -eq 1 ]] && declined="$(git config --type=bool --get checks.git-hooks.declined 2>/dev/null)"
[[ "$declined" == true ]] && exit 0

# shellcheck source=content-scan.sh
. "$here/content-scan.sh" || exit 1

checks_init pre-push "$@" || exit 0
content_scan_init
blocking="$CHECKS_TMP/blocking"
: >"$blocking"

if [[ "$CHECKS_MODE" == worktree ]]; then
  checks_changed_lines
  checks_changed_lines --skip-reindent "$CHECKS_TMP/path-ranges"
  content_scan "$blocking"
  content_report "$blocking" 'the change (use a placeholder, an environment variable or a portable path)'
fi

commit_ranges() {
  local c=$1 p r first="" k=0
  local -a ids=() parents=()
  read -r -a ids < <(git rev-list --parents -n 1 "$c" -- 2>/dev/null)
  ((${#ids[@]} > 1)) && parents=("${ids[@]:1}")
  ((${#parents[@]})) || parents=("$CHECKS_EMPTY_TREE")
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

remote="${CHECKS_ARGS%% *}"
[[ -n "$remote" ]] || remote=origin
mv "$CHECKS_TMP/push-ranges" "$CHECKS_TMP/all-ranges"
seen=" "
run=()
scan_run() {
  ((${#run[@]})) || return 0
  content_scan_commits "$CHECKS_TMP/commit-findings" "${run[@]}"
  cat "$CHECKS_TMP/commit-findings" >>"$blocking"
  run=()
}
while read -r base tip <&3; do
  git rev-list --reverse --parents "$tip" --not "$base" --remotes="$remote" -- >"$CHECKS_TMP/commits" 2>/dev/null
  rc=$?
  if ((rc != 0)); then
    checks_tool_failed git "$rc" "listing the commits pushed to $tip"
    continue
  fi
  while read -r c _ merged <&4; do
    [[ "$seen" != *" $c "* ]] || continue
    seen+="$c "
    if [[ -z "$merged" ]]; then
      run+=("$c")
      ((${#run[@]} < 100)) || scan_run
      continue
    fi
    scan_run
    commit_ranges "$c"
    scan_commit="$c"
    content_scan "$CHECKS_TMP/commit-findings"
    scan_commit=""
    while IFS= read -r finding; do
      printf '%s (commit %s)\n' "$finding" "${c:0:12}"
    done <"$CHECKS_TMP/commit-findings" >>"$blocking"
  done 4<"$CHECKS_TMP/commits"
done 3<"$CHECKS_TMP/all-ranges"
scan_run

content_report "$blocking" 'the commits that add them (use a placeholder, an environment variable or a portable path, and rewrite each named commit: a later commit that deletes the text still publishes it)'
