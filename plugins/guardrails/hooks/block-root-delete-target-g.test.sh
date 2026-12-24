#!/usr/bin/env bash
# Command strings are literals the guard reads as written: $HOME stays text (SC2016).
# shellcheck disable=SC2016

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
RDT_GB=""
trap 'rm -rf "$TEST_TMPDIR" "$RDT_GB"' EXIT
# shellcheck source=block-root-delete-target-fixtures.sh
source "$HOOK_DIR/block-root-delete-target-fixtures.sh"

RDT_JH="$TEST_TMPDIR/rdt-job-home"
RDT_JD="$RDT_JH/.claude/jobs/job-1"
RDT_JJ="$RDT_JH/.claude/jobs"
RDT_SID=6c1f0b7e-2d4a-4c8e-9f3b-5a7d1e2c4b60
RDT_SID2=0d9e8f7a-6b5c-4d3e-8f2a-1b0c9d8e7f61
rdt_state() {
  printf '{\n  "sessionId": "%s",\n  "resumeSessionId": "%s"\n}\n' "$2" "${3-$2}" >"$1/state.json"
}
rdt_jpl() {
  if (($# > 3)); then
    MSYS_NO_PATHCONV=1 jq -n --arg t "$1" --arg c "$2" --arg d "$3" --arg s "$4" \
      '{tool_name:$t,tool_input:{command:$c},cwd:$d,session_id:$s}'
  else
    MSYS_NO_PATHCONV=1 jq -n --arg t "$1" --arg c "$2" --arg d "$3" '{tool_name:$t,tool_input:{command:$c},cwd:$d}'
  fi
}
mkdir -p "$RDT_JD/tmp/x/sub" "$RDT_JD/out" "$RDT_JJ/job-2/tmp/y" "$RDT_JH/.claude/other/job-3/tmp/z" \
  "$RDT_JH/.claude/projects/p/tmp/w"
for j in "$RDT_JD" "$RDT_JJ/job-2" "$RDT_JH/.claude/other/job-3" "$RDT_JH/.claude/projects/p"; do
  rdt_state "$j" "$RDT_SID"
done
rdt_jobs() {
  expect_both "job scratch: $1" "$2" --payload "$(rdt_jpl Bash "$3" "$RDT_TOP" "$5")" -- "HOME=$RDT_JH" \
    "CLAUDE_JOB_DIR=$4" "${@:6}"
}
rdt_job() {
  rdt_jobs "$1" "$2" "$3" "$4" "$RDT_SID" "${@:5}"
}
rdt_job 'a path under $CLAUDE_JOB_DIR/tmp allowed' 0 "rm -rf '$RDT_JD/tmp/x'" "$RDT_JD"
rdt_job 'a deeper path that does not exist yet allowed' 0 "rm -rf '$RDT_JD/tmp/a/b'" "$RDT_JD"
rdt_job 'a glob under a subdirectory of tmp allowed' 0 "rm -rf '$RDT_JD/tmp/x/'*" "$RDT_JD"
rdt_job 'a trailing slash on the variable allowed' 0 "rm -rf '$RDT_JD/tmp/x'" "$RDT_JD/"
rdt_job 'tmp itself blocks' 2 "rm -rf '$RDT_JD/tmp'" "$RDT_JD"
rdt_job 'a glob over tmp blocks' 2 "rm -rf '$RDT_JD/tmp/'*" "$RDT_JD"
rdt_job 'the job directory blocks' 2 "rm -rf '$RDT_JD'" "$RDT_JD"
rdt_job 'a sibling of tmp blocks' 2 "rm -rf '$RDT_JD/out'" "$RDT_JD"
rdt_job 'a dotdot escape out of tmp blocks' 2 "rm -rf '$RDT_JD/tmp/../out'" "$RDT_JD"
rdt_job "another job's tmp blocks" 2 "rm -rf '$RDT_JH/.claude/jobs/job-2/tmp/y'" "$RDT_JD"
rdt_job 'unset, the path blocks' 2 "rm -rf '$RDT_JD/tmp/x'" ""
rdt_job 'a relative value grants nothing' 2 "rm -rf '$RDT_JD/tmp/x'" ".claude/jobs/job-1"
rdt_job 'a value with a dotdot component grants nothing' 2 "rm -rf '$RDT_JD/tmp/x'" "$RDT_JH/.claude/jobs/job-2/../job-1"
mkdir -p "$RDT_JH/.claude/jobs/glob*/tmp/q"
rdt_state "$RDT_JH/.claude/jobs/glob*" "$RDT_SID"
rdt_job 'a value with a glob grants nothing' 2 "rm -rf '$RDT_JH/.claude/jobs/glob*/tmp/q'" "$RDT_JH/.claude/jobs/glob*"
rdt_job 'a job directory outside ~/.claude/jobs grants nothing' 2 "rm -rf '$RDT_JH/.claude/other/job-3/tmp/z'" \
  "$RDT_JH/.claude/other/job-3"
mkdir -p "$RDT_JD/tmp/x/tmp/q"
rdt_state "$RDT_JD/tmp/x" "$RDT_SID"
rdt_job 'a nested value grants nothing' 2 "rm -rf '$RDT_JD/tmp/x/tmp/q'" "$RDT_JD/tmp/x"
rdt_job 'the jobs directory as the value grants nothing' 2 "rm -rf '$RDT_JH/.claude/jobs/tmp/q'" "$RDT_JH/.claude/jobs"
rdt_job 'the command text cannot set it' 2 "CLAUDE_JOB_DIR='$RDT_JD' rm -rf '$RDT_JD/tmp/x'" ""
rdt_job 'a protected tree inside tmp still blocks' 2 "rm -rf '$RDT_JD/tmp/x'" "$RDT_JD" \
  "CLAUDE_PLUGIN_OPTION_BLOCK_ROOT_DELETE_TARGET_PROTECTED_TREES=$RDT_JD/tmp/x"
mkdir -p "$RDT_JD/tmp/repo/.git"
rdt_job 'a directory holding a .git inside tmp still blocks' 2 "rm -rf '$RDT_JD/tmp/repo'" "$RDT_JD"
mkdir -p "$RDT_JJ/job-nm/tmp/x" "$RDT_JJ/job-sd/tmp/x" "$RDT_JJ/job-sd/state.json"
rdt_job 'a job directory with no state.json grants nothing' 2 "rm -rf '$RDT_JJ/job-nm/tmp/x'" "$RDT_JJ/job-nm"
rdt_job 'a state.json that is a directory grants nothing' 2 "rm -rf '$RDT_JJ/job-sd/tmp/x'" "$RDT_JJ/job-sd"
mkdir -p "$RDT_JJ/job-fifo/tmp/x"
if mkfifo "$RDT_JJ/job-fifo/state.json" 2>/dev/null && [[ -p "$RDT_JJ/job-fifo/state.json" ]]; then
  rdt_fpl=$(rdt_jpl Bash "rm -rf '$RDT_JJ/job-fifo/tmp/x'" "$RDT_TOP" "$RDT_SID")
  for rdt_via in direct dispatched; do
    rdt_argv=(bash "$HOOK")
    [[ "$rdt_via" == direct ]] || rdt_argv=(bash "$GUARD_DISPATCH" "$HOOK")
    rdt_rc=0
    timeout 20 env "HOME=$RDT_JH" "CLAUDE_JOB_DIR=$RDT_JJ/job-fifo" "${rdt_argv[@]}" <<<"$rdt_fpl" >/dev/null 2>&1 || rdt_rc=$?
    ((rdt_rc != 124)) || : <>"$RDT_JJ/job-fifo/state.json"
    assert_exit "job scratch: a state.json that is a FIFO grants nothing without blocking ($rdt_via)" 2 "$rdt_rc"
  done
else
  rdt_skip "mkfifo makes no FIFO on this host (2 cases)"
fi
rdt_job 'a job directory that does not exist grants nothing' 2 "rm -rf '$RDT_JJ/job-gone/tmp/x'" "$RDT_JJ/job-gone"
rdt_jobs "a session_id that is not the job's grants nothing" 2 "rm -rf '$RDT_JD/tmp/x'" "$RDT_JD" "$RDT_SID2"
expect_both 'job scratch: a payload with no session_id grants nothing' 2 \
  --payload "$(rdt_jpl Bash "rm -rf '$RDT_JD/tmp/x'" "$RDT_TOP")" -- "HOME=$RDT_JH" "CLAUDE_JOB_DIR=$RDT_JD"
mkdir -p "$RDT_JJ/job-cl/tmp/x" "$RDT_JJ/job-old/tmp/x" "$RDT_JJ/job-nr/tmp/x" "$RDT_JJ/job-nest/tmp/x" \
  "$RDT_JJ/job-bad/tmp/x" "$RDT_JJ/job-big/tmp/x" "$RDT_JJ/job-es/tmp/x"
rdt_state "$RDT_JJ/job-cl" "$RDT_SID2" "$RDT_SID"
rdt_job 'the session resumeSessionId names after a /clear allowed' 0 "rm -rf '$RDT_JJ/job-cl/tmp/x'" "$RDT_JJ/job-cl"
rdt_state "$RDT_JJ/job-old" "$RDT_SID" "$RDT_SID2"
rdt_job 'the session a /clear left in sessionId grants nothing' 2 "rm -rf '$RDT_JJ/job-old/tmp/x'" "$RDT_JJ/job-old"
printf '{\n  "sessionId": "%s"\n}\n' "$RDT_SID" >"$RDT_JJ/job-nr/state.json"
rdt_job 'a state.json with no resumeSessionId grants nothing' 2 "rm -rf '$RDT_JJ/job-nr/tmp/x'" "$RDT_JJ/job-nr"
printf '{\n  "children": [{"resumeSessionId": "%s"}]\n}\n' "$RDT_SID" >"$RDT_JJ/job-nest/state.json"
rdt_job 'a resumeSessionId below the top level grants nothing' 2 "rm -rf '$RDT_JJ/job-nest/tmp/x'" "$RDT_JJ/job-nest"
printf 'not json "resumeSessionId": "%s"\n' "$RDT_SID" >"$RDT_JJ/job-bad/state.json"
rdt_job 'a state.json that is not JSON grants nothing' 2 "rm -rf '$RDT_JJ/job-bad/tmp/x'" "$RDT_JJ/job-bad"
printf -v rdt_pad '%70000s' ''
printf '{\n  "pad": "%s",\n  "resumeSessionId": "%s"\n}\n' "$rdt_pad" "$RDT_SID" >"$RDT_JJ/job-big/state.json"
rdt_job 'a state.json over 64 KiB grants nothing' 2 "rm -rf '$RDT_JJ/job-big/tmp/x'" "$RDT_JJ/job-big"
mkdir -p "$RDT_JJ/job-tail/tmp/x" "$RDT_JJ/job-tnul/tmp/x" "$RDT_JJ/job-64k/tmp/x" "$RDT_JJ/job-64k1/tmp/x" "$RDT_JJ/job-mb/tmp/x"
printf '{\n  "resumeSessionId": "%s"\n}%s\n' "$RDT_SID" "$rdt_pad" >"$RDT_JJ/job-tail/state.json"
rdt_job 'a state.json whose JSON ends inside 64 KiB but whose file runs past it grants nothing' 2 \
  "rm -rf '$RDT_JJ/job-tail/tmp/x'" "$RDT_JJ/job-tail"
printf '{\n  "resumeSessionId": "%s"\n}\0%s\n' "$RDT_SID" "$rdt_pad" >"$RDT_JJ/job-tnul/state.json"
rdt_job 'a state.json over 64 KiB with a NUL after its JSON grants nothing' 2 "rm -rf '$RDT_JJ/job-tnul/tmp/x'" "$RDT_JJ/job-tnul"
rdt_head=$(printf '{\n  "resumeSessionId": "%s",\n  "pad": "' "$RDT_SID")
printf -v rdt_pad '%*s' $((65536 - ${#rdt_head} - 4)) ''
printf '%s%s"\n}\n' "$rdt_head" "$rdt_pad" >"$RDT_JJ/job-64k/state.json"
assert_eq 'the 64 KiB state.json fixture is 65536 bytes' 65536 "$(wc -c <"$RDT_JJ/job-64k/state.json" | tr -d ' ')"
rdt_job 'a state.json of exactly 64 KiB allowed' 0 "rm -rf '$RDT_JJ/job-64k/tmp/x'" "$RDT_JJ/job-64k"
printf '%s%s "\n}\n' "$rdt_head" "$rdt_pad" >"$RDT_JJ/job-64k1/state.json"
rdt_job 'a state.json one byte over 64 KiB grants nothing' 2 "rm -rf '$RDT_JJ/job-64k1/tmp/x'" "$RDT_JJ/job-64k1"
rdt_e=$'\303\251'
rdt_u8=""
for rdt_l in C.UTF-8 C.utf8 en_US.UTF-8; do
  if [[ "$(LC_ALL=$rdt_l bash -c 'printf %s "${#1}"' _ "$rdt_e" 2>/dev/null)" == 1 ]]; then
    rdt_u8=$rdt_l
    break
  fi
done
if [[ -n "$rdt_u8" ]]; then
  printf -v rdt_pad '%40000s' ''
  printf '{\n  "pad": "%s",\n  "resumeSessionId": "%s"\n}\n' "${rdt_pad// /$rdt_e}" "$RDT_SID" >"$RDT_JJ/job-mb/state.json"
  rdt_job 'a state.json over 64 KiB in fewer than 65536 characters grants nothing' 2 "rm -rf '$RDT_JJ/job-mb/tmp/x'" \
    "$RDT_JJ/job-mb" "LC_ALL=$rdt_u8"
else
  rdt_skip "no UTF-8 locale on this host (2 cases)"
fi
mkdir -p "$RDT_JJ/job-nul/tmp/x"
printf '{\n  "resumeSessionId": "%s\\u0000"\n}\n' "$RDT_SID" >"$RDT_JJ/job-nul/state.json"
rdt_job 'a resumeSessionId holding a NUL grants nothing' 2 "rm -rf '$RDT_JJ/job-nul/tmp/x'" "$RDT_JJ/job-nul"
expect_both 'job scratch: a session_id holding a NUL grants nothing' 2 --payload "$(MSYS_NO_PATHCONV=1 jq -n \
  --arg c "rm -rf '$RDT_JD/tmp/x'" --arg d "$RDT_TOP" --arg s "$RDT_SID" \
  '{tool_name:"Bash",tool_input:{command:$c},cwd:$d,session_id:($s + "\u0000")}')" -- "HOME=$RDT_JH" \
  "CLAUDE_JOB_DIR=$RDT_JD"
rdt_state "$RDT_JJ/job-es" ""
rdt_jobs 'an empty session_id grants nothing' 2 "rm -rf '$RDT_JJ/job-es/tmp/x'" "$RDT_JJ/job-es" ""
RDT_JOWN="$RDT_JJ/job-own"
mkdir -p "$RDT_JOWN/tmp/x" "$RDT_JOWN/tmp/y"
rdt_state "$RDT_JOWN" "$RDT_SID"
chmod 0777 "$RDT_JOWN"
rdt_chown() {
  if ((UID == 0)); then
    chown "$@" 2>/dev/null
  elif [[ "${RDT_TEST_SUDO:-}" == 1 ]]; then
    command -v sudo >/dev/null 2>&1 && sudo -n chown "$@" 2>/dev/null
  else
    return 1
  fi
}
rdt_fu=65534
((UID == rdt_fu)) && rdt_fu=65533
if rdt_chown "$rdt_fu" "$RDT_JOWN" && [[ ! -O "$RDT_JOWN" ]]; then
  rdt_job 'a job directory another user owns grants nothing' 2 "rm -rf '$RDT_JOWN/tmp/x'" "$RDT_JOWN"
  rdt_chown "$UID" "$RDT_JOWN"
  rdt_job 'the same job directory owned by the user allowed' 0 "rm -rf '$RDT_JOWN/tmp/y'" "$RDT_JOWN"
else
  rdt_skip "chown to another user needs root, or RDT_TEST_SUDO=1 and sudo -n (2 cases)"
fi
expect_both 'job scratch: PS a path under $CLAUDE_JOB_DIR/tmp allowed' 0 \
  --payload "$(rdt_jpl PowerShell "Remove-Item -Recurse '$RDT_JD/tmp/x'" "$RDT_TOP" "$RDT_SID")" -- "HOME=$RDT_JH" \
  "CLAUDE_JOB_DIR=$RDT_JD"
expect_both 'job scratch: PS tmp itself blocks' 2 \
  --payload "$(rdt_jpl PowerShell "Remove-Item -Recurse '$RDT_JD/tmp'" "$RDT_TOP" "$RDT_SID")" -- "HOME=$RDT_JH" \
  "CLAUDE_JOB_DIR=$RDT_JD"
expect_both "job scratch: PS a session_id that is not the job's grants nothing" 2 \
  --payload "$(rdt_jpl PowerShell "Remove-Item -Recurse '$RDT_JD/tmp/x'" "$RDT_TOP" "$RDT_SID2")" -- "HOME=$RDT_JH" \
  "CLAUDE_JOB_DIR=$RDT_JD"
if ln -s "$RDT_JH/.claude/projects/p" "$RDT_JH/.claude/jobs/job-link" 2>/dev/null && [[ -L "$RDT_JH/.claude/jobs/job-link" ]]; then
  rdt_job 'a job directory linked out of ~/.claude/jobs grants nothing' 2 "rm -rf '$RDT_JH/.claude/projects/p/tmp/w'" \
    "$RDT_JH/.claude/jobs/job-link"
  mkdir -p "$RDT_JJ/job-sl/tmp/x"
  ln -s "$RDT_JD/state.json" "$RDT_JJ/job-sl/state.json"
  ln -s "$RDT_JJ/job-2" "$RDT_JJ/job-alias"
  rdt_job 'a job directory linked to another job grants nothing' 2 "rm -rf '$RDT_JJ/job-2/tmp/y'" "$RDT_JJ/job-alias"
  rdt_job 'a state.json that is a symlink grants nothing' 2 "rm -rf '$RDT_JJ/job-sl/tmp/x'" "$RDT_JJ/job-sl"
else
  rdt_skip "ln -s makes no real symlink on this host (3 cases)"
fi
mkdir -p "$RDT_JH/.claude/jobs/job-4"
rdt_state "$RDT_JH/.claude/jobs/job-4" "$RDT_SID"
if ln -s "$RDT_JH/.claude/jobs/job-2/tmp" "$RDT_JH/.claude/jobs/job-4/tmp" 2>/dev/null &&
  [[ -L "$RDT_JH/.claude/jobs/job-4/tmp" ]]; then
  rdt_job "a tmp linked into another job's tmp grants nothing" 2 "rm -rf '$RDT_JH/.claude/jobs/job-2/tmp/y'" \
    "$RDT_JH/.claude/jobs/job-4"
  rdt_job "a path through a tmp linked into another job's tmp blocks" 2 "rm -rf '$RDT_JH/.claude/jobs/job-4/tmp/y'" \
    "$RDT_JH/.claude/jobs/job-4"
else
  rdt_skip "ln -s makes no real symlink on this host (2 cases)"
fi

mkdir -p "$RDT_TOP/.work"
RDT_GB=$(mktemp -d "$RDT_TOP/.work/rdt-job-scratch.XXXXXX") || exit 2
RDT_GH="$RDT_GB/home"
RDT_GD="$RDT_GH/.claude/jobs/job-1"
mkdir -p "$RDT_GD/tmp/x" "$RDT_GD/out" "$RDT_GH/.claude/jobs/job-nm/tmp/x"
rdt_state "$RDT_GD" "$RDT_SID"
rdt_jobo() {
  expect_both "job scratch, home outside temp roots: $1" "$2" --payload "$(rdt_jpl Bash "$3" / "${5-$RDT_SID}")" -- \
    "HOME=$RDT_GH" "CLAUDE_JOB_DIR=$4"
}
rdt_jobo 'a path under $CLAUDE_JOB_DIR/tmp allowed' 0 "rm -rf '$RDT_GD/tmp/x'" "$RDT_GD"
rdt_jobo 'tmp itself blocks' 2 "rm -rf '$RDT_GD/tmp'" "$RDT_GD"
rdt_jobo 'a glob over tmp blocks' 2 "rm -rf '$RDT_GD/tmp/'*" "$RDT_GD"
rdt_jobo 'a sibling of tmp blocks' 2 "rm -rf '$RDT_GD/out'" "$RDT_GD"
rdt_jobo 'unset, the path blocks' 2 "rm -rf '$RDT_GD/tmp/x'" ""
rdt_jobo "a session_id that is not the job's grants nothing" 2 "rm -rf '$RDT_GD/tmp/x'" "$RDT_GD" "$RDT_SID2"
rdt_jobo 'a job directory with no state.json grants nothing' 2 "rm -rf '$RDT_GH/.claude/jobs/job-nm/tmp/x'" \
  "$RDT_GH/.claude/jobs/job-nm"

RDT_RB="$TEST_TMPDIR/rdt-reaped"
RDT_RC="$RDT_RB/clone"
mkdir -p "$RDT_RC/.git" "$RDT_RC/.work/reaped/2026" "$RDT_RC/.work/other" "$RDT_RC/.wx-cache" \
  "$RDT_RB/plain/.work/reaped/x" "$RDT_RB/wt/.work/reaped/y" "$RDT_RB/bare/.git" "$RDT_RB/bare/.work/other"
printf 'x\n' >"$RDT_RC/.work/reaped/2026/a.tar.gz"
printf 'gitdir: %s\n' "$RDT_RC/.git/worktrees/wt" >"$RDT_RB/wt/.git"
rdt_rp() {
  expect_both "reaped store: $1" "$2" "${RDT_CWD[@]}" --command "$3"
}
rdt_rp 'the store blocks' 2 "rm -rf '$RDT_RC/.work/reaped'"
rdt_rp 'a path in it blocks' 2 "rm -rf '$RDT_RC/.work/reaped/2026'"
rdt_rp 'a glob in it blocks' 2 "rm -rf '$RDT_RC/.work/reaped/'*"
rdt_rp 'the .work holding it blocks' 2 "rm -rf '$RDT_RC/.work'"
rdt_rp 'a glob over that .work blocks' 2 "rm -rf '$RDT_RC/.work/'*"
rdt_rp 'a dotdot spelling of it blocks' 2 "rm -rf '$RDT_RC/.work/other/../reaped'"
rdt_rp 'a find delete of that .work blocks' 2 "find '$RDT_RC/.work' -delete"
rdt_rp 'a file moved out of it blocks' 2 "mv '$RDT_RC/.work/reaped/2026/a.tar.gz' '$RDT_RC/.work/other/'"
rdt_rp 'one under a linked worktree blocks' 2 "rm -rf '$RDT_RB/wt/.work/reaped'"
rdt_rp 'a sibling in that .work allowed' 0 "rm -rf '$RDT_RC/.work/other'"
rdt_rp 'a glob over that .work that misses it allowed' 0 "rm -rf '$RDT_RC/.work/o'*"
rdt_rp 'a .work/reaped outside a checkout allowed' 0 "rm -rf '$RDT_RB/plain/.work/reaped'"
rdt_rp 'a .work outside a checkout allowed' 0 "rm -rf '$RDT_RB/plain/.work'"
rdt_rp 'a glob in the checkout that reaches that .work blocks' 2 "rm -rf '$RDT_RC/.w'*"
rdt_rp 'a glob in the checkout that misses that .work allowed' 0 "rm -rf '$RDT_RC/.wx'*"
rdt_rp 'a glob in a checkout whose .work holds no store allowed' 0 "rm -rf '$RDT_RB/bare/.w'*"
rdt_rp 'a glob outside a checkout that reaches its .work allowed' 0 "rm -rf '$RDT_RB/plain/.w'*"
expect_both 'reaped store: relative from the checkout blocks' 2 --cwd "$RDT_RC" --command 'rm -rf .work/reaped'
expect_both 'reaped store: a .w* glob from the checkout blocks' 2 --cwd "$RDT_RC" --command 'rm -rf .w*'
expect_both 'reaped store: a .work* glob from the checkout blocks' 2 --cwd "$RDT_RC" --command 'rm -rf .work*'
expect_both 'reaped store: a .[w]ork glob from the checkout blocks' 2 --cwd "$RDT_RC" --command 'rm -rf .[w]ork'
expect_both 'reaped store: PS the store blocks' 2 --tool PowerShell "${RDT_CWD[@]}" \
  --command "Remove-Item -Recurse '$RDT_RC/.work/reaped'"

rdt_finish
