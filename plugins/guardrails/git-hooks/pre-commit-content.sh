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

checks_init pre-commit "$@" || exit 0
content_scan_init
while read -r head; do
  [[ -z "$head" ]] || other_parents+=("$head")
done <<<"${CHECKS_MERGE_HEADS:-}"
content_scan "$CHECKS_TMP/blocking"
content_report "$CHECKS_TMP/blocking" 'the change (use a placeholder, an environment variable or a portable path)'
