#!/usr/bin/env bash
# test-scope: lib/end-of-turn-seen.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE CLAUDE_PLUGIN_DATA
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

command -v git >/dev/null 2>&1 || {
  echo "SKIP: git not on PATH -- end-of-turn-seen tests skipped"
  exit 0
}
# shellcheck source=end-of-turn-seen.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/end-of-turn-seen.sh"

T="$(mktemp -d)"
trap 'rm -rf "${T:?}"' EXIT
git init -q "$T/repo"

PASS=0
FAIL=0
expect() {
  if [[ "$2" == "$3" ]]; then
    echo "ok: $1"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $1: want [$2] got [$3]" >&2
    FAIL=$((FAIL + 1))
  fi
}
seen() { (cd "$T/repo" && eot_seen_before p "$1" "$2") && echo seen || echo new; }

expect "without CLAUDE_PLUGIN_DATA the first report is new" new "$(seen '{"session_id":"a/../b"}' x)"
expect "the same report in that session is seen" seen "$(seen '{"session_id":"a/../b"}' x)"
expect "the record sits in the git dir, the session id made a file name" "p.a_.._b" \
  "$(cd "$T/repo/.git/end-of-turn-seen" && ls)"
expect "outside a repository with no data dir the report stays new" new \
  "$( (cd "$T" && eot_seen_before p '{"session_id":"a"}' x) && echo seen || echo new)"
expect "outside a repository, repeating it still reports" new \
  "$( (cd "$T" && eot_seen_before p '{"session_id":"a"}' x) && echo seen || echo new)"

S='{"session_id":"c"}'
record() { [[ -f "$T/repo/.git/end-of-turn-seen/p.c" ]] && echo kept || echo gone; }
seen "$S" x >/dev/null
(cd "$T/repo" && eot_clear p "$S")
expect "eot_clear in the git dir deletes the record" gone "$(record)"
expect "after a clear the same report is new again" new "$(seen "$S" x)"
(cd "$T/repo" && eot_clear p "$S" 'NOTICE: pwsh missing, so this check did not run. Install: x')
expect "a pass that only skipped a missing tool leaves the record" kept "$(record)"
(cd "$T/repo" && eot_clear p "$S" 'SKIPPED: pwsh (missing)')
expect "a pass the skip list skipped leaves the record" kept "$(record)"
touch -t 202001010000 "$T/repo/.git/end-of-turn-seen/p.c"
seen "$S" x >/dev/null
expect "a repeat match refreshes the record, so the 7-day cleanup keeps a live record" "" \
  "$(find "$T/repo/.git/end-of-turn-seen" -name p.c -mtime +7)"
before="$(<"$T/repo/.git/end-of-turn-seen/p.c")"
EOT_FILE="$T/repo/.git/end-of-turn-seen/p.c" eot_refresh
expect "a refresh leaves the record's content unchanged" "$before" "$(<"$T/repo/.git/end-of-turn-seen/p.c")"
rm -f "$T/repo/.git/end-of-turn-seen/p.gone"
EOT_FILE="$T/repo/.git/end-of-turn-seen/p.gone" eot_refresh
expect "a refresh after a clean run deleted the record leaves it absent" absent \
  "$([[ -e "$T/repo/.git/end-of-turn-seen/p.gone" ]] && echo present || echo absent)"
expect "outside a repository with no data dir eot_clear is a no-op that succeeds" 0 \
  "$(
    (cd "$T" && eot_clear p "$S")
    echo $?
  )"
expect "eot_clear with no record succeeds and creates nothing" "0|no" \
  "$(
    (cd "$T/repo" && eot_clear p '{"session_id":"none"}')
    echo "$?|$([[ -e "$T/repo/.git/end-of-turn-seen/p.none" ]] && echo yes || echo no)"
  )"

echo "end-of-turn-seen: $PASS passed, $FAIL failed"
((FAIL == 0))
