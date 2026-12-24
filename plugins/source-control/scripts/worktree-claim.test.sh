#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAIM="$SCRIPT_DIR/worktree-claim.sh"

FAILED=0
CASE_NUM=0
# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"
# shellcheck source=../lib/real-tool.sh
source "$SCRIPT_DIR/../lib/real-tool.sh"

command -v git >/dev/null 2>&1 || skip_suite "git not available"

TEST_TMPDIR="$(mktemp -d)" || exit 2
UNRELATED="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR" "$UNRELATED"' EXIT

unset CLAUDE_CODE_SESSION_ID CLAUDE_SESSION_ID

HELPER_REASON='worktree-create.sh: lane active on testhost since 2026-08-15T08:46:04Z; unlock when the owning lane is done'

REPO="$(mkrepo)" || exit 2
EXT="$TEST_TMPDIR/external"
mkdir -p "$EXT"
EXT_PHYS="$(physical_dir "$EXT")"
REPO_PHYS="$(physical_dir "$REPO")"

run_claim() {
  local rc
  OUT=""
  ERR=""
  OUT="$(cd "$UNRELATED" && bash "$CLAIM" "$@" 2>"$TEST_TMPDIR/err")"
  rc=$?
  ERR="$(cat "$TEST_TMPDIR/err")"
  return "$rc"
}

stanza_for() {
  git -C "$REPO" worktree list --porcelain | awk -v RS= -v p="$1" 'index($0, p)'
}

git -C "$REPO" worktree add -q "$EXT/wt-plain" -b feat/plain
assert_file_exists "plain git worktree add created the tree" "$EXT/wt-plain/README"

run_claim report --repo-dir "$REPO"
assert_exit "plain add is reported unclaimed (exit 1)" 1 "$?"
assert_contains "report names the unlocked tree UNCLAIMED" "$OUT" "UNCLAIMED"
assert_contains "report names the plain-add path" "$OUT" "$EXT_PHYS/wt-plain"
assert_not_contains "the main checkout is not listed as unclaimed" "$OUT" "$REPO_PHYS"$'\t'

run_claim claim "$EXT/wt-plain" --repo-dir "$REPO" --session-id sess-aaa
assert_exit "claim of an unlocked tree succeeds" 0 "$?"
assert_contains "claim reason names this script" "$OUT" "worktree-claim.sh"
assert_contains "claim reason names session sess-aaa" "$OUT" "session sess-aaa since"

stanza=$(stanza_for wt-plain)
assert_contains "porcelain shows the tree locked after claim" "$stanza" "locked"
assert_contains "porcelain reason carries the session id" "$stanza" "sess-aaa"

run_claim report --repo-dir "$REPO"
assert_exit "after claim, report is clean (exit 0)" 0 "$?"
assert_contains "report now lists the tree CLAIMED" "$OUT" "CLAIMED"

git -C "$REPO" worktree add -q "$EXT/wt-s1" -b feat/s1
git -C "$REPO" worktree add -q "$EXT/wt-s2" -b feat/s2
run_claim claim "$EXT/wt-s1" --repo-dir "$REPO" --session-id host-session-one
r1="$OUT"
run_claim claim "$EXT/wt-s2" --repo-dir "$REPO" --session-id host-session-two
r2="$OUT"
assert_contains "session one reason includes its id" "$r1" "session host-session-one since"
assert_contains "session two reason includes its id" "$r2" "session host-session-two since"
if [[ "$r1" != "$r2" ]]; then
  pass "two concurrent sessions on one host produce different reasons"
else
  fail "two concurrent sessions on one host produce different reasons" "distinct" "$r1"
fi

run_claim check-enter "$EXT/wt-s1" --repo-dir "$REPO" --session-id host-session-two
assert_exit "foreign check-enter stops (exit 4)" 4 "$?"
assert_contains "foreign claim text reaches the caller" "$ERR" "FOREIGN CLAIM:"
assert_contains "foreign claim names the owning session" "$ERR" "host-session-one"
assert_contains "foreign claim names the path" "$ERR" "$EXT_PHYS/wt-s1"
assert_contains "foreign claim tells the caller to stop" "$ERR" "do not write here"

run_claim check-enter "$EXT/wt-s1" --repo-dir "$REPO" --session-id host-session-one
assert_exit "owning session check-enter allows (exit 0)" 0 "$?"
assert_contains "owning check-enter echoes the claim" "$OUT" "host-session-one"

OUT="$(cd "$EXT/wt-s1" && bash "$CLAIM" check-enter . --session-id host-session-two 2>"$TEST_TMPDIR/err")"
assert_exit "check-enter . from inside a foreign-claimed tree stops" 4 "$?"
ERR="$(cat "$TEST_TMPDIR/err")"
assert_contains "relative-dot foreign claim reaches the caller" "$ERR" "FOREIGN CLAIM:"
assert_contains "relative-dot names the owning session" "$ERR" "host-session-one"

OUT="$(cd "$EXT" && bash "$CLAIM" check-enter wt-s1 --repo-dir "$REPO" --session-id host-session-two 2>"$TEST_TMPDIR/err")"
assert_exit "check-enter relative child path against a foreign claim stops" 4 "$?"
ERR="$(cat "$TEST_TMPDIR/err")"
assert_contains "relative-child foreign claim reaches the caller" "$ERR" "FOREIGN CLAIM:"

OUT="$(cd "$EXT" && bash "$CLAIM" check-enter wt-s1 --repo-dir "$REPO" --session-id host-session-one 2>"$TEST_TMPDIR/err")"
assert_exit "relative child path still allows the owning session" 0 "$?"

git -C "$REPO" worktree add -q "$EXT/wt-empty" -b feat/empty
run_claim check-enter "$EXT/wt-empty" --repo-dir "$REPO" --session-id anyone
assert_exit "check-enter on an unclaimed tree exits 3" 3 "$?"
assert_contains "unclaimed entry names UNCLAIMED" "$ERR" "UNCLAIMED:"
assert_contains "unclaimed entry names the path" "$ERR" "$EXT_PHYS/wt-empty"

run_claim check-enter "$REPO" --repo-dir "$REPO" --session-id anyone
assert_exit "check-enter on the main checkout is a no-op" 0 "$?"
run_claim check-enter "$UNRELATED" --repo-dir "$REPO" --session-id anyone
assert_exit "check-enter on a non-worktree path is a no-op" 0 "$?"

git -C "$REPO" worktree add -q "$EXT/wt-helper" -b feat/helper
git -C "$REPO" worktree lock --reason "$HELPER_REASON" "$EXT/wt-helper"
run_claim claim "$EXT/wt-helper" --repo-dir "$REPO" --session-id later-session
assert_exit "claim refuses to rewrite a helper reason (exit 4)" 4 "$?"
assert_contains "refusal names the existing helper reason" "$ERR" "worktree-create.sh"

after=$(stanza_for wt-helper)
assert_contains "helper reason is still present after refused claim" "$after" "$HELPER_REASON"
assert_not_contains "helper reason was not replaced with worktree-claim.sh" "$after" "worktree-claim.sh"

run_claim check-enter "$EXT/wt-helper" --repo-dir "$REPO" --session-id later-session
assert_exit "helper lock is a foreign claim to another session" 4 "$?"
assert_contains "helper claim text reaches the caller" "$ERR" "$HELPER_REASON"

git -C "$REPO" worktree add -q "$EXT/wt-batch-a" -b feat/batch-a
git -C "$REPO" worktree add -q "$EXT/wt-batch-b" -b feat/batch-b
run_claim claim --all-unclaimed --repo-dir "$REPO" --session-id batch-sess
assert_exit "--all-unclaimed succeeds" 0 "$?"
st_a=$(stanza_for wt-batch-a)
st_b=$(stanza_for wt-batch-b)
assert_contains "batch a is locked" "$st_a" "batch-sess"
assert_contains "batch b is locked" "$st_b" "batch-sess"
after_helper=$(stanza_for wt-helper)
assert_contains "--all-unclaimed left the helper reason intact" "$after_helper" "$HELPER_REASON"

run_claim claim --all-unclaimed --repo-dir "$REPO" --session-id batch-sess
assert_exit "--all-unclaimed with nothing left is exit 0" 0 "$?"
assert_contains "no-op --all-unclaimed says so" "$ERR" "no unclaimed"

git -C "$REPO" worktree add -q "$EXT/wt-lockfail" -b feat/lockfail

STUB_BIN="$TEST_TMPDIR/stub-bin"
mkdir -p "$STUB_BIN"
REAL_GIT="$(command -v git)"
{
  printf '#!/usr/bin/env bash\n'
  # shellcheck disable=SC2016  # the $3/$4 belong to the generated stub, not here.
  printf 'if [[ "${3:-}" == worktree && "${4:-}" == lock ]]; then\n'
  printf '  echo "stub git: worktree lock refused" >&2\n'
  printf '  exit 1\n'
  printf 'fi\n'
  printf 'exec %q "$@"\n' "$REAL_GIT"
} >"$STUB_BIN/git"
chmod +x "$STUB_BIN/git"
PATH_SAVED="$PATH"
PATH="$STUB_BIN:$PATH"
run_claim claim --all-unclaimed --repo-dir "$REPO" --session-id batch-stubfail
stub_rc=$?
PATH="$PATH_SAVED"
if [[ "$stub_rc" -ne 0 ]]; then
  pass "--all-unclaimed propagates a lock failure through a stub git (exit $stub_rc)"
else
  fail "--all-unclaimed propagates a lock failure through a stub git" "non-zero" "0"
fi
assert_contains "the failing batch names the tree whose lock failed" "$ERR" "wt-lockfail"

admin="$REPO/.git/worktrees/wt-lockfail"
if [[ ! -d "$admin" ]]; then
  admin="$(git -C "$EXT/wt-lockfail" rev-parse --absolute-git-dir)"
fi
chmod a-w "$admin" 2>/dev/null || true
if : >"$admin/.write-probe" 2>/dev/null; then
  rm -f "$admin/.write-probe"
  chmod u+w "$admin" 2>/dev/null || true
  skip_case "lock-failure permission fixture — chmod a-w left the worktree admin dir writable (uid $(id -u)); the stub-git arm above covers this contract here"
else
  run_claim claim --all-unclaimed --repo-dir "$REPO" --session-id batch-fail
  lockfail_rc=$?
  chmod u+w "$admin" 2>/dev/null || true
  if [[ "$lockfail_rc" -ne 0 ]]; then
    pass "--all-unclaimed preserves a lock failure (exit $lockfail_rc)"
  else
    fail "--all-unclaimed preserves a lock failure" "non-zero" "0"
  fi
fi

git -C "$REPO" worktree add -q "$EXT/wt-rel" -b feat/rel
run_claim claim "$EXT/wt-rel" --repo-dir "$REPO" --session-id rel-own
run_claim release "$EXT/wt-rel" --repo-dir "$REPO" --session-id rel-own
assert_exit "release of this session's lock succeeds" 0 "$?"
assert_not_contains "own lock is gone after release" "$(stanza_for wt-rel)" "locked"

run_claim release "$EXT/wt-rel" --repo-dir "$REPO" --session-id rel-own
assert_exit "release of an unlocked tree is a no-op (exit 0)" 0 "$?"
assert_contains "no-op release says the tree is not locked" "$ERR" "not locked"

git -C "$REPO" worktree add -q "$EXT/wt-rel-foreign" -b feat/rel-foreign
run_claim claim "$EXT/wt-rel-foreign" --repo-dir "$REPO" --session-id rel-other
run_claim release "$EXT/wt-rel-foreign" --repo-dir "$REPO" --session-id rel-own
assert_exit "release of a foreign lock is refused (exit 4)" 4 "$?"
assert_contains "refusal prints the foreign reason" "$ERR" "session rel-other since"
assert_contains "foreign lock is still in place" "$(stanza_for wt-rel-foreign)" "locked"

git -C "$REPO" worktree add -q "$EXT/wt-rel-helper" -b feat/rel-helper
git -C "$REPO" worktree lock --reason "$HELPER_REASON" "$EXT/wt-rel-helper"
run_claim release "$EXT/wt-rel-helper" --repo-dir "$REPO" --session-id rel-own
assert_exit "release of a helper-reason lock is refused (exit 4)" 4 "$?"
assert_contains "helper-reason lock is still in place" "$(stanza_for wt-rel-helper)" "locked"

CLAUDE_SESSION_ID='' run_claim release "$EXT/wt-rel-foreign" --repo-dir "$REPO"
assert_exit "release without a session id is usage (exit 2)" 2 "$?"
assert_contains "foreign lock survives an id-less release" "$(stanza_for wt-rel-foreign)" "locked"

run_claim release "$REPO" --repo-dir "$REPO" --session-id rel-own
assert_exit "release of the main worktree is usage (exit 2)" 2 "$?"

run_claim release "$UNRELATED" --repo-dir "$REPO" --session-id rel-own
assert_exit "release of a non-worktree path is environment (exit 5)" 5 "$?"

git -C "$REPO" worktree add -q "$EXT/wt-hand" -b feat/hand
HAND_REASON="$(HOSTNAME=testhost bash -c 'source "$1"; worktree_lock_reason worktree-create.sh "$2"' _ "$SCRIPT_DIR/lib/worktree-facts.sh" hand-old)"
git -C "$REPO" worktree lock --reason "$HAND_REASON" "$EXT/wt-hand"
run_claim check-enter "$EXT/wt-hand" --repo-dir "$REPO" --session-id hand-new
assert_exit "before handover, the resumed session meets a foreign claim (exit 4)" 4 "$?"

run_claim handover "$EXT/wt-hand" --repo-dir "$REPO" --session-id hand-old --to hand-new
assert_exit "handover from the session the lock names succeeds" 0 "$?"
assert_contains "handover prints a reason naming the new session" "$OUT" "session hand-new since"
assert_contains "handover keeps the creator the old reason named" "$OUT" "worktree-create.sh:"
hand_stanza=$(stanza_for wt-hand)
assert_contains "the tree is still locked after handover" "$hand_stanza" "locked"
assert_not_contains "the old session no longer holds the lock" "$hand_stanza" "session hand-old since"

run_claim check-enter "$EXT/wt-hand" --repo-dir "$REPO" --session-id hand-new
assert_exit "after handover, the resumed session's check-enter exits 0" 0 "$?"
run_claim check-enter "$EXT/wt-hand" --repo-dir "$REPO" --session-id hand-old
assert_exit "after handover, the old session's check-enter is foreign (exit 4)" 4 "$?"

run_claim handover "$EXT/wt-hand" --repo-dir "$REPO" --session-id hand-old --to hand-new
assert_exit "a repeated handover to the same session is a no-op (exit 0)" 0 "$?"

run_claim handover "$EXT/wt-hand" --repo-dir "$REPO" --session-id hand-old --to hand-thief
assert_exit "handover refuses when the lock names another session (exit 4)" 4 "$?"
assert_contains "the refusal prints the current reason" "$ERR" "session hand-new since"
assert_contains "the refused handover left the lock in place" "$(stanza_for wt-hand)" "session hand-new since"

git -C "$REPO" worktree add -q "$EXT/wt-hand-helper" -b feat/hand-helper
git -C "$REPO" worktree lock --reason "$HELPER_REASON" "$EXT/wt-hand-helper"
run_claim handover "$EXT/wt-hand-helper" --repo-dir "$REPO" --session-id hand-old --to hand-new
assert_exit "handover refuses a lock that names no session (exit 4)" 4 "$?"
assert_contains "the session-less reason is untouched" "$(stanza_for wt-hand-helper)" "$HELPER_REASON"

git -C "$REPO" worktree add -q "$EXT/wt-hand-bare" -b feat/hand-bare
run_claim handover "$EXT/wt-hand-bare" --repo-dir "$REPO" --session-id hand-old --to hand-new
assert_exit "handover of an unlocked tree is unclaimed (exit 3)" 3 "$?"
git -C "$REPO" worktree lock "$EXT/wt-hand-bare"
run_claim handover "$EXT/wt-hand-bare" --repo-dir "$REPO" --session-id hand-old --to hand-new
assert_exit "handover of a lock with no reason is refused (exit 4)" 4 "$?"

git -C "$REPO" worktree add -q "$EXT/wt-hand-roll" -b feat/hand-roll
ROLL_REASON="$(HOSTNAME=testhost bash -c 'source "$1"; worktree_lock_reason worktree-claim.sh "$2"' _ "$SCRIPT_DIR/lib/worktree-facts.sh" roll-old)"
git -C "$REPO" worktree lock --reason "$ROLL_REASON" "$EXT/wt-hand-roll"
ROLL_BIN="$TEST_TMPDIR/roll-bin"
mkdir -p "$ROLL_BIN"
{
  printf '#!/usr/bin/env bash\n'
  # shellcheck disable=SC2016  # the $3/$4/$6 belong to the generated stub, not here.
  printf 'if [[ "${3:-}" == worktree && "${4:-}" == lock && "${6:-}" == *"session roll-new since"* ]]; then\n'
  printf '  echo "stub git: worktree lock refused" >&2\n'
  printf '  exit 1\n'
  printf 'fi\n'
  printf 'exec %q "$@"\n' "$REAL_GIT"
} >"$ROLL_BIN/git"
chmod +x "$ROLL_BIN/git"
PATH="$ROLL_BIN:$PATH_SAVED"
run_claim handover "$EXT/wt-hand-roll" --repo-dir "$REPO" --session-id roll-old --to roll-new
roll_rc=$?
PATH="$PATH_SAVED"
assert_exit "a failed re-lock is environment (exit 5)" 5 "$roll_rc"
assert_contains "a failed re-lock restores the old reason" "$(stanza_for wt-hand-roll)" "$ROLL_REASON"

CLAUDE_SESSION_ID=hand-new run_claim handover "$EXT/wt-hand" --repo-dir "$REPO" --to hand-next
assert_exit "handover without --session-id is usage, whatever CLAUDE_SESSION_ID holds (exit 2)" 2 "$?"
run_claim handover "$EXT/wt-hand" --repo-dir "$REPO" --session-id hand-new
assert_exit "handover without --to is usage (exit 2)" 2 "$?"
run_claim handover "$EXT/wt-hand" --repo-dir "$REPO" --session-id hand-new --to 'bad id'
assert_exit "handover with a malformed --to is usage (exit 2)" 2 "$?"
run_claim check-enter "$EXT/wt-hand" --repo-dir "$REPO" --session-id hand-new --to hand-next
assert_exit "--to outside handover is usage (exit 2)" 2 "$?"
run_claim handover "$REPO" --repo-dir "$REPO" --session-id hand-old --to hand-new
assert_exit "handover of the main worktree is usage (exit 2)" 2 "$?"

git -C "$REPO" worktree add -q "$EXT/wt-env" -b feat/env
CLAUDE_CODE_SESSION_ID=env-own run_claim claim "$EXT/wt-env" --repo-dir "$REPO"
assert_exit "claim with only CLAUDE_CODE_SESSION_ID set succeeds" 0 "$?"
assert_contains "claim names the session from CLAUDE_CODE_SESSION_ID" "$OUT" "session env-own since"
CLAUDE_CODE_SESSION_ID=env-own run_claim check-enter "$EXT/wt-env" --repo-dir "$REPO"
assert_exit "check-enter with only CLAUDE_CODE_SESSION_ID reads the claim as its own (exit 0)" 0 "$?"
run_claim check-enter "$EXT/wt-env" --repo-dir "$REPO"
assert_exit "check-enter with no session id reads that claim as foreign (exit 4)" 4 "$?"
CLAUDE_CODE_SESSION_ID=env-other run_claim check-enter "$EXT/wt-env" --repo-dir "$REPO"
assert_exit "check-enter as another CLAUDE_CODE_SESSION_ID is foreign (exit 4)" 4 "$?"
CLAUDE_CODE_SESSION_ID=env-other run_claim release "$EXT/wt-env" --repo-dir "$REPO"
assert_exit "release as another CLAUDE_CODE_SESSION_ID is refused (exit 4)" 4 "$?"
assert_contains "the refused release left the lock in place" "$(stanza_for wt-env)" "session env-own since"
CLAUDE_CODE_SESSION_ID=env-own run_claim release "$EXT/wt-env" --repo-dir "$REPO"
assert_exit "release with only CLAUDE_CODE_SESSION_ID unlocks its own claim" 0 "$?"
assert_not_contains "own claim is gone after the env-only release" "$(stanza_for wt-env)" "locked"

git -C "$REPO" worktree add -q "$EXT/wt-env-order" -b feat/env-order
CLAUDE_CODE_SESSION_ID=env-new CLAUDE_SESSION_ID=env-legacy run_claim claim "$EXT/wt-env-order" --repo-dir "$REPO"
assert_contains "CLAUDE_CODE_SESSION_ID wins over CLAUDE_SESSION_ID" "$OUT" "session env-new since"
CLAUDE_CODE_SESSION_ID=env-new run_claim release "$EXT/wt-env-order" --repo-dir "$REPO" --session-id env-new
CLAUDE_CODE_SESSION_ID=env-new run_claim claim "$EXT/wt-env-order" --repo-dir "$REPO" --session-id env-flag
assert_contains "--session-id wins over CLAUDE_CODE_SESSION_ID" "$OUT" "session env-flag since"
CLAUDE_CODE_SESSION_ID=env-new run_claim release "$EXT/wt-env-order" --repo-dir "$REPO" --session-id env-flag
CLAUDE_SESSION_ID=env-legacy run_claim claim "$EXT/wt-env-order" --repo-dir "$REPO"
assert_contains "CLAUDE_SESSION_ID is the fallback when CLAUDE_CODE_SESSION_ID is unset" "$OUT" "session env-legacy since"
CLAUDE_SESSION_ID=env-legacy run_claim release "$EXT/wt-env-order" --repo-dir "$REPO"
# shellcheck disable=SC2016  # the unexpanded token is the literal under test.
CLAUDE_CODE_SESSION_ID='${CLAUDE_CODE_SESSION_ID}' CLAUDE_SESSION_ID=env-legacy run_claim claim "$EXT/wt-env-order" --repo-dir "$REPO"
assert_contains "an unexpanded CLAUDE_CODE_SESSION_ID token falls through to CLAUDE_SESSION_ID" "$OUT" "session env-legacy since"
CLAUDE_SESSION_ID=env-legacy run_claim release "$EXT/wt-env-order" --repo-dir "$REPO"

git -C "$REPO" worktree add -q "$EXT/wt-env-hand" -b feat/env-hand
run_claim claim "$EXT/wt-env-hand" --repo-dir "$REPO" --session-id env-hand-old
CLAUDE_CODE_SESSION_ID=env-hand-old run_claim handover "$EXT/wt-env-hand" --repo-dir "$REPO" --to env-hand-new
assert_exit "handover without --session-id is usage, whatever CLAUDE_CODE_SESSION_ID holds (exit 2)" 2 "$?"

CFG="$TEST_TMPDIR/harness-config"
mkdir -p "$CFG/projects/-proj" "$CFG/sessions"
STALE_HOST=stalehost
stale_lock() {
  git -C "$REPO" worktree add -q "$EXT/$1" -b "feat/$1"
  git -C "$REPO" worktree lock --reason "$2" "$EXT/$1"
}
run_stale() {
  local name="$1"
  shift
  CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$STALE_HOST" run_claim stale "$EXT/$name" --repo-dir "$REPO" "$@"
}
stale_reason() {
  HOSTNAME="${2:-$STALE_HOST}" bash -c 'source "$1"; worktree_lock_reason "${3:-worktree-claim.sh}" "$2"' \
    _ "$SCRIPT_DIR/lib/worktree-facts.sh" "$1" "${3:-}" | sed 's/since [^;]*/since 2020-01-01T00:00:00Z/'
}

stale_lock wt-st-new "$(HOSTNAME=$STALE_HOST bash -c 'source "$1"; worktree_lock_reason worktree-claim.sh creating' _ "$SCRIPT_DIR/lib/worktree-facts.sh")"
run_stale wt-st-new
assert_exit "stale: protect a new named session before it publishes any other activity" 1 "$?"
assert_contains "stale: identify the idle window" "$OUT" "the lock was set within"

stale_lock wt-resuming "$(stale_reason resuming)"
CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$STALE_HOST" run_claim take "$EXT/wt-resuming" --session-id resuming --repo-dir "$REPO"
assert_exit "take: a returning owner can reuse its claim" 0 "$?"
run_stale wt-resuming
assert_exit "take: a returning owner renews an expired claim before its next transcript" 1 "$?"

TZ=UTC0 printf -v earlier '%(%Y-%m-%dT%H:%M:%SZ)T' "$(($(date +%s) - 3600))"
recent_reason="$(stale_reason returning)"
stale_lock wt-returning "${recent_reason/2020-01-01T00:00:00Z/$earlier}"
CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$STALE_HOST" run_claim take "$EXT/wt-returning" --session-id returning --repo-dir "$REPO"
assert_exit "take: the owner returns inside the default window" 0 "$?"
run_stale wt-returning --idle-minutes 30
assert_exit "take: a shorter cleanup window still sees the return" 1 "$?"

stale_lock wt-st-fresh "$(stale_reason st-fresh)"
touch "$CFG/projects/-proj/st-fresh.jsonl"
run_stale wt-st-fresh
assert_exit "stale: a fresh transcript is not provable (exit 1)" 1 "$?"
assert_contains "stale: the refusal names the transcript" "$OUT" "st-fresh.jsonl"

stale_lock wt-st-old "$(stale_reason st-old)"
touch -d '3 hours ago' "$CFG/projects/-proj/st-old.jsonl"
run_stale wt-st-old
assert_exit "stale: an old transcript is provably stale (exit 0)" 0 "$?"
assert_contains "stale: the evidence line names the session" "$OUT" "session st-old"
run_stale wt-st-old --idle-minutes 240
assert_exit "stale: a wider idle window makes it not provable (exit 1)" 1 "$?"
assert_contains "stale: the lock survives the check" "$(stanza_for wt-st-old)" "locked"

stale_lock wt-st-none "$(stale_reason st-none)"
run_stale wt-st-none
assert_exit "stale: no transcript on this host counts as idle (exit 0)" 0 "$?"

stale_lock wt-st-foreign "$(stale_reason st-foreign otherhost)"
run_stale wt-st-foreign
assert_exit "stale: a lock from another host is not provable (exit 1)" 1 "$?"
assert_contains "stale: the refusal names the other host" "$OUT" "otherhost"

stale_lock wt-st-nosess "$(HOSTNAME=$STALE_HOST bash -c 'source "$1"; worktree_lock_reason worktree-create.sh' _ "$SCRIPT_DIR/lib/worktree-facts.sh")"
run_stale wt-st-nosess
assert_exit "stale: a reason without a session id is not provable (exit 1)" 1 "$?"

git -C "$REPO" worktree add -q "$EXT/wt-st-bare" -b feat/st-bare
mkdir -p "$TEST_TMPDIR/no-projects-config/sessions"
CLAUDE_CONFIG_DIR="$TEST_TMPDIR/no-projects-config" HOSTNAME="$STALE_HOST" run_claim stale "$EXT/wt-st-old" --repo-dir "$REPO"
assert_exit "stale: an unreadable transcript directory is not provable (exit 1)" 1 "$?"
assert_contains "stale: the refusal names the directory" "$OUT" "transcript directory"
assert_contains "stale: the refusal says it is unreadable" "$OUT" "unreadable"

FAILFIND_BIN="$TEST_TMPDIR/failfind-bin"
mkdir -p "$FAILFIND_BIN"
{
  printf '#!/usr/bin/env bash\n'
  printf '%q "$@" 2>/dev/null\nexit 1\n' "$(command -v find)"
} >"$FAILFIND_BIN/find"
chmod +x "$FAILFIND_BIN/find"
PATH="$FAILFIND_BIN:$PATH_SAVED" run_stale wt-st-old
assert_exit "stale: a scan that fails mid-way is not provable (exit 1)" 1 "$?"
assert_contains "stale: the refusal says the scan failed" "$OUT" "failed"

mkdir -p "$CFG/projects/-locked"
chmod 000 "$CFG/projects/-locked"
if ls -A "$CFG/projects/-locked" >/dev/null 2>&1; then
  skip_case "unreadable-directory scan fixture: chmod 000 is not enforced here (uid $(id -u)); the stub-find arm above covers this contract"
else
  run_stale wt-st-old
  assert_exit "stale: an unreadable project directory fails the scan (exit 1)" 1 "$?"
  assert_contains "stale: the unreadable-directory refusal says the scan failed" "$OUT" "failed"
fi
chmod 755 "$CFG/projects/-locked"

run_stale wt-st-bare
assert_exit "stale: an unlocked tree is not provable (exit 1)" 1 "$?"

CLAUDE_CONFIG_DIR="$CFG" run_claim stale "$REPO" --repo-dir "$REPO"
assert_exit "stale: the main worktree is not provable (exit 1)" 1 "$?"
run_stale wt-st-old --idle-minutes soon
assert_exit "stale: a non-numeric idle window is usage (exit 2)" 2 "$?"
CLAUDE_CONFIG_DIR="$CFG" run_claim stale "$UNRELATED" --repo-dir "$REPO"
assert_exit "stale: a non-worktree path is environment (exit 5)" 5 "$?"

run_take() {
  local target="$1"
  shift
  CLAUDE_CONFIG_DIR="${TAKE_CFG:-$CFG}" HOSTNAME="$STALE_HOST" run_claim take "$target" --repo-dir "${TAKE_REPO:-$REPO}" "$@"
}

git -C "$REPO" worktree add -q "$EXT/wt-tk-free" -b feat/tk-free
run_take "$EXT/wt-tk-free" --session-id tk-own
assert_exit "take: an unlocked tree is claimed (exit 0)" 0 "$?"
assert_contains "take: the new lock names this session" "$(stanza_for wt-tk-free)" "session tk-own since"
tk_before="$(stanza_for wt-tk-free)"
run_take "$EXT/wt-tk-free" --session-id tk-own
assert_exit "take: this session's own lock is kept (exit 0)" 0 "$?"
tk_after="$(stanza_for wt-tk-free)"
assert_eq "take: renewing preserves the owner and creator" "${tk_before% since *}" "${tk_after% since *}"

stale_lock wt-tk-live "$(stale_reason tk-live)"
touch "$CFG/projects/-proj/tk-live.jsonl"
run_take "$EXT/wt-tk-live" --session-id tk-new
assert_exit "take: a live foreign session's claim refuses (exit 4)" 4 "$?"
assert_contains "take: the refusal names the live claim" "$ERR" "session tk-live since"
assert_contains "take: the refusal offers the handover" "$ERR" "handover"
assert_contains "take: the live claim is kept" "$(stanza_for wt-tk-live)" "session tk-live since"

stale_lock wt-tk-stale "$(stale_reason tk-gone "$STALE_HOST" worktree-create.sh)"
run_take "$EXT/wt-tk-stale" --session-id tk-next
assert_exit "take: a stale foreign session's claim is taken over (exit 0)" 0 "$?"
assert_contains "take: the takeover prints the stale evidence" "$ERR" "stale: session tk-gone"
assert_contains "take: the takeover keeps the creating helper in the reason" "$OUT" "worktree-create.sh:"
run_claim check-enter "$EXT/wt-tk-stale" --repo-dir "$REPO" --session-id tk-next
assert_exit "take: after the takeover check-enter treats the tree as this session's" 0 "$?"

git -C "$REPO" worktree add -q "$EXT/wt-tk-bare" -b feat/tk-bare
git -C "$REPO" worktree lock "$EXT/wt-tk-bare"
run_take "$EXT/wt-tk-bare" --session-id tk-new
assert_exit "take: a lock with no reason refuses (exit 4)" 4 "$?"
assert_contains "take: the refusal says the lock names no session" "$ERR" "names no session"

run_take "$EXT/wt-tk-free"
assert_exit "take without a session id is usage (exit 2)" 2 "$?"
run_take "$REPO" --session-id tk-own
assert_exit "take of the main worktree is usage (exit 2)" 2 "$?"
run_take "$UNRELATED" --session-id tk-own
assert_exit "take of a non-worktree path is environment (exit 5)" 5 "$?"

run_batch() {
  local rc repo="$1"
  shift
  OUT="$(cd "$UNRELATED" && printf '%s\0' "$@" |
    CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$STALE_HOST" bash "$CLAIM" stale --batch --repo-dir "$repo" 2>"$TEST_TMPDIR/err")"
  rc=$?
  ERR="$(cat "$TEST_TMPDIR/err")"
  return "$rc"
}

batch_paths=("$EXT/wt-st-new" "$EXT/wt-st-fresh" "$EXT/wt-st-old" "$EXT/wt-st-none" "$EXT/wt-st-foreign"
  "$EXT/wt-st-nosess" "$EXT/wt-st-bare" "$REPO" "$UNRELATED")
expected_rows=""
for p in "${batch_paths[@]}"; do
  CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$STALE_HOST" run_claim stale "$p" --repo-dir "$REPO"
  rc=$?
  note="$OUT"
  ((rc == 5)) && note="${ERR#worktree-claim.sh: }"
  expected_rows+="$rc"$'\t'"$p"$'\t'"$note"$'\n'
done
run_batch "$REPO" "${batch_paths[@]}"
assert_exit "stale --batch: every path evaluated is exit 0" 0 "$?"
assert_eq "stale --batch: each row is the single-path exit and note" "${expected_rows%$'\n'}" "$OUT"
assert_contains "stale --batch: the old transcript's tree is stale" "$OUT" $'0\t'"$EXT/wt-st-old"$'\t'
assert_contains "stale --batch: the fresh transcript's tree is not provable" "$OUT" $'1\t'"$EXT/wt-st-fresh"$'\t'
assert_contains "stale --batch: an unregistered path is a row with exit 5" "$OUT" $'5\t'"$UNRELATED"$'\t'

run_batch "$REPO"
assert_exit "stale --batch: no paths is exit 0" 0 "$?"
assert_eq "stale --batch: no paths prints no row" "" "$OUT"

run_batch "$REPO" "$EXT/wt-st-old" $'bad\tpath'
assert_exit "stale --batch: a path holding a tab is usage (exit 2)" 2 "$?"
assert_eq "stale --batch: a usage failure prints no row" "" "$OUT"
run_batch "$UNRELATED" "$EXT/wt-st-old"
assert_exit "stale --batch: a repo dir that is no repository is environment (exit 5)" 5 "$?"
run_claim stale --batch "$EXT/wt-st-old" --repo-dir "$REPO" </dev/null
assert_exit "stale --batch with a path argument is usage (exit 2)" 2 "$?"
run_claim report --batch --repo-dir "$REPO" </dev/null
assert_exit "--batch outside stale is usage (exit 2)" 2 "$?"
run_claim stale --batch </dev/null
assert_exit "stale --batch without --repo-dir is usage (exit 2)" 2 "$?"

COUNT_BIN="$TEST_TMPDIR/count-bin"
COUNT_LOG="$TEST_TMPDIR/count.log"
mkdir -p "$COUNT_BIN"
for tool in git find; do
  {
    printf '#!/usr/bin/env bash\n'
    # shellcheck disable=SC2016  # the $* belongs to the generated stub, not here.
    printf 'printf "%%s\\n" "%s $*" >>%q\n' "$tool" "$COUNT_LOG"
    printf 'exec %q "$@"\n' "$(PATH="$PATH_SAVED" command -v "$tool")"
  } >"$COUNT_BIN/$tool"
  chmod +x "$COUNT_BIN/$tool"
done
: >"$COUNT_LOG"
PATH="$COUNT_BIN:$PATH_SAVED" run_batch "$REPO" "$EXT/wt-st-fresh" "$EXT/wt-st-old" "$EXT/wt-st-none"
assert_exit "stale --batch through the counting stubs is exit 0" 0 "$?"
assert_eq "stale --batch lists the worktrees once" 1 "$(grep -c '^git .*worktree list' "$COUNT_LOG")"
assert_eq "stale --batch scans the transcripts once" 1 "$(grep -c '^find ' "$COUNT_LOG")"

if command -v strace >/dev/null 2>&1 && strace -o /dev/null -e trace=execve true 2>/dev/null; then
  SPAWN_REPO="$(mkrepo)" || exit 2
  SPAWN_ROOT="$TEST_TMPDIR/spawn-root"
  mkdir -p "$SPAWN_ROOT"
  spawn_paths=()
  add_spawn_trees() {
    local n
    for ((n = $1; n <= $2; n++)); do
      git -C "$SPAWN_REPO" worktree add -q "$SPAWN_ROOT/sp-$n" -b "feat/sp-$n"
      git -C "$SPAWN_REPO" worktree lock --reason "$(stale_reason "sp-$n")" "$SPAWN_ROOT/sp-$n"
      spawn_paths+=("$SPAWN_ROOT/sp-$n")
    done
  }
  spawn_census() {
    local log="$TEST_TMPDIR/spawn.log"
    (cd "$UNRELATED" && printf '%s\0' "${spawn_paths[@]}" |
      CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$STALE_HOST" \
        strace -f -e trace=clone,clone3,fork,vfork -o "$log" \
        bash "$CLAIM" "$@" --repo-dir "$SPAWN_REPO" >/dev/null 2>&1)
    grep -cE '((clone|clone3|fork|vfork)\(|<\.\.\. (clone|clone3|fork|vfork) resumed>).* = [0-9]+$' "$log"
  }
  add_spawn_trees 1 2
  single_small="$(spawn_census stale "$SPAWN_ROOT/sp-1")"
  batch_small="$(spawn_census stale --batch)"
  add_spawn_trees 3 12
  single_large="$(spawn_census stale "$SPAWN_ROOT/sp-1")"
  batch_large="$(spawn_census stale --batch)"
  assert_eq "spawn budget: single-path stale forks the same with 12 worktrees as with 2" "$single_small" "$single_large"
  assert_eq "spawn budget: a batch over 12 worktrees forks the same as one over 2" "$batch_small" "$batch_large"
else
  skip_case "spawn budget: no working strace on this host"
fi

registry_entry() {
  printf '{"pid":%s,"sessionId":"%s","procStart":"%s","cwd":"%s","kind":"interactive"}\n' \
    "$3" "$4" "$5" "${6:-/x}" >"$1/sessions/$2.json"
}

batch_agrees() {
  local label="$1" CFG="$2" rows="" p rc note
  shift 2
  for p in "$@"; do
    CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$STALE_HOST" run_claim stale "$p" --repo-dir "$REPO"
    rc=$?
    note="$OUT"
    rows+="$rc"$'\t'"$p"$'\t'"$note"$'\n'
  done
  run_batch "$REPO" "$@"
  assert_exit "stale --batch ($label): every path evaluated is exit 0" 0 "$?"
  assert_eq "stale --batch ($label): each row is the single-path verdict" "${rows%$'\n'}" "$OUT"
}

MISSING_CFG="$TEST_TMPDIR/missing-registry"
mkdir -p "$MISSING_CFG/projects/-proj"
touch -d '3 hours ago' "$MISSING_CFG/projects/-proj/st-old.jsonl"
CLAUDE_CONFIG_DIR="$MISSING_CFG" HOSTNAME="$STALE_HOST" run_claim stale "$EXT/wt-st-old" --repo-dir "$REPO"
assert_exit "stale: a missing session registry is not provable (exit 1)" 1 "$?"
assert_contains "stale: the missing-registry refusal says not provable" "$OUT" "not provable"
assert_contains "stale: the missing-registry refusal names the registry" "$OUT" "$MISSING_CFG/sessions"
batch_agrees "missing registry" "$MISSING_CFG" "$EXT/wt-st-old"

NOSEARCH_CFG="$TEST_TMPDIR/nosearch-registry"
mkdir -p "$NOSEARCH_CFG/projects/-proj" "$NOSEARCH_CFG/sessions"
touch -d '3 hours ago' "$NOSEARCH_CFG/projects/-proj/st-old.jsonl"
registry_entry "$NOSEARCH_CFG" entry 1 st-old 1
chmod 644 "$NOSEARCH_CFG/sessions"
if [[ -x "$NOSEARCH_CFG/sessions" ]]; then
  skip_case "unsearchable-registry fixture: chmod 644 is not enforced here (uid $(id -u))"
else
  CLAUDE_CONFIG_DIR="$NOSEARCH_CFG" HOSTNAME="$STALE_HOST" run_claim stale "$EXT/wt-st-old" --repo-dir "$REPO"
  assert_exit "stale: a registry whose entries cannot be opened is not provable (exit 1)" 1 "$?"
  assert_contains "stale: the unsearchable-registry refusal names the registry" "$OUT" "$NOSEARCH_CFG/sessions"
fi
chmod 755 "$NOSEARCH_CFG/sessions"

MALFORMED_CFG="$TEST_TMPDIR/malformed-registry"
mkdir -p "$MALFORMED_CFG/projects/-proj" "$MALFORMED_CFG/sessions"
touch -d '3 hours ago' "$MALFORMED_CFG/projects/-proj/st-old.jsonl"
if command -v jq >/dev/null 2>&1; then
  for malformed in '{not json' '{"pid":1,"sessionId":"s","procStart":123}' \
    '{"pid":1,"sessionId":"s"}' '{"pid":1,"sessionId":"s","procStart":"soon"}' '[]' ''; do
    printf '%s' "$malformed" >"$MALFORMED_CFG/sessions/1.json"
    CLAUDE_CONFIG_DIR="$MALFORMED_CFG" HOSTNAME="$STALE_HOST" run_claim stale "$EXT/wt-st-old" --repo-dir "$REPO"
    assert_exit "stale: registry entry '$malformed' is not provable (exit 1)" 1 "$?"
    assert_contains "stale: registry entry '$malformed' is reported as the registry's shape" "$OUT" "unknown shape"
  done
  batch_agrees "malformed registry" "$MALFORMED_CFG" "$EXT/wt-st-old"
else
  skip_case "malformed registry cases: no jq on this host"
fi

if [[ "$(uname -s)" == Linux ]]; then
  NOJQ_BIN="$TEST_TMPDIR/nojq-bin"
  mkdir -p "$NOJQ_BIN"
  for tool in bash git find uname hostname cat sed awk grep date id tr cut sort head tail mkdir rm mktemp readlink realpath dirname basename env; do
    tool_path="$(real_tool::path "$tool")" && ln -s "$tool_path" "$NOJQ_BIN/$tool"
  done
  registry_entry "$MALFORMED_CFG" 1 1 s 1
  PATH_SAVED_NOJQ="$PATH"
  PATH="$NOJQ_BIN"
  CLAUDE_CONFIG_DIR="$MALFORMED_CFG" HOSTNAME="$STALE_HOST" run_claim stale "$EXT/wt-st-old" --repo-dir "$REPO"
  nojq_rc=$?
  PATH="$PATH_SAVED_NOJQ"
  assert_exit "stale: a registry with no jq to read it is not provable (exit 1)" 1 "$nojq_rc"
  assert_contains "stale: the no-jq refusal names jq, not the registry's shape" "$OUT" "jq is not on PATH"
else
  skip_case "no-jq case: symlinked tools do not run on this host"
fi

if [[ "$(uname -s)" == Linux && -r "/proc/$$/stat" ]] && command -v jq >/dev/null 2>&1; then
  OWN_STAT="$(<"/proc/$$/stat")"
  read -r -a OWN_FIELDS <<<"${OWN_STAT##*) }"
  OWN_START="${OWN_FIELDS[19]}"
  DEAD_PID=$(($(</proc/sys/kernel/pid_max) + 1))
  LIVE_CFG="$TEST_TMPDIR/live-registry"
  mkdir -p "$LIVE_CFG/projects/-proj" "$LIVE_CFG/sessions"
  printf 'credential\n' >"$LIVE_CFG/sessions/$$.key"
  live_tree() {
    stale_lock "wt-$1" "$(stale_reason "$1")"
    touch -d "$2" "$LIVE_CFG/projects/-proj/$1.jsonl"
  }
  run_live() {
    local session="$1" CFG="$LIVE_CFG"
    shift
    run_stale "wt-$session" "$@"
  }

  live_tree lv-live '3 hours ago'
  registry_entry "$LIVE_CFG" live "$$" lv-live "$OWN_START"
  run_live lv-live
  assert_exit "stale: a session with a live process is not provable, however old its transcript (exit 1)" 1 "$?"
  assert_contains "stale: the live-process refusal says not provable" "$OUT" "not provable"
  assert_contains "stale: the live-process refusal names the process" "$OUT" "process $$"

  live_tree lv-dead '3 hours ago'
  registry_entry "$LIVE_CFG" dead "$DEAD_PID" lv-dead 12345
  run_live lv-dead
  assert_exit "stale: a dead registry entry falls through to an old transcript (exit 0)" 0 "$?"
  assert_contains "stale: the dead entry is judged by transcript age" "$OUT" "no transcript change"

  live_tree lv-dead-fresh 'now'
  registry_entry "$LIVE_CFG" dead-fresh "$DEAD_PID" lv-dead-fresh 12345
  run_live lv-dead-fresh
  assert_exit "stale: a dead registry entry falls through to a fresh transcript (exit 1)" 1 "$?"
  assert_contains "stale: the fresh transcript decides, not the registry" "$OUT" "lv-dead-fresh.jsonl changed"

  live_tree lv-reused '3 hours ago'
  registry_entry "$LIVE_CFG" reused "$$" lv-reused 1
  run_live lv-reused
  assert_exit "stale: a reused pid falls through to an old transcript (exit 0)" 0 "$?"
  assert_contains "stale: the reused pid is judged by transcript age" "$OUT" "no transcript change"

  live_tree lv-reused-fresh 'now'
  registry_entry "$LIVE_CFG" reused-fresh "$$" lv-reused-fresh 1
  run_live lv-reused-fresh
  assert_exit "stale: a reused pid falls through to a fresh transcript (exit 1)" 1 "$?"
  assert_contains "stale: the fresh transcript decides a reused pid" "$OUT" "lv-reused-fresh.jsonl changed"

  live_tree lv-unlisted '3 hours ago'
  run_live lv-unlisted
  assert_exit "stale: another session's live process does not hold this one (exit 0)" 0 "$?"
  registry_entry "$LIVE_CFG" other-in-tree "$$" another-session "$OWN_START" "$EXT/wt-lv-unlisted"
  run_live lv-unlisted
  assert_exit "stale: another session recorded in this tree protects it" 1 "$?"
  rm -f "$LIVE_CFG/sessions/other-in-tree.json"

  live_tree lv-both '3 hours ago'
  registry_entry "$LIVE_CFG" both-dead "$DEAD_PID" lv-both 12345
  registry_entry "$LIVE_CFG" both-live "$$" lv-both "$OWN_START"
  run_live lv-both
  assert_exit "stale: a live entry wins over a dead entry for the same session (exit 1)" 1 "$?"

  batch_agrees "live, dead and reused entries" "$LIVE_CFG" \
    "$EXT/wt-lv-live" "$EXT/wt-lv-dead" "$EXT/wt-lv-dead-fresh" \
    "$EXT/wt-lv-reused" "$EXT/wt-lv-unlisted" "$EXT/wt-lv-both"

  DARWIN_BIN="$TEST_TMPDIR/darwin-bin"
  mkdir -p "$DARWIN_BIN"
  printf '#!/usr/bin/env bash\necho Darwin\n' >"$DARWIN_BIN/uname"
  chmod +x "$DARWIN_BIN/uname"
  PATH="$DARWIN_BIN:$PATH_SAVED" run_live lv-dead
  assert_exit "stale: an entry on a host without start times is not provable (exit 1)" 1 "$?"
  assert_contains "stale: the host refusal names the start time" "$OUT" "start time"
  PATH="$DARWIN_BIN:$PATH_SAVED" run_live lv-unlisted
  assert_exit "stale: a session with no entry needs no start time (exit 0)" 0 "$?"

  JQ_COUNT_BIN="$TEST_TMPDIR/jq-count-bin"
  JQ_COUNT_LOG="$TEST_TMPDIR/jq-count.log"
  mkdir -p "$JQ_COUNT_BIN"
  {
    printf '#!/usr/bin/env bash\n'
    printf 'printf "jq\\n" >>%q\n' "$JQ_COUNT_LOG"
    printf 'exec %q "$@"\n' "$(command -v jq)"
  } >"$JQ_COUNT_BIN/jq"
  chmod +x "$JQ_COUNT_BIN/jq"
  : >"$JQ_COUNT_LOG"
  CFG="$LIVE_CFG" PATH="$JQ_COUNT_BIN:$PATH_SAVED" run_batch "$REPO" \
    "$EXT/wt-lv-live" "$EXT/wt-lv-dead" "$EXT/wt-lv-reused" "$EXT/wt-lv-unlisted"
  assert_exit "stale --batch through the jq stub is exit 0" 0 "$?"
  assert_contains "stale --batch still reports the live session" "$OUT" $'1\t'"$EXT/wt-lv-live"$'\t'
  assert_eq "stale --batch reads the session registry once" 1 "$(wc -l <"$JQ_COUNT_LOG" | tr -d ' ')"

  SL_CFG="$TEST_TMPDIR/sessionless-config"
  mkdir -p "$SL_CFG/projects/-proj" "$SL_CFG/sessions"
  sessionless_reason() {
    local now since
    printf -v now '%(%s)T' -1
    TZ=UTC0 printf -v since '%(%Y-%m-%dT%H:%M:%SZ)T' "$((now - $1))"
    printf 'worktree-create.sh: lane active on %s since %s; unlock when the owning lane is done' \
      "${2:-$STALE_HOST}" "$since"
  }
  run_sl() {
    local name="$1" CFG="$SL_CFG"
    shift
    run_stale "$name" "$@"
  }
  clear_sl_registry() { rm -f "$SL_CFG"/sessions/*.json; }

  stale_lock wt-sl-old "$(sessionless_reason 10800)"
  run_sl wt-sl-old
  assert_exit "sessionless: an old lock with no live session or transcript is stale" 0 "$?"
  assert_contains "stale: the session-less evidence says no live session works there" "$OUT" "no live session"

  stale_lock wt-sl-recent "$(sessionless_reason 600)"
  run_sl wt-sl-recent
  assert_exit "sessionless: a lock set within the idle window is not provable" 1 "$?"

  stale_lock wt-sl-take "$(sessionless_reason 10800)"
  TAKE_CFG="$SL_CFG" run_take "$EXT/wt-sl-take" --session-id sl-taker
  assert_exit "take: a session-less lock proved stale is taken over (exit 0)" 0 "$?"
  assert_contains "take: the session-less takeover names this session" "$(stanza_for wt-sl-take)" "session sl-taker since"
  TAKE_CFG="$SL_CFG" run_take "$EXT/wt-sl-recent" --session-id sl-taker
  assert_exit "take: a session-less lock not provably stale refuses (exit 4)" 4 "$?"
  assert_contains "take: the session-less refusal says the lock names no session" "$ERR" "names no session"
  assert_not_contains "take: the session-less lock is kept" "$(stanza_for wt-sl-recent)" "sl-taker"

  stale_lock wt-sl-live "$(sessionless_reason 10800)"
  mkdir -p "$EXT/wt-sl-live/sub"
  registry_entry "$SL_CFG" sl-live "$$" sl-live-sid "$OWN_START" "$EXT/wt-sl-live/sub"
  run_sl wt-sl-live
  assert_exit "sessionless: a live session whose cwd is inside the worktree blocks the proof" 1 "$?"
  assert_contains "stale: the live-cwd refusal names the process" "$OUT" "process $$"
  registry_entry "$SL_CFG" sl-live "$DEAD_PID" sl-live-sid 12345 "$EXT/wt-sl-live/sub"
  run_sl wt-sl-live
  assert_exit "stale: a dead session's cwd inside the worktree does not block the proof" 0 "$?"
  clear_sl_registry

  if command -v cygpath >/dev/null 2>&1; then
    skip_case "sessionless: cygpath is on PATH, so a C: cwd converts here"
  else
    registry_entry "$SL_CFG" sl-win "$$" sl-win-sid "$OWN_START" 'C:\\code'
    run_sl wt-sl-old
    assert_exit "sessionless: a C:\\ cwd without cygpath is not provable" 1 "$?"
    assert_contains "stale: the non-POSIX refusal names cygpath" "$OUT" "cygpath"
    clear_sl_registry
  fi

  stale_lock wt-sl-foreign "$(sessionless_reason 10800 otherhost)"
  run_sl wt-sl-foreign
  assert_exit "sessionless: a lock from another host is not provable" 1 "$?"

  stale_lock wt-sl-sub "$(sessionless_reason 10800)"
  mkdir -p "$SL_CFG/projects/-proj/sl-parent/subagents"
  printf '{"type":"user","cwd":"%s/deep"}\n' "$EXT/wt-sl-sub" >"$SL_CFG/projects/-proj/sl-parent/subagents/agent-1.jsonl"
  run_sl wt-sl-sub
  assert_exit "sessionless: a subagent transcript at depth 4 working inside blocks the proof" 1 "$?"
  assert_contains "stale: the transcript refusal names the transcript" "$OUT" "agent-1.jsonl"
  run_sl wt-sl-sub --caller-session-id sl-parent
  assert_exit "sessionless: caller's own subagent transcript is ignored when --caller-session-id matches" 0 "$?"
  stale_lock wt-sl-self "$(sessionless_reason 10800)"
  printf '{"type":"assistant","text":"candidate %s/file"}\n' "$EXT/wt-sl-self" >"$SL_CFG/projects/-proj/caller-own-sid.jsonl"
  run_sl wt-sl-self
  assert_exit "sessionless: another session's recent transcript naming the worktree blocks the proof" 1 "$?"
  run_sl wt-sl-self --caller-session-id caller-own-sid
  assert_exit "sessionless: the calling session's own transcript naming the worktree is ignored" 0 "$?"
  CLAUDE_SESSION_ID=caller-own-sid run_sl wt-sl-self
  assert_exit "sessionless: CLAUDE_SESSION_ID automatically ignores the calling session's own transcript" 0 "$?"
  run_sl wt-sl-old
  assert_exit "stale: a recent transcript elsewhere does not block the proof" 0 "$?"

  printf '{"pid":%s,"sessionId":"sl-nocwd","procStart":"%s","kind":"interactive"}\n' "$$" "$OWN_START" >"$SL_CFG/sessions/sl-nocwd.json"
  run_sl wt-sl-old
  assert_exit "sessionless: a live session that records no cwd blocks the proof" 1 "$?"
  assert_contains "stale: the no-cwd refusal names the session" "$OUT" "sl-nocwd records no cwd"
  clear_sl_registry

  stale_lock 'wt-sl-q"x' "$(sessionless_reason 10800)"
  jq -cn --arg p "$EXT/wt-sl-q\"x/sub" '{type:"user",cwd:$p}' >"$SL_CFG/projects/-proj/sl-quote.jsonl"
  run_sl 'wt-sl-q"x'
  assert_exit "sessionless: a transcript working in a worktree whose path holds a quote blocks the proof" 1 "$?"

  stale_lock wt-sl-file "$(sessionless_reason 10800)"
  jq -cn --arg p "$EXT/wt-sl-file/notes.md" '{type:"assistant",cwd:"/elsewhere",message:{content:[{type:"tool_use",input:{file_path:$p}}]}}' >"$SL_CFG/projects/-proj/sl-file.jsonl"
  run_sl wt-sl-file
  assert_exit "sessionless: a transcript naming the worktree only in a file path blocks the proof" 1 "$?"
  jq -cn --arg p "$EXT/wt-sl-file-2/notes.md" '{type:"assistant",cwd:"/elsewhere",message:{content:[{type:"tool_use",input:{file_path:$p}}]}}' >"$SL_CFG/projects/-proj/sl-file.jsonl"
  run_sl wt-sl-file
  assert_exit "stale: a sibling worktree whose name extends this one's does not block the proof" 0 "$?"

  stale_lock wt-sl-proc "$(sessionless_reason 10800)"
  bash -c 'cd "$1" && exec sleep 30' _ "$EXT/wt-sl-proc" &
  SL_PROC_PID=$!
  run_sl wt-sl-proc
  assert_exit "sessionless: a process whose cwd is inside the worktree blocks the proof" 1 "$?"
  assert_contains "stale: the process refusal names the process" "$OUT" "process $SL_PROC_PID"
  kill "$SL_PROC_PID" 2>/dev/null
  wait "$SL_PROC_PID" 2>/dev/null
  run_sl wt-sl-proc
  assert_exit "stale: the worktree proves stale once that process exits" 0 "$?"

  live_tree sl-named '3 hours ago'
  registry_entry "$LIVE_CFG" sl-named "$$" sl-named "$OWN_START" "$EXT/wt-sl-named"
  run_live sl-named
  assert_exit "sessionless: a session-named lock reads live while its process runs (four-column registry)" 1 "$?"

  batch_agrees "session-less locks" "$SL_CFG" "$EXT/wt-sl-old" "$EXT/wt-sl-recent" "$EXT/wt-sl-sub" "$EXT/wt-sl-foreign"

  stale_lock wt-sl-edge "$(sessionless_reason 7140)"
  run_sl wt-sl-edge
  assert_exit "stale: a lock one minute inside the idle window is not provable" 1 "$?"

  printf '{}\n' >"$SL_CFG/projects/-proj/sl-locked.jsonl"
  chmod 000 "$SL_CFG/projects/-proj/sl-locked.jsonl"
  if [[ -r "$SL_CFG/projects/-proj/sl-locked.jsonl" ]]; then
    skip_case "unreadable-transcript fixture: chmod 000 is not enforced here (uid $(id -u))"
  else
    run_sl wt-sl-old
    assert_exit "stale: a recent transcript that cannot be read is not provable" 1 "$?"
    assert_contains "stale: the unreadable-transcript refusal says so" "$OUT" "could not be read"
  fi
  rm -f "$SL_CFG/projects/-proj/sl-locked.jsonl"
  PATH="$DARWIN_BIN:$PATH_SAVED" run_sl wt-sl-old
  assert_exit "stale: a session-less lock off Linux is not provable" 1 "$?"
else
  skip_case "live registry cases: no Linux /proc or no jq on this host"
fi

run_claim
assert_exit "no verb is usage (exit 2)" 2 "$?"
run_claim claim --repo-dir "$REPO"
assert_exit "claim without path or --all-unclaimed is usage" 2 "$?"
run_claim check-enter --repo-dir "$REPO"
assert_exit "check-enter without a path is usage" 2 "$?"
run_claim claim "$EXT/wt-plain" --repo-dir "$REPO" --session-id 'bad id'
assert_exit "whitespace session id is usage" 2 "$?"
run_claim report --repo-dir "$UNRELATED"
assert_exit "report outside a git repo is environment (exit 5)" 5 "$?"

OLD_GIT_BIN="$TEST_TMPDIR/old-git-bin"
mkdir -p "$OLD_GIT_BIN"
{
  printf '#!/usr/bin/env bash\n'
  # shellcheck disable=SC2016  # the $@ belongs to the generated stub, not here.
  printf 'case " $* " in *" worktree list "*" -z "*) echo "error: unknown switch z" >&2; exit 129 ;; esac\n'
  # shellcheck disable=SC2016
  printf 'if [[ "${1:-}" == --version ]]; then echo "git version 2.35.0"; exit 0; fi\n'
  printf 'exec %q "$@"\n' "$REAL_GIT"
} >"$OLD_GIT_BIN/git"
chmod +x "$OLD_GIT_BIN/git"
PATH="$OLD_GIT_BIN:$PATH_SAVED"
run_claim report --repo-dir "$REPO"
old_git_rc=$?
PATH="$PATH_SAVED"
assert_exit "git without worktree list -z fails closed (exit 5)" 5 "$old_git_rc"
assert_contains "the old-git failure names the floor" "$ERR" "git >= 2.36.0"
assert_contains "the old-git failure names the installed version" "$ERR" "git version 2.35.0"

git -C "$REPO" worktree add -q "$EXT/wt-s10" -b feat/s10
run_claim claim "$EXT/wt-s10" --repo-dir "$REPO" --session-id s10
run_claim check-enter "$EXT/wt-s10" --repo-dir "$REPO" --session-id s1
assert_exit "session s1 does not own a session-s10 claim" 4 "$?"

(cd "${CLAIM%/*}" && bash "${CLAIM##*/}" check-enter "$EXT/wt-s10" --repo-dir "$REPO" --session-id s1 2>/dev/null)
assert_exit "bare-name invocation still stops on a foreign claim" 4 "$?"

ROOT_REPO="$(mkrepo)" || exit 2
ROOT_DIR="$TEST_TMPDIR/wt-root"
OUTSIDE_DIR="$TEST_TMPDIR/outside-root"
mkdir -p "$ROOT_DIR" "$OUTSIDE_DIR"
git -C "$ROOT_REPO" worktree add -q "$ROOT_DIR/in-root" -b feat/in-root
git -C "$ROOT_REPO" worktree add -q "$OUTSIDE_DIR/out-root" -b feat/out-root
run_claim report --repo-dir "$ROOT_REPO" --root "$ROOT_DIR"
assert_exit "unclaimed trees still make report exit 1 with --root" 1 "$?"
assert_contains "one unclaimed outside the root, one inside, counts 1" "$ERR" \
  "1 unclaimed outside the worktree root"
run_claim report --repo-dir "$ROOT_REPO"
assert_not_contains "without --root no placement line is printed" "$ERR" "outside the worktree root"
run_claim claim --all-unclaimed --repo-dir "$ROOT_REPO" --root "$ROOT_DIR"
assert_exit "--root is refused outside report" 2 "$?"

LINK_REPO="$(mkrepo)" || exit 2
REAL_ROOT="$TEST_TMPDIR/real-root"
LINK_ROOT="$TEST_TMPDIR/link-root"
mkdir -p "$REAL_ROOT"
ln -s "$REAL_ROOT" "$LINK_ROOT"
if [[ -L "$LINK_ROOT" ]]; then
  OTHER_ROOT="$TEST_TMPDIR/other-root"
  mkdir -p "$OTHER_ROOT"
  git -C "$LINK_REPO" worktree add -q "$LINK_ROOT/sib-a" -b feat/sib-a
  git -C "$LINK_REPO" worktree add -q "$LINK_ROOT/sib-b" -b feat/sib-b
  git -C "$LINK_REPO" worktree add -q "$OTHER_ROOT/sib-c" -b feat/sib-c
  ln -s "$OTHER_ROOT/sib-c" "$REAL_ROOT/sib-c-link"
  admin="$(git -C "$LINK_REPO" rev-parse --path-format=absolute --git-common-dir)/worktrees"
  printf '%s\n' "$LINK_ROOT/sib-a/.git" >"$admin/sib-a/gitdir"
  printf '%s\n' "$LINK_ROOT/sib-b/.git" >"$admin/sib-b/gitdir"
  printf '%s\n' "$LINK_ROOT/sib-c-link/.git" >"$admin/sib-c/gitdir"
  REAL_PHYS="$(physical_dir "$REAL_ROOT")"
  OTHER_PHYS="$(physical_dir "$OTHER_ROOT")"
  run_claim report --repo-dir "$LINK_REPO"
  assert_contains "porcelain carries the symlinked spelling" "$(git -C "$LINK_REPO" worktree list --porcelain)" "$LINK_ROOT/sib-b"
  assert_contains "first sibling reports its physical path" "$OUT" "$REAL_PHYS/sib-a"
  assert_contains "second sibling, from the cached parent, reports its physical path" "$OUT" "$REAL_PHYS/sib-b"
  assert_contains "a sibling that is itself a symlink resolves to its target" "$OUT" "$OTHER_PHYS/sib-c"
  assert_not_contains "the symlinked sibling is not reused from the parent cache" "$OUT" "$REAL_PHYS/sib-c-link"
  run_claim claim "$LINK_ROOT/sib-b" --repo-dir "$LINK_REPO" --session-id link-session
  assert_exit "claim through the symlinked spelling finds the sibling" 0 "$?"
  run_claim check-enter "$REAL_ROOT/sib-b" --repo-dir "$LINK_REPO" --session-id link-session
  assert_exit "check-enter through the physical spelling sees this session's claim" 0 "$?"
else
  echo "SKIP: ln -s made no symlink on this platform; symlinked-root sibling checks not run"
fi

W5_REPO="$(mkrepo)" || exit 2
W5_ORIGIN="$TEST_TMPDIR/w5-origin.git"
git init -q --bare -b main "$W5_ORIGIN"
git -C "$W5_REPO" remote add origin "$W5_ORIGIN"
git -C "$W5_REPO" push -q -u origin main
W5_EXT="$TEST_TMPDIR/w5-ext"
mkdir -p "$W5_EXT"
W5_EXT_PHYS="$(physical_dir "$W5_EXT")"

git -C "$W5_REPO" worktree add -q "$W5_EXT/wt-manual" -b feat/manual
git -C "$W5_REPO" worktree lock "$W5_EXT/wt-manual"

run_claim report --repo-dir "$W5_REPO"
assert_exit "report: reasonless lock alone exits 0 (exit 1 is UNCLAIMED only)" 0 "$?"
assert_contains "report: emits LOCKED_NO_REASON<TAB><path>" "$OUT" $'LOCKED_NO_REASON\t'"$W5_EXT_PHYS/wt-manual"
assert_not_contains "report: reasonless lock is not UNCLAIMED" "$OUT" $'UNCLAIMED\t'"$W5_EXT_PHYS/wt-manual"

run_claim claim "$W5_EXT/wt-manual" --repo-dir "$W5_REPO" --session-id s-manual
assert_exit "claim: reasonless manual lock is EX_FOREIGN (4)" 4 "$?"

run_claim check-enter "$W5_EXT/wt-manual" --repo-dir "$W5_REPO" --session-id s-manual
assert_exit "check-enter: reasonless manual lock is EX_FOREIGN (4), not 3" 4 "$?"

run_claim release "$W5_EXT/wt-manual" --repo-dir "$W5_REPO" --session-id s-manual
assert_exit "release: reasonless manual lock is EX_FOREIGN (4), not 0" 4 "$?"
assert_contains "release: refused release leaves reasonless lock intact" \
  "$(git -C "$W5_REPO" worktree list --porcelain | awk -v RS= '/wt-manual/')" "locked"

run_claim handover "$W5_EXT/wt-manual" --repo-dir "$W5_REPO" --session-id s-manual --to s-new
assert_exit "handover: reasonless manual lock is EX_FOREIGN (4)" 4 "$?"

git -C "$W5_REPO" worktree add -q "$W5_EXT/wt-gone" -b feat/gone-branch
git -C "$W5_EXT/wt-gone" push -q -u origin feat/gone-branch
git -C "$W5_ORIGIN" branch -D feat/gone-branch >/dev/null 2>&1
git -C "$W5_REPO" fetch -q --prune origin

git -C "$W5_REPO" worktree add -q "$W5_EXT/wt-active" -b feat/active-branch

run_claim report --repo-dir "$W5_REPO"
assert_exit "report: exits 1 when unlocked trees exist alongside reasonless lock" 1 "$?"
assert_contains "report: still lists LOCKED_NO_REASON alongside UNCLAIMED" "$OUT" $'LOCKED_NO_REASON\t'"$W5_EXT_PHYS/wt-manual"

run_claim claim --all-unclaimed --repo-dir "$W5_REPO" --session-id s-batch
assert_exit "--all-unclaimed skips reasonless and [gone] cleanly (exit 0)" 0 "$?"
assert_contains "--all-unclaimed locks active unlocked worktree" \
  "$(git -C "$W5_REPO" worktree list --porcelain | awk -v RS= '/wt-active/')" "session s-batch since"
assert_not_contains "--all-unclaimed skips [gone] branch by default" \
  "$(git -C "$W5_REPO" worktree list --porcelain | awk -v RS= '/wt-gone/')" "locked"

run_claim claim --all-unclaimed --include-gone --repo-dir "$W5_REPO" --session-id s-batch
assert_exit "--all-unclaimed --include-gone locks [gone] branch (exit 0)" 0 "$?"
assert_contains "--include-gone locks the [gone] branch" \
  "$(git -C "$W5_REPO" worktree list --porcelain | awk -v RS= '/wt-gone/')" "session s-batch since"

run_claim handover "$W5_EXT/wt-gone" --repo-dir "$W5_REPO" --session-id s-batch --to s-next
assert_exit "handover of a [gone] branch releases instead (exit 0)" 0 "$?"
assert_contains "handover names the [gone] release" "$OUT" "is [gone] upstream"
assert_not_contains "handover leaves the [gone] tree unlocked" \
  "$(git -C "$W5_REPO" worktree list --porcelain | awk -v RS= '/wt-gone/')" "locked"

git -C "$W5_REPO" worktree lock --reason "$(stale_reason tk-gone-old)" "$W5_EXT/wt-gone"
TAKE_REPO="$W5_REPO" run_take "$W5_EXT/wt-gone" --session-id tk-gone-new
assert_exit "take: a stale claim on a [gone] branch is replaced (exit 0)" 0 "$?"
assert_contains "take: the [gone] takeover names the [gone] branch" "$ERR" "is [gone] upstream"
assert_contains "take: the [gone] takeover locks the tree for this session" \
  "$(git -C "$W5_REPO" worktree list --porcelain | awk -v RS= '/wt-gone/')" "session tk-gone-new since"

run_claim report --include-gone --repo-dir "$W5_REPO"
assert_exit "--include-gone outside claim is usage (exit 2)" 2 "$?"

[[ $FAILED -eq 0 ]] || exit 1
