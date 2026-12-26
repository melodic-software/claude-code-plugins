#!/usr/bin/env bash
# test-scope: plugins/source-control/hooks/hooks.json plugins/source-control/hooks/*.sh lib/hook-bash-parse.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$SCRIPT_DIR/worktree-add-containment-gate.sh"

FAILED=0
CASE_NUM=0
# shellcheck source=../scripts/test-helpers.sh
source "$SCRIPT_DIR/../scripts/test-helpers.sh"

command -v git >/dev/null 2>&1 || skip_suite "git not available"
command -v jq >/dev/null 2>&1 || skip_suite "jq not available (the hook itself fails open without it)"

TEST_TMPDIR="$(native_mktemp_dir)" || exit 2
UNRELATED="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR" "$UNRELATED"' EXIT
[[ "$TEST_TMPDIR" != *[[:space:]]* ]] || skip_suite "temp root contains whitespace; fixture commands interpolate paths unquoted"

mkrepo() {
  local repo
  repo="$(mktemp -d "$TEST_TMPDIR/repoXXXXXX")" || exit 2
  git -C "$repo" init -q -b main >/dev/null 2>&1
  printf '%s' "$repo"
}

REPO="$(mkrepo)" || exit 2
EXT="$TEST_TMPDIR/external"
mkdir -p "$EXT"

RC=0
ERR=""
run() {
  local cwd="$1" cmd="$2"
  shift 2
  local payload
  if [[ -n "$cwd" ]]; then
    payload=$(jq -n --arg cwd "$cwd" --arg cmd "$cmd" \
      '{session_id:"test",cwd:$cwd,tool_name:"Bash",tool_input:{command:$cmd}}')
  else
    payload=$(jq -n --arg cmd "$cmd" \
      '{session_id:"test",tool_name:"Bash",tool_input:{command:$cmd}}')
  fi
  ERR=$(cd "$UNRELATED" && env -u CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT -u CLAUDE_PLUGIN_DATA \
    -u CLAUDE_PLUGIN_OPTION_WORKTREE_ADD_CONTAINMENT_GATE_ENABLED \
    "$@" bash "$HOOK" <<<"$payload" 2>&1 >/dev/null)
  RC=$?
}

assert_allow() {
  local label="$1" cwd="$2" cmd="$3"
  shift 3
  run "$cwd" "$cmd" "$@"
  assert_exit "$label" 0 "$RC"
}
assert_block() {
  local label="$1" cwd="$2" cmd="$3"
  shift 3
  run "$cwd" "$cmd" "$@"
  assert_exit "$label" 2 "$RC"
}

assert_allow "a non-git command passes" "$REPO" "echo hello"
assert_allow "a git command that is not worktree passes" "$REPO" "git status"
assert_allow "git worktree list passes (not add)" "$REPO" "git worktree list"
assert_allow "git worktree remove passes (not add)" "$REPO" "git worktree remove wt"
assert_allow "echo naming git worktree add is not a git call" "$REPO" \
  "echo git worktree add $REPO/wt"

assert_allow "an external absolute target passes silently" "$REPO" \
  "git worktree add $EXT/wt-ok -b feat/ok"
run "$REPO" "git worktree add $EXT/wt-quiet -b feat/quiet"
assert_silent "a conforming target produces no advisory (anti-noise, #2611)" "$ERR"

assert_block "an absolute target inside the repo blocks" "$REPO" \
  "git worktree add $REPO/wt-nested"
assert_block "a relative target resolves against the payload cwd and blocks" "$REPO" \
  "git worktree add wt-rel"
assert_allow "a relative target with NO payload cwd passes (unresolvable)" "" \
  "git worktree add wt-nobase"
assert_block "a target under .git blocks as a git directory" "$REPO" \
  "git worktree add $REPO/.git/wt-in-gitdir"

BARE="$TEST_TMPDIR/bare.git"
git init -q --bare "$BARE" >/dev/null 2>&1
assert_block "a target inside a bare repository blocks" "$UNRELATED" \
  "git worktree add $BARE/wt-in-bare"

assert_block "'..' after a nonexistent component still blocks" "$UNRELATED" \
  "git worktree add $TEST_TMPDIR/nope/../${REPO##*/}/wt-dotdot"

assert_block "a leading ~/ target expands to HOME and blocks inside the repo" "$UNRELATED" \
  "git worktree add ~/wt-tilde" HOME="$REPO"

assert_block "git -C <repo> with a relative target blocks" "$UNRELATED" \
  "git -C $REPO worktree add wt-dash-c"
assert_allow "git -C <repo> with an external absolute target passes" "$REPO" \
  "git -C $REPO worktree add $EXT/wt-dash-c-ok"
assert_block "cumulative -C hops compose (git -C a -C b)" "$UNRELATED" \
  "git -C $TEST_TMPDIR -C ${REPO##*/} worktree add wt-two-hops"
assert_block "env -C <repo> wrapper chdir composes into the base" "$UNRELATED" \
  "env -C $REPO git worktree add wt-env-c"
assert_block "a later && segment is still judged" "$REPO" \
  "git status && git worktree add wt-seg"

assert_allow "a zsh glob before an external target passes" "$REPO" \
  "ls *(N); git worktree add $EXT/wt-zsh"
assert_block "a zsh glob before a target inside the repo still blocks" "$REPO" \
  "ls *(N); git worktree add $REPO/wt-zsh"
assert_block "a worktree add inside a zsh expansion still blocks" "$REPO" \
  "echo \${(f)\$(git worktree add $REPO/wt-zsh)}"
assert_block "a zsh-only word as the target is refused" "$REPO" \
  'git worktree add ${=WT}'

assert_allow "a \$VAR target is dynamic — allow" "$REPO" \
  'git worktree add $WT_DIR/wt'
assert_allow "a command-substitution target is dynamic — allow" "$REPO" \
  'git worktree add $(mktemp -d)/wt'
assert_allow "a dynamic -C value poisons the base — allow" "$REPO" \
  'git -C $SOMEWHERE worktree add wt'
assert_allow "a segment after cd is unjudgeable — allow" "$REPO" \
  "cd $TEST_TMPDIR && git worktree add wt-after-cd"
assert_allow "pushd relocates like cd — allow" "$REPO" \
  "pushd $TEST_TMPDIR && git worktree add wt-after-pushd"

assert_block "-b <branch> is consumed; the path after it is the target" "$REPO" \
  "git worktree add -b feat/x $REPO/wt-after-b"
assert_allow "-b <branch> with an external target passes" "$REPO" \
  "git worktree add -b feat/x $EXT/wt-after-b-ok"
assert_block "boolean options are stepped over" "$REPO" \
  "git worktree add --detach --quiet $REPO/wt-bools"
assert_block "-- ends option parsing; the next word is the target" "$REPO" \
  "git worktree add -- $REPO/wt-ddash"

run "$REPO" "git worktree add $REPO/wt-msg"
assert_contains "the block message names the resolved target" "$ERR" "$REPO/wt-msg"
assert_contains "the block message names what encloses it" "$ERR" "is inside a git working tree"
assert_contains "the block message points at the skill alternative" "$ERR" "worktree create"
assert_not_contains "the block message does not offer the model its kill switch" "$ERR" \
  "worktree_add_containment_gate_enabled"
assert_contains "with nothing configured, the remedy is the git config key" "$ERR" \
  "git config --global worktreeroot.path"

KEYREPO="$(mkrepo)" || exit 2
git -C "$KEYREPO" config worktreeroot.path "$TEST_TMPDIR/key-root"
run "$KEYREPO" "git worktree add $KEYREPO/wt-keyed"
assert_exit "a keyed repo still blocks the nested target" 2 "$RC"
assert_contains "the message names the git-key root" "$ERR" "$TEST_TMPDIR/key-root"

run "$REPO" "git worktree add $REPO/wt-opt" \
  CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$TEST_TMPDIR/option-root"
assert_contains "absent the key, the message names the plugin-option root" "$ERR" \
  "$TEST_TMPDIR/option-root"
run "$KEYREPO" "git worktree add $KEYREPO/wt-keybeatsopt" \
  CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$TEST_TMPDIR/option-root"
assert_contains "the key outranks the plugin option in the message" "$ERR" \
  "$TEST_TMPDIR/key-root"
assert_not_contains "the outranked option root is not the named remedy" "$ERR" \
  "$TEST_TMPDIR/option-root"

LEGACYREPO="$(mkrepo)" || exit 2
git -C "$LEGACYREPO" config melodic.worktreeroot "$TEST_TMPDIR/legacy-root"
run "$LEGACYREPO" "git worktree add $LEGACYREPO/wt-legacy"
assert_exit "a retired-alias repo still blocks the nested target" 2 "$RC"
assert_contains "the message names the git-key root" "$ERR" \
  "$TEST_TMPDIR/legacy-root"
legacy_rewritten=$(git -C "$LEGACYREPO" config --get --type=path worktreeroot.path)
assert_eq "the containment gate rewrote worktreeroot.path" \
  "$TEST_TMPDIR/legacy-root" "$legacy_rewritten"
legacy_left_rc=0
git -C "$LEGACYREPO" config --get melodic.worktreeroot >/dev/null 2>&1 || legacy_left_rc=$?
assert_exit "the containment gate unset the retired alias" 1 "$legacy_left_rc"

EMPTYLAST="$(mkrepo)" || exit 2
git -C "$EMPTYLAST" config --add worktreeroot.path "$TEST_TMPDIR/first-root"
git -C "$EMPTYLAST" config --add worktreeroot.path ""
run "$EMPTYLAST" "git worktree add $EMPTYLAST/wt-empty-last" \
  CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT="$TEST_TMPDIR/option-root"
assert_exit "an empty last worktreeroot value still blocks the nested target" 2 "$RC"
assert_not_contains "an empty last worktreeroot value is not the preceding path" \
  "$ERR" "$TEST_TMPDIR/first-root"
assert_contains "an empty last worktreeroot value falls through to the plugin option" \
  "$ERR" "$TEST_TMPDIR/option-root"

run "$REPO" "git worktree add $REPO/wt-token" \
  CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT='${user_config.worktree_root}'
assert_exit "an unexpanded option placeholder still blocks" 2 "$RC"
assert_not_contains "an unexpanded placeholder is never recommended as the root" "$ERR" \
  'user_config'

assert_allow "disabled by the kill switch, a nested target passes" "$REPO" \
  "git worktree add $REPO/wt-disabled" \
  CLAUDE_PLUGIN_OPTION_WORKTREE_ADD_CONTAINMENT_GATE_ENABLED=false

assert_file_absent "no worktree materialized by any blocked case" "$REPO/wt-nested/.git"

HOOKS_JSON="$SCRIPT_DIR/hooks.json"
BPS_MAX=$(sed -n 's/^HOOK_BPS_TIMEOUT_MAX=\([0-9]*\)$/\1/p' "$SCRIPT_DIR/hook-bash-parse.sh")
if [[ "$BPS_MAX" =~ ^[1-9][0-9]*$ ]]; then
  pass "hook-bash-parse.sh declares HOOK_BPS_TIMEOUT_MAX ($BPS_MAX s)"
else
  _fail_with "hook-bash-parse.sh declares HOOK_BPS_TIMEOUT_MAX" "got '$BPS_MAX'"
fi
BPS_FN=$(sed -n '/^hook::_bps_shfmt_to() {$/,/^}$/p' "$SCRIPT_DIR/hook-bash-parse.sh")
BPS_READS=$(grep -cE '(shfmt|"\$__hu_bs_sh") -ln (bash|zsh)' <<<"$BPS_FN")
BPS_SHARED=$(grep -cF '(timeout "$__hu_bs_left")' <<<"$BPS_FN")
BPS_BOUNDS=$((BPS_READS - BPS_SHARED))
if ((BPS_READS > 0 && BPS_BOUNDS > 0)); then
  pass "hook::_bps_shfmt_to reads through shfmt $BPS_READS times, $BPS_SHARED on remaining time: $BPS_BOUNDS full bound(s)"
else
  _fail_with "hook::_bps_shfmt_to shfmt read bounds" "$BPS_READS reads and $BPS_SHARED shared give no bound count"
fi
rows_checked=0
while IFS=$'\t' read -r row_script row_timeout; do
  row_script=${row_script##*/}
  grep -q 'source "$HOOK_DIR/hook-bash-parse.sh"' "$SCRIPT_DIR/$row_script" || continue
  rows_checked=$((rows_checked + 1))
  row_cap=$(sed -n 's/^hook::bps_cap_timeout \([0-9]*\)$/\1/p' "$SCRIPT_DIR/$row_script")
  row_cap=${row_cap:-$BPS_MAX}
  if ((BPS_BOUNDS * row_cap + 4 <= row_timeout)); then
    pass "$row_script: $BPS_BOUNDS shfmt read bound(s) of $row_cap s leave 4 s of its $row_timeout s row timeout"
  else
    _fail_with "$row_script shfmt timeout budget" "$BPS_BOUNDS bound(s) of $row_cap s do not leave 4 s of $row_timeout s; call hook::bps_cap_timeout"
  fi
done < <(jq -r '.hooks[][] | .hooks[] | select(.args != null) | [(.args[] | select(endswith(".sh"))), (.timeout // 600)] | @tsv' "$HOOKS_JSON" | tr -d '\r')
if ((rows_checked >= 2)); then
  pass "checked shfmt timeout budget across $rows_checked source-control hook row(s)"
else
  _fail_with "source-control shfmt hook row floor" "only $rows_checked hook rows run a script that reads commands through shfmt"
fi

[[ $FAILED -eq 0 ]] || exit 1
