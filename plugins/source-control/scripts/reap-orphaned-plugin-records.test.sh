#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REMEDY="$SCRIPT_DIR/reap-orphaned-plugin-records.sh"

FAILED=0
CASE_NUM=0
# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

command -v jq >/dev/null 2>&1 || skip_suite "jq not available"

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

STUB_DIR="$TEST_TMPDIR/stub"
mkdir -p "$STUB_DIR"
STATE="$TEST_TMPDIR/state.json"
LOG="$TEST_TMPDIR/calls.log"

cat >"$STUB_DIR/claude" <<'STUB'
#!/usr/bin/env bash
set -uo pipefail
here="$(pwd -W 2>/dev/null || pwd -P)"
if [[ "${1:-}" == "plugin" && "${2:-}" == "list" ]]; then
  # STUB_MAKE_WORKTREE simulates `git worktree add` claiming the recreated path mid-reap.
  [[ -z "${STUB_MAKE_WORKTREE:-}" ]] || printf 'gitdir: elsewhere\n' >"$here/.git"
  jq -c '{installed: .}' "$STUB_STATE"
  exit 0
fi
if [[ "${1:-}" == "plugin" && "${2:-}" == "uninstall" ]]; then
  id="${3:-}"
  printf 'uninstall %s in %s (args: %s)\n' "$id" "$here" "$*" >>"$STUB_CALL_LOG"
  # STUB_FAIL_ID simulates a record the CLI will not remove.
  if [[ "${STUB_FAIL_ID:-}" == "$id" ]]; then
    printf 'Failed to uninstall plugin "%s"\n' "$id" >&2
    exit 1
  fi
  tmp="$(mktemp)"
  jq --arg id "$id" --arg here "$here" \
    'map(select((.id == $id and .projectPath == $here) | not))' "$STUB_STATE" >"$tmp" &&
    mv "$tmp" "$STUB_STATE"
  printf 'Successfully uninstalled plugin: %s (scope: project)\n' "$id"
  exit 0
fi
exit 64
STUB
chmod +x "$STUB_DIR/claude"

RC=0
OUT=""
run() {
  OUT="$(cd "$TEST_TMPDIR" && PATH="$STUB_DIR:$PATH" STUB_STATE="$STATE" \
    STUB_CALL_LOG="$LOG" bash "$REMEDY" "$@" 2>&1)"
  RC=$?
}

native_of() { (cd "$1" && { pwd -W 2>/dev/null || pwd -P; }); }
seed_state() { printf '%s\n' "$1" >"$STATE"; }
reset_log() { : >"$LOG"; }

ROOT="$TEST_TMPDIR/root"
mkdir -p "$ROOT"
ROOT_NATIVE="$(native_of "$ROOT")"

help_out="$(bash "$REMEDY" --help 2>&1)"
assert_exit "--help exits 0" 0 "$?"
assert_contains "--help reaches the end of the header" "$help_out" "later paths are not touched"

run
assert_exit "no path is a usage error" 2 "$RC"

run --bogus
assert_exit "an unknown flag is a usage error" 2 "$RC"

A="$ROOT_NATIVE/dead-a"
B="$ROOT_NATIVE/dead-b"
seed_state "$(jq -n --arg a "$A" --arg b "$B" '[
  {id:"p@m",scope:"project",projectPath:$a},
  {id:"q@m",scope:"project",projectPath:$a},
  {id:"p@m",scope:"project",projectPath:$b}
]')"
reset_log
run "$A" "$B"
assert_exit "two dead paths reap cleanly" 0 "$RC"
assert_eq "every record for both paths is gone" "0" "$(jq 'length' "$STATE")"
assert_eq "both paths are removed afterwards" "no" "$([[ -e "$A" || -e "$B" ]] && echo yes || echo no)"
assert_contains "the first path is reported reaped" "$OUT" "[1/2] $A reaped"
assert_contains "the second path is reported reaped" "$OUT" "[2/2] $B reaped"
log="$(cat "$LOG")"
assert_contains "the reap ran from inside the first path" "$log" "uninstall p@m in $A"
assert_contains "the reap ran from inside the second path" "$log" "uninstall p@m in $B"
before_a="${log%%in "$B"*}"
assert_contains "the first path was reaped before the second" "$before_a" "in $A"
assert_contains "the uninstall is scoped to the project" "$log" "-s project"
assert_not_contains "never escalates to user scope" "$log" "-s user"

LIVE="$ROOT_NATIVE/live"
mkdir -p "$LIVE"
: >"$LIVE/work.txt"
seed_state "$(jq -n --arg l "$LIVE" '[{id:"p@m",scope:"project",projectPath:$l}]')"
reset_log
run "$LIVE"
assert_exit "an existing path fails" 1 "$RC"
assert_contains "the failure names the path" "$OUT" "$LIVE"
assert_contains "the failure names the mkdir step" "$OUT" "failed at mkdir"
assert_eq "no reap ran against the existing path" "" "$(cat "$LOG")"
assert_eq "the record for the existing path is untouched" "1" "$(jq 'length' "$STATE")"
assert_file_exists "the existing directory's contents survive" "$LIVE/work.txt"

C="$ROOT_NATIVE/dead-c"
D="$ROOT_NATIVE/dead-d"
E="$ROOT_NATIVE/dead-e"
seed_state "$(jq -n --arg c "$C" --arg d "$D" --arg e "$E" '[
  {id:"p@m",scope:"project",projectPath:$c},
  {id:"bad@m",scope:"project",projectPath:$d},
  {id:"p@m",scope:"project",projectPath:$e}
]')"
reset_log
OUT="$(cd "$TEST_TMPDIR" && PATH="$STUB_DIR:$PATH" STUB_STATE="$STATE" STUB_CALL_LOG="$LOG" \
  STUB_FAIL_ID="bad@m" bash "$REMEDY" "$C" "$D" "$E" 2>&1)"
RC=$?
assert_exit "a failing path exits 1" 1 "$RC"
assert_contains "the failing path is named" "$OUT" "$D"
assert_contains "the failing step is named" "$OUT" "failed at reap"
assert_contains "the stop is reported" "$OUT" "1 later path(s) were not touched"
assert_eq "the path before the failure was reaped and removed" "no" "$([[ -e "$C" ]] && echo yes || echo no)"
assert_eq "the failing path's directory is left in place" "yes" "$([[ -d "$D" ]] && echo yes || echo no)"
assert_eq "the path after the failure was never created" "no" "$([[ -e "$E" ]] && echo yes || echo no)"
assert_not_contains "no uninstall ran for the path after the failure" "$(cat "$LOG")" "in $E"

G="$ROOT_NATIVE/gone-a/gone-b/child"
seed_state "$(jq -n --arg g "$G" '[{id:"p@m",scope:"project",projectPath:$g}]')"
reset_log
run "$G"
assert_exit "a path whose parents are gone reaps" 0 "$RC"
assert_eq "the record under missing parents is gone" "0" "$(jq 'length' "$STATE")"
assert_contains "the reap ran from inside the recreated path" "$(cat "$LOG")" "in $G"
assert_eq "the created parents are removed afterwards" "no" "$([[ -e "$ROOT_NATIVE/gone-a" ]] && echo yes || echo no)"
assert_eq "the existing ancestor is kept" "yes" "$([[ -d "$ROOT_NATIVE" ]] && echo yes || echo no)"

H="$ROOT_NATIVE/gone-h/child"
seed_state "$(jq -n --arg h "$H" '[{id:"bad@m",scope:"project",projectPath:$h}]')"
reset_log
OUT="$(cd "$TEST_TMPDIR" && PATH="$STUB_DIR:$PATH" STUB_STATE="$STATE" STUB_CALL_LOG="$LOG" \
  STUB_FAIL_ID="bad@m" bash "$REMEDY" --remove-on-failure "$H" 2>&1)"
RC=$?
assert_exit "--remove-on-failure: a failed reap exits 1" 1 "$RC"
assert_contains "--remove-on-failure: the failure says what was removed" "$OUT" "folders this run created are removed"
assert_eq "--remove-on-failure: the recreated path and its parents are gone" "no" \
  "$([[ -e "$ROOT_NATIVE/gone-h" ]] && echo yes || echo no)"
assert_eq "--remove-on-failure: the record stays for the next run" "1" "$(jq 'length' "$STATE")"

W="$ROOT_NATIVE/raced"
seed_state "$(jq -n --arg w "$W" '[{id:"p@m",scope:"project",projectPath:$w}]')"
reset_log
OUT="$(cd "$TEST_TMPDIR" && PATH="$STUB_DIR:$PATH" STUB_STATE="$STATE" STUB_CALL_LOG="$LOG" \
  STUB_MAKE_WORKTREE=1 bash "$REMEDY" --remove-on-failure "$W" 2>&1)"
RC=$?
assert_exit "a worktree created at the path mid-reap stops the reap" 1 "$RC"
assert_contains "the stop names the new worktree" "$OUT" "a worktree was created at the path"
assert_eq "no uninstall ran against the new worktree" "" "$(cat "$LOG")"
assert_file_exists "the new worktree's files are left in place" "$W/.git"
assert_eq "the record stays for a person" "1" "$(jq 'length' "$STATE")"

F="$ROOT_NATIVE/dead-f"
seed_state "$(jq -n --arg f "$F" '[{id:"p@m",scope:"project",projectPath:$f}]')"
reset_log
run "$F/"
assert_exit "a path with a trailing slash reaps" 0 "$RC"
assert_eq "the trailing-slash record is gone" "0" "$(jq 'length' "$STATE")"

[[ $FAILED -eq 0 ]] || exit 1
printf '\nAll %d cases passed.\n' "$CASE_NUM"
