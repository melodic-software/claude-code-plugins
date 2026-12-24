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

configured_remote() {
  local remotes remote url
  remotes="$(git remote 2>/dev/null)"
  while IFS= read -r remote; do
    if [[ "$remote" == "$1" ]]; then
      printf '%s' "$remote"
      return 0
    fi
  done <<<"$remotes"
  while IFS= read -r remote; do
    while IFS= read -r url; do
      if [[ -n "$url" && ("$url" == "$1" || "$url" == "${2:-}") ]]; then
        printf '%s' "$remote"
        return 0
      fi
    done < <(
      git remote get-url --all "$remote" 2>/dev/null
      git remote get-url --push --all "$remote" 2>/dev/null
    )
  done <<<"$remotes"
}

scan_remote() {
  local remote
  while IFS= read -r remote; do
    if [[ -n "$(checks_remote_head "$remote")" ]]; then
      printf '%s' "$remote"
      return 0
    fi
  done < <(printf '%s\norigin\n%s\n' "$(configured_remote "$@")" "$(git remote 2>/dev/null)" | awk 'NF && !seen[$0]++')
  printf 'origin'
}

if [[ -n "${1:-}" && "$1" != --worktree ]]; then
  pushed_to="$1"
  shift
  set -- "$(scan_remote "$pushed_to" "$@")" "$@"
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
  while read -r -a ids <&4; do
    c="${ids[0]}"
    [[ "$seen" != *" $c "* ]] || continue
    seen+="$c "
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
  done 4<"$CHECKS_TMP/commits"
done 3<"$CHECKS_TMP/all-ranges"
scan_run

content_report "$blocking" 'the commits that add them (use a placeholder, an environment variable or a portable path, and rewrite each named commit: a later commit that deletes the text still publishes it)'
