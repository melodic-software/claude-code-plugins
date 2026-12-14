#!/usr/bin/env bash
# Command strings are literals the guard reads as written: $HOME stays text (SC2016).
# shellcheck disable=SC2016

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)"
RDT_GB=""
trap 'rm -rf "$TEST_TMPDIR" "$RDT_GB"' EXIT
# shellcheck source=block-root-delete-target-fixtures.sh
source "$HOOK_DIR/block-root-delete-target-fixtures.sh"

RDT_JH="$TEST_TMPDIR/rdt-job-home"
RDT_JD="$RDT_JH/.claude/jobs/job-1"
mkdir -p "$RDT_JD/tmp/x/sub" "$RDT_JD/out" "$RDT_JH/.claude/jobs/job-2/tmp/y" "$RDT_JH/.claude/other/job-3/tmp/z" \
  "$RDT_JH/.claude/projects/p/tmp/w"
for j in "$RDT_JD" "$RDT_JH/.claude/jobs/job-2" "$RDT_JH/.claude/other/job-3" "$RDT_JH/.claude/projects/p"; do
  printf '{}\n' >"$j/state.json"
done
rdt_job() {
  expect_both "job scratch: $1" "$2" "${RDT_CWD[@]}" --command "$3" -- "HOME=$RDT_JH" "CLAUDE_JOB_DIR=$4" \
    "${@:5}"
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
printf '{}\n' >"$RDT_JH/.claude/jobs/glob*/state.json"
rdt_job 'a value with a glob grants nothing' 2 "rm -rf '$RDT_JH/.claude/jobs/glob*/tmp/q'" "$RDT_JH/.claude/jobs/glob*"
rdt_job 'a job directory outside ~/.claude/jobs grants nothing' 2 "rm -rf '$RDT_JH/.claude/other/job-3/tmp/z'" \
  "$RDT_JH/.claude/other/job-3"
mkdir -p "$RDT_JD/tmp/x/tmp/q"
printf '{}\n' >"$RDT_JD/tmp/x/state.json"
rdt_job 'a nested value grants nothing' 2 "rm -rf '$RDT_JD/tmp/x/tmp/q'" "$RDT_JD/tmp/x"
rdt_job 'the jobs directory as the value grants nothing' 2 "rm -rf '$RDT_JH/.claude/jobs/tmp/q'" "$RDT_JH/.claude/jobs"
rdt_job 'the command text cannot set it' 2 "CLAUDE_JOB_DIR='$RDT_JD' rm -rf '$RDT_JD/tmp/x'" ""
rdt_job 'a protected tree inside tmp still blocks' 2 "rm -rf '$RDT_JD/tmp/x'" "$RDT_JD" \
  "CLAUDE_PLUGIN_OPTION_BLOCK_ROOT_DELETE_TARGET_PROTECTED_TREES=$RDT_JD/tmp/x"
mkdir -p "$RDT_JD/tmp/repo/.git"
rdt_job 'a directory holding a .git inside tmp still blocks' 2 "rm -rf '$RDT_JD/tmp/repo'" "$RDT_JD"
RDT_JJ="$RDT_JH/.claude/jobs"
mkdir -p "$RDT_JJ/job-nm/tmp/x" "$RDT_JJ/job-sd/tmp/x" "$RDT_JJ/job-sd/state.json"
rdt_job 'a job directory with no state.json grants nothing' 2 "rm -rf '$RDT_JJ/job-nm/tmp/x'" "$RDT_JJ/job-nm"
rdt_job 'a state.json that is a directory grants nothing' 2 "rm -rf '$RDT_JJ/job-sd/tmp/x'" "$RDT_JJ/job-sd"
rdt_job 'a job directory that does not exist grants nothing' 2 "rm -rf '$RDT_JJ/job-gone/tmp/x'" "$RDT_JJ/job-gone"
expect_both 'job scratch: PS a path under $CLAUDE_JOB_DIR/tmp allowed' 0 --tool PowerShell "${RDT_CWD[@]}" \
  --command "Remove-Item -Recurse '$RDT_JD/tmp/x'" -- "HOME=$RDT_JH" "CLAUDE_JOB_DIR=$RDT_JD"
expect_both 'job scratch: PS tmp itself blocks' 2 --tool PowerShell "${RDT_CWD[@]}" \
  --command "Remove-Item -Recurse '$RDT_JD/tmp'" -- "HOME=$RDT_JH" "CLAUDE_JOB_DIR=$RDT_JD"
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
printf '{}\n' >"$RDT_JH/.claude/jobs/job-4/state.json"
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
RDT_GB=$(mktemp -d "$RDT_TOP/.work/rdt-job-scratch.XXXXXX")
RDT_GH="$RDT_GB/home"
RDT_GD="$RDT_GH/.claude/jobs/job-1"
mkdir -p "$RDT_GD/tmp/x" "$RDT_GD/out" "$RDT_GH/.claude/jobs/job-nm/tmp/x"
printf '{}\n' >"$RDT_GD/state.json"
rdt_jobo() {
  expect_both "job scratch, home outside temp roots: $1" "$2" --cwd / --command "$3" -- "HOME=$RDT_GH" \
    "CLAUDE_JOB_DIR=$4"
}
rdt_jobo 'a path under $CLAUDE_JOB_DIR/tmp allowed' 0 "rm -rf '$RDT_GD/tmp/x'" "$RDT_GD"
rdt_jobo 'tmp itself blocks' 2 "rm -rf '$RDT_GD/tmp'" "$RDT_GD"
rdt_jobo 'a glob over tmp blocks' 2 "rm -rf '$RDT_GD/tmp/'*" "$RDT_GD"
rdt_jobo 'a sibling of tmp blocks' 2 "rm -rf '$RDT_GD/out'" "$RDT_GD"
rdt_jobo 'unset, the path blocks' 2 "rm -rf '$RDT_GD/tmp/x'" ""
rdt_jobo 'a job directory with no state.json grants nothing' 2 "rm -rf '$RDT_GH/.claude/jobs/job-nm/tmp/x'" \
  "$RDT_GH/.claude/jobs/job-nm"

RDT_RB="$TEST_TMPDIR/rdt-reaped"
RDT_RC="$RDT_RB/clone"
mkdir -p "$RDT_RC/.git" "$RDT_RC/.work/reaped/2026" "$RDT_RC/.work/other" "$RDT_RB/plain/.work/reaped/x" \
  "$RDT_RB/wt/.work/reaped/y"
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
expect_both 'reaped store: relative from the checkout blocks' 2 --cwd "$RDT_RC" --command 'rm -rf .work/reaped'
expect_both 'reaped store: PS the store blocks' 2 --tool PowerShell "${RDT_CWD[@]}" \
  --command "Remove-Item -Recurse '$RDT_RC/.work/reaped'"

rdt_finish
