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
at() { EOT_START="$1"; }
record() { [[ -f "$T/repo/.git/end-of-turn-seen/p.c" ]] && echo kept || echo gone; }
at 100
seen "$S" x >/dev/null
at 200
(cd "$T/repo" && eot_clear p "$S")
expect "eot_clear in the git dir deletes the record a run started earlier wrote" gone "$(record)"
expect "after a clear the same report is new again" new "$(at 300 && seen "$S" x)"
(cd "$T/repo" && at 250 && eot_clear p "$S")
expect "a clean run that started before the record's run leaves the record" kept "$(record)"
expect "a finding run that started before the record's run does not report over it" seen \
  "$(at 250 && seen "$S" y)"
(cd "$T/repo" && at 260 && eot_clear p "$S" 'NOTICE: pwsh missing, so this check did not run. Install: x')
expect "a pass that only skipped a missing tool leaves the record" kept "$(record)"
expect "outside a repository with no data dir eot_clear is a no-op that succeeds" 0 \
  "$(
    (cd "$T" && eot_clear p "$S")
    echo $?
  )"
expect "eot_clear with no record succeeds and creates nothing" "0|no" \
  "$(
    (cd "$T/repo" && at 400 && eot_clear p '{"session_id":"none"}')
    echo "$?|$([[ -e "$T/repo/.git/end-of-turn-seen/p.none" ]] && echo yes || echo no)"
  )"

echo "end-of-turn-seen: $PASS passed, $FAIL failed"
((FAIL == 0))
