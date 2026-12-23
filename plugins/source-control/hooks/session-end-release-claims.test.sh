#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$SCRIPT_DIR/session-end-release-claims.sh"

FAILED=0
CASE_NUM=0
# shellcheck source=../scripts/test-helpers.sh
source "$SCRIPT_DIR/../scripts/test-helpers.sh"

command -v git >/dev/null 2>&1 || skip_suite "git not available"
command -v jq >/dev/null 2>&1 || skip_suite "jq not available (the hook itself fails open without it)"

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
FAKE_HOME="$TEST_TMPDIR/home"
ROOT="$TEST_TMPDIR/root"
mkdir -p "$FAKE_HOME" "$ROOT"
GLOBAL_CFG="$FAKE_HOME/.gitconfig"
git config --file "$GLOBAL_CFG" worktreeroot.path "$ROOT"

reason() {
  printf 'worktree-claim.sh: lane active on testhost session %s since 2026-11-01T00:00:00Z; unlock when the owning lane is done' "$1"
}
stanza() {
  git -C "$1" worktree list --porcelain | awk -v RS= -v p="$2" 'index($0, p)'
}
run() {
  local cwd="$1" sid="$2" payload
  local -a envs=()
  shift 2
  while (($#)) && [[ "$1" != -- ]]; do
    envs+=("$1")
    shift
  done
  (($#)) && shift
  payload=$(jq -n --arg cwd "$cwd" --arg sid "$sid" \
    '{session_id:$sid,cwd:$cwd,hook_event_name:"SessionEnd",reason:"other"}')
  OUT=$(cd "${RUN_PWD:-$TEST_TMPDIR}" && env -u CLAUDE_PLUGIN_OPTION_SESSION_END_RELEASE_CLAIMS_ENABLED \
    -u CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT -u CLAUDE_PLUGIN_DATA HOME="$FAKE_HOME" GIT_CONFIG_GLOBAL="$GLOBAL_CFG" ${envs[@]+"${envs[@]}"} bash "$HOOK" "$@" <<<"$payload" 2>&1)
  RC=$?
}

CWD_REPO="$(mkrepo)" || exit 2
OTHER_REPO="$(mkrepo)" || exit 2
OUTSIDE="$TEST_TMPDIR/outside"
mkdir -p "$OUTSIDE"

git -C "$CWD_REPO" worktree add -q "$OUTSIDE/mine-cwd" -b feat/mine-cwd
git -C "$CWD_REPO" worktree lock --reason "$(reason sess-end)" "$OUTSIDE/mine-cwd"
git -C "$OTHER_REPO" worktree add -q "$ROOT/mine-root" -b feat/mine-root
git -C "$OTHER_REPO" worktree lock --reason "$(reason sess-end)" "$ROOT/mine-root"
git -C "$OTHER_REPO" worktree add -q "$ROOT/mine-gone" -b feat/mine-gone
git -C "$OTHER_REPO" worktree lock --reason "$(reason sess-end)" "$ROOT/mine-gone"
rm -rf "${ROOT:?}/mine-gone"
git -C "$OTHER_REPO" worktree add -q "$ROOT/foreign" -b feat/foreign
git -C "$OTHER_REPO" worktree lock --reason "$(reason sess-other)" "$ROOT/foreign"
git -C "$OTHER_REPO" worktree add -q "$ROOT/prefix" -b feat/prefix
git -C "$OTHER_REPO" worktree lock --reason "$(reason sess-end-2)" "$ROOT/prefix"
git -C "$OTHER_REPO" worktree add -q "$ROOT/manual" -b feat/manual
git -C "$OTHER_REPO" worktree lock "$ROOT/manual"

(
  # shellcheck source=../scripts/lib/worktree-facts.sh
  source "$SCRIPT_DIR/../scripts/lib/worktree-facts.sh"
  worktree_claim_guard "$CWD_REPO" || exit 1
  run "$CWD_REPO" sess-end 8>&-
  [[ "$(stanza "$CWD_REPO" mine-cwd)" == *"session sess-end since"* ]]
)
assert_exit "a concurrent claim change keeps the ending session from unlocking the tree" 0 "$?"

run "$CWD_REPO" sess-end
assert_exit "the hook exits 0" 0 "$RC"
assert_silent "a clean release prints nothing" "$OUT"
assert_not_contains "the session's claim in the cwd repository is released" "$(stanza "$CWD_REPO" mine-cwd)" "locked"
assert_not_contains "the session's claim under a configured root is released" "$(stanza "$OTHER_REPO" mine-root)" "locked"
assert_not_contains "the session's claim on a worktree whose directory is gone is released" "$(stanza "$OTHER_REPO" mine-gone)" "locked"
assert_contains "another session's claim stays" "$(stanza "$OTHER_REPO" foreign)" "session sess-other since"
assert_contains "a session id sharing the prefix keeps its claim" "$(stanza "$OTHER_REPO" prefix)" "session sess-end-2 since"
assert_contains "a manual reasonless lock stays" "$(stanza "$OTHER_REPO" manual)" "locked"

git -C "$OTHER_REPO" worktree lock --reason "$(reason sess-end)" "$ROOT/mine-root"
run "$CWD_REPO" 'bad id;rm'
assert_exit "an invalid session id is a no-op" 0 "$RC"
assert_contains "an invalid session id releases nothing" "$(stanza "$OTHER_REPO" mine-root)" "session sess-end since"

OPTION_ROOT="$TEST_TMPDIR/option-root"
DATA_DIR="$TEST_TMPDIR/plugin-data"
mkdir -p "$OPTION_ROOT" "$DATA_DIR/worktrees"
OPT_REPO="$(mkrepo)" || exit 2
git -C "$OPT_REPO" worktree add -q "$OPTION_ROOT/mine-option" -b feat/mine-option
git -C "$OPT_REPO" worktree lock --reason "$(reason sess-roots)" "$OPTION_ROOT/mine-option"
DATA_REPO="$(mkrepo)" || exit 2
git -C "$DATA_REPO" worktree add -q "$DATA_DIR/worktrees/mine-data" -b feat/mine-data
git -C "$DATA_REPO" worktree lock --reason "$(reason sess-roots)" "$DATA_DIR/worktrees/mine-data"

run "$CWD_REPO" sess-roots
assert_contains "without the plugin root sources the option-root claim is out of reach" "$(stanza "$OPT_REPO" mine-option)" "session sess-roots since"
run "$CWD_REPO" sess-roots CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$OPTION_ROOT" CLAUDE_PLUGIN_DATA="$DATA_DIR"
assert_exit "the hook exits 0 with plugin root sources" 0 "$RC"
assert_not_contains "the claim under the worktree_root plugin option is released" "$(stanza "$OPT_REPO" mine-option)" "locked"
assert_not_contains "the claim under the plugin-data default root is released" "$(stanza "$DATA_REPO" mine-data)" "locked"

git -C "$OPT_REPO" worktree lock --reason "$(reason sess-roots)" "$OPTION_ROOT/mine-option"
# shellcheck disable=SC2016  # the unexpanded placeholder is the input under test
run "$CWD_REPO" sess-roots CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT='${user_config.worktree_root}'
assert_contains "an unexpanded worktree_root placeholder scans nothing" "$(stanza "$OPT_REPO" mine-option)" "session sess-roots since"

run "$CWD_REPO" sess-end CLAUDE_PLUGIN_OPTION_SESSION_END_RELEASE_CLAIMS_ENABLED=false
assert_exit "the disabled hook exits 0" 0 "$RC"
assert_contains "the disabled hook releases nothing" "$(stanza "$OTHER_REPO" mine-root)" "session sess-end since"

for name in 'quote"and\Xdir' $'tab\there'; do
  ESC_DIR="$TEST_TMPDIR/$name"
  git init -q "$ESC_DIR"
  git -C "$ESC_DIR" commit -q --allow-empty -m init
  ESC_WT="$OUTSIDE/esc-${#name}"
  git -C "$ESC_DIR" worktree add -q "$ESC_WT" -b feat/esc
  git -C "$ESC_DIR" worktree lock --reason "$(reason sess-esc)" "$ESC_WT"
  run "$ESC_DIR" sess-esc
  assert_not_contains "a claim in a cwd whose JSON escapes the path ($(printf '%q' "$name")) is released" "$(stanza "$ESC_DIR" "esc-${#name}")" "locked"
done

WALK_REPO="$(mkrepo)" || exit 2
git -C "$WALK_REPO" worktree add -q "$OUTSIDE/walk-cwd" -b feat/walk-cwd
git -C "$WALK_REPO" worktree add -q "$OUTSIDE/walk-claimed" -b feat/walk-claimed
git -C "$WALK_REPO" worktree lock --reason "$(reason sess-walk)" "$OUTSIDE/walk-claimed"
mkdir -p "$OUTSIDE/walk-cwd/deep/dir"
run "$OUTSIDE/walk-cwd/deep/dir" sess-walk
assert_not_contains "a claim reached only through a linked worktree's cwd subdirectory is released" "$(stanza "$WALK_REPO" walk-claimed)" "locked"

TILDE_ROOT="$FAKE_HOME/tilde-root"
LEGACY_ROOT="$TEST_TMPDIR/legacy-root"
mkdir -p "$TILDE_ROOT" "$LEGACY_ROOT"
# shellcheck disable=SC2088  # the literal ~ is the config value under test
git config --file "$FAKE_HOME/tilde.inc" worktreeroot.path '~/tilde-root'
git config --file "$FAKE_HOME/legacy.inc" melodic.worktreeroot "$LEGACY_ROOT"
git config --file "$GLOBAL_CFG" --add include.path tilde.inc
git config --file "$GLOBAL_CFG" --add include.path "$FAKE_HOME/legacy.inc"
INC_REPO="$(mkrepo)" || exit 2
git -C "$INC_REPO" worktree add -q "$TILDE_ROOT/mine-tilde" -b feat/mine-tilde
git -C "$INC_REPO" worktree lock --reason "$(reason sess-inc)" "$TILDE_ROOT/mine-tilde"
git -C "$INC_REPO" worktree add -q "$LEGACY_ROOT/mine-legacy" -b feat/mine-legacy
git -C "$INC_REPO" worktree lock --reason "$(reason sess-inc)" "$LEGACY_ROOT/mine-legacy"
run "$CWD_REPO" sess-inc
assert_not_contains "a claim under a ~ root from an included file is released" "$(stanza "$INC_REPO" mine-tilde)" "locked"
assert_not_contains "a claim under a legacy-key root from an included file is released" "$(stanza "$INC_REPO" mine-legacy)" "locked"

ORDER_A="$TEST_TMPDIR/order-a" ORDER_B="$TEST_TMPDIR/order-b" OPT_ROOT="$TEST_TMPDIR/opt-root"
mkdir -p "$ORDER_A" "$ORDER_B" "$OPT_ROOT"
git config --file "$FAKE_HOME/a.inc" worktreeroot.path "$ORDER_A"
git config --file "$FAKE_HOME/b.inc" include.path a.inc
git config --file "$FAKE_HOME/b.inc" --add worktreeroot.path "$ORDER_B"
git config --file "$GLOBAL_CFG" --add include.path b.inc
git config --file "$GLOBAL_CFG" --add include.path a.inc
git config --file "$FAKE_HOME/opt.inc" worktreeroot.path ":(optional)$OPT_ROOT"
git config --file "$GLOBAL_CFG" --add include.path opt.inc
ORDER_REPO="$(mkrepo)" || exit 2
for wt in "$ORDER_B/mine-b" "$OPT_ROOT/mine-opt"; do
  git -C "$ORDER_REPO" worktree add -q "$wt" -b "feat/${wt##*/}"
  git -C "$ORDER_REPO" worktree lock --reason "$(reason sess-order)" "$wt"
done
run "$CWD_REPO" sess-order
assert_not_contains "a root an included file sets after its own include is honored" "$(stanza "$ORDER_REPO" mine-b)" "locked"
assert_not_contains "a :(optional) root value is honored" "$(stanza "$ORDER_REPO" mine-opt)" "locked"

BARE="$TEST_TMPDIR/bare.git"
BARE_SEED="$(mkrepo)" || exit 2
git clone -q --bare "$BARE_SEED" "$BARE"
git -C "$BARE" worktree add -q "$OUTSIDE/bare-claimed" -b feat/bare-claimed
git -C "$BARE" worktree lock --reason "$(reason sess-bare)" "$OUTSIDE/bare-claimed"
run "$BARE" sess-bare
assert_not_contains "a claim in a bare repository that is the cwd is released" "$(stanza "$BARE" bare-claimed)" "locked"

SHIM="$TEST_TMPDIR/shim"
mkdir -p "$SHIM"
for tool in git realpath; do
  real=$(command -v "$tool") || continue
  # shellcheck disable=SC2016  # $SPAWN_LOG and $@ expand when the shim runs
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" %s >>"$SPAWN_LOG"\nexec %q "$@"\n' "$tool" "$real" >"$SHIM/$tool"
  chmod +x "$SHIM/$tool"
done
spawns_with_lines() {
  local n="$1" i
  cp "$GLOBAL_CFG" "$TEST_TMPDIR/grown.gitconfig"
  for ((i = 0; i < n; i++)); do
    git config --file "$TEST_TMPDIR/grown.gitconfig" --add "pad.k$i" v
  done
  : >"$TEST_TMPDIR/spawn.log"
  run "$CWD_REPO" sess-none GIT_CONFIG_GLOBAL="$TEST_TMPDIR/grown.gitconfig" \
    PATH="$SHIM:$PATH" SPAWN_LOG="$TEST_TMPDIR/spawn.log"
  wc -l <"$TEST_TMPDIR/spawn.log" | tr -d ' '
}
SPAWNS_1X=$(spawns_with_lines 64)
SPAWNS_4X=$(spawns_with_lines 256)
assert_eq "git and realpath runs stay flat as config lines grow fourfold" "$SPAWNS_1X" "$SPAWNS_4X"
if ((SPAWNS_1X <= 3)); then
  pass "the no-claim path runs at most 3 git and realpath processes ($SPAWNS_1X)"
else
  fail "the no-claim path runs at most 3 git and realpath processes" "<= 3" "$SPAWNS_1X"
fi

CACHE_DATA="$TEST_TMPDIR/cache-data"
CACHE_FILE="$CACHE_DATA/session-end-roots.${TEST_TMPDIR//[^A-Za-z0-9._-]/_}.cache"
mkdir -p "$CACHE_DATA/worktrees"
cached_spawns() {
  : >"$TEST_TMPDIR/spawn.log"
  run "$CWD_REPO" "$1" CLAUDE_PLUGIN_DATA="$CACHE_DATA" PATH="$SHIM:$PATH" SPAWN_LOG="$TEST_TMPDIR/spawn.log"
  wc -l <"$TEST_TMPDIR/spawn.log" | tr -d ' '
}
FIRST=$(cached_spawns sess-none)
assert_file_exists "a fire with a plugin data dir writes the roots cache" "$CACHE_FILE"
assert_eq "a fire on a fresh roots cache runs no git or realpath" "0" "$(cached_spawns sess-none)"
if ((FIRST > 0)); then pass "the fire that builds the cache resolves roots ($FIRST processes)"; else fail "the fire that builds the cache resolves roots" "> 0" "$FIRST"; fi

mkdir -p "$TEST_TMPDIR/other-pwd"
RUN_PWD="$TEST_TMPDIR/other-pwd" run "$CWD_REPO" sess-none CLAUDE_PLUGIN_DATA="$CACHE_DATA"
assert_file_exists "a fire from another folder writes that folder's own roots cache" \
  "$CACHE_DATA/session-end-roots.${TEST_TMPDIR//[^A-Za-z0-9._-]/_}_other-pwd.cache"
assert_eq "a fire from another folder leaves this folder's roots cache in use" "0" "$(cached_spawns sess-none)"

set_cache_age() {
  local now
  printf -v now '%(%s)T' -1
  sed "s/^T\t.*/T\t$((now - $1))/" "$CACHE_FILE" >"$CACHE_FILE.aged" && mv "$CACHE_FILE.aged" "$CACHE_FILE"
}
set_cache_age 7200
assert_eq "a roots cache written two hours ago is still used" "0" "$(cached_spawns sess-none)"
set_cache_age 86401
if (($(cached_spawns sess-none) > 0)); then pass "a roots cache older than a day is rebuilt"; else fail "a roots cache older than a day is rebuilt" "> 0" "0"; fi

printf 'K\tv1\nT\t1\nE\n' >"$CACHE_DATA/session-end-roots.expired.cache"
printf 'K\tv1\nT\t%(%s)T\nE\n' -1 >"$CACHE_DATA/session-end-roots.fresh.cache"
printf 'K\tv1\nT\t1\n' >"$CACHE_DATA/session-end-roots.abandoned.cache.99.tmp"
set_cache_age 86401
cached_spawns sess-none >/dev/null
assert_file_absent "a rebuild removes another folder's roots cache older than a day" "$CACHE_DATA/session-end-roots.expired.cache"
assert_file_exists "a rebuild keeps another folder's roots cache younger than a day" "$CACHE_DATA/session-end-roots.fresh.cache"
assert_file_absent "a rebuild removes an abandoned cache temp file older than a day" "$CACHE_DATA/session-end-roots.abandoned.cache.99.tmp"
TMP_LEFT=("$CACHE_DATA"/*.tmp)
assert_eq "a rebuild leaves no temp file of its own" "$CACHE_DATA/*.tmp" "${TMP_LEFT[0]}"

NEW_ROOT="$TEST_TMPDIR/new-root"
mkdir -p "$NEW_ROOT"
NEW_REPO="$(mkrepo)" || exit 2
git -C "$NEW_REPO" worktree add -q "$NEW_ROOT/mine-new" -b feat/mine-new
git -C "$NEW_REPO" worktree lock --reason "$(reason sess-cache)" "$NEW_ROOT/mine-new"
touch -t 200001010000 "$CACHE_FILE"
git config --file "$FAKE_HOME/new.inc" worktreeroot.path "$NEW_ROOT"
git config --file "$GLOBAL_CFG" --add include.path new.inc
run "$CWD_REPO" sess-cache CLAUDE_PLUGIN_DATA="$CACHE_DATA"
assert_not_contains "a config edit after the cache was written invalidates it, so the new root's claim is released" "$(stanza "$NEW_REPO" mine-new)" "locked"

git -C "$NEW_REPO" worktree lock --reason "$(reason sess-cache)" "$NEW_ROOT/mine-new"
grep -v '^E$' "$CACHE_FILE" | grep -v "^R" >"$CACHE_FILE.cut"
mv "$CACHE_FILE.cut" "$CACHE_FILE"
run "$CWD_REPO" sess-cache CLAUDE_PLUGIN_DATA="$CACHE_DATA"
assert_not_contains "a cache without its end marker is ignored and the roots are resolved again" "$(stanza "$NEW_REPO" mine-new)" "locked"

LINK_A="$TEST_TMPDIR/link-a" LINK_B="$TEST_TMPDIR/link-b"
mkdir -p "$LINK_A" "$LINK_B"
git config --file "$FAKE_HOME/a-target.inc" worktreeroot.path "$LINK_A"
git config --file "$FAKE_HOME/b-target.inc" worktreeroot.path "$LINK_B"
ln -s a-target.inc "$FAKE_HOME/active.inc"
git config --file "$GLOBAL_CFG" --add include.path active.inc
run "$CWD_REPO" sess-none CLAUDE_PLUGIN_DATA="$CACHE_DATA"
LINK_REPO="$(mkrepo)" || exit 2
git -C "$LINK_REPO" worktree add -q "$LINK_B/mine-link" -b feat/mine-link
git -C "$LINK_REPO" worktree lock --reason "$(reason sess-link)" "$LINK_B/mine-link"
ln -sfn b-target.inc "$FAKE_HOME/active.inc"
run "$CWD_REPO" sess-link CLAUDE_PLUGIN_DATA="$CACHE_DATA"
assert_not_contains "retargeting a symlinked include invalidates the cache, so the new root's claim is released" "$(stanza "$LINK_REPO" mine-link)" "locked"

WARM_DATA="$TEST_TMPDIR/warm-data"
mkdir -p "$WARM_DATA/worktrees"
WARM_REPO="$(mkrepo)" || exit 2
git -C "$WARM_REPO" worktree add -q "$LINK_B/mine-warm" -b feat/mine-warm
git -C "$WARM_REPO" worktree lock --reason "$(reason sess-warm)" "$LINK_B/mine-warm"
: >"$TEST_TMPDIR/spawn.log"
run "$CWD_REPO" sess-warm CLAUDE_PLUGIN_DATA="$WARM_DATA" PATH="$SHIM:$PATH" SPAWN_LOG="$TEST_TMPDIR/spawn.log" -- --warm-roots
assert_exit "--warm-roots exits 0" 0 "$RC"
assert_file_exists "--warm-roots writes the roots cache" \
  "$WARM_DATA/session-end-roots.${TEST_TMPDIR//[^A-Za-z0-9._-]/_}.cache"
assert_contains "--warm-roots releases no claim" "$(stanza "$WARM_REPO" mine-warm)" "session sess-warm since"
: >"$TEST_TMPDIR/spawn.log"
run "$CWD_REPO" sess-none CLAUDE_PLUGIN_DATA="$WARM_DATA" PATH="$SHIM:$PATH" SPAWN_LOG="$TEST_TMPDIR/spawn.log"
assert_eq "a no-claim exit after --warm-roots runs no git or realpath" "0" "$(wc -l <"$TEST_TMPDIR/spawn.log" | tr -d ' ')"
run "$CWD_REPO" sess-warm CLAUDE_PLUGIN_DATA="$WARM_DATA"
assert_not_contains "the exit after --warm-roots releases the session's claim" "$(stanza "$WARM_REPO" mine-warm)" "locked"
: >"$TEST_TMPDIR/spawn.log"
run "$CWD_REPO" sess-warm PATH="$SHIM:$PATH" SPAWN_LOG="$TEST_TMPDIR/spawn.log" -- --warm-roots
assert_exit "--warm-roots without a plugin data dir exits 0" 0 "$RC"
assert_eq "--warm-roots without a plugin data dir runs no git or realpath" "0" "$(wc -l <"$TEST_TMPDIR/spawn.log" | tr -d ' ')"

[[ $FAILED -eq 0 ]] || exit 1
