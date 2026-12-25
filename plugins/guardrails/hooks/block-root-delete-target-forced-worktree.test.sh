#!/usr/bin/env bash

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
RDT_AB=""
trap 'rm -rf "$TEST_TMPDIR" "$RDT_AB"' EXIT
# shellcheck source=block-root-delete-target-fixtures.sh
source "$HOOK_DIR/block-root-delete-target-fixtures.sh"

rdt_allowed_roots_fixture
RDT_G="$RDT_AB/forced"
RDT_T="$TEST_TMPDIR/trees"
mkdir -p "$RDT_G" "$RDT_T"
rdt_git() { git -C "$1" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false -c core.hooksPath=/dev/null "${@:2}"; }
for rdt_n in repo session; do
  if ! git init -q "$RDT_G/$rdt_n" || ! rdt_git "$RDT_G/$rdt_n" commit -q --allow-empty -m init; then
    echo "FAIL: the repositories of this test could not be created"
    exit 1
  fi
done
RDT_R="$RDT_G/repo"
for rdt_n in base built locked unsaved pushed bad; do
  rdt_git "$RDT_R" worktree add -q --detach "$RDT_T/$rdt_n" || exit 1
done
rdt_git "$RDT_R" worktree add -q -b topic "$RDT_T/topic" || exit 1
for rdt_n in out outdirty; do rdt_git "$RDT_R" worktree add -q --detach "$RDT_G/$rdt_n" || exit 1; done
echo o >"$RDT_T/built/output"
echo o >"$RDT_G/outdirty/output"
rdt_git "$RDT_R" worktree lock "$RDT_T/locked"
for rdt_n in unsaved pushed topic; do rdt_git "$RDT_T/$rdt_n" commit -q --allow-empty -m "$rdt_n" || exit 1; done
rdt_git "$RDT_T/pushed" update-ref refs/remotes/origin/pushed HEAD
echo 0123456789012345678901234567890123456789 >"$RDT_R/.git/worktrees/bad/HEAD"

rdt_fw() {
  expect_both "forced worktree: $1" "$2" --cwd "${4:-$RDT_G/session}" --command "$3" -- "HOME=$RDT_AH"
}
rdt_vars="W=$RDT_R; T=$RDT_T;"

while IFS='|' read -r rdt_want rdt_name rdt_cmd; do
  rdt_fw "$rdt_name" "$rdt_want" "$rdt_cmd"
done <<EOF2
0|a detached worktree through variables allowed|$rdt_vars git -C \$W worktree remove --force \$T/base
0|quoted variables allowed|$rdt_vars git -C "\$W" worktree remove --force "\$T/base"
0|build output allowed|$rdt_vars git -C \$W worktree remove --force \$T/built
0|a commit on a branch allowed|$rdt_vars git -C \$W worktree remove --force \$T/topic
0|a commit on a remote allowed|$rdt_vars git -C \$W worktree remove --force \$T/pushed
0|a worktree that does not exist yet allowed|$rdt_vars git -C \$W worktree remove --force \$T/later
0|a name in the repository that -C selects allowed|W=$RDT_R; git -C \$W worktree remove --force base
0|a name after a literal -C allowed|git -C $RDT_R worktree remove --force base
2|a locked worktree through variables blocks|$rdt_vars git -C \$W worktree remove -f -f \$T/locked
2|a locked worktree by literal path blocks|git -C $RDT_R worktree remove -f -f $RDT_T/locked
2|a locked worktree by name blocks|W=$RDT_R; git -C \$W worktree remove -f -f locked
2|an unsaved commit through variables blocks|$rdt_vars git -C \$W worktree remove --force \$T/unsaved
2|an unsaved commit by literal path blocks|git -C $RDT_R worktree remove --force $RDT_T/unsaved
2|an unsaved commit by name blocks|W=$RDT_R; git -C \$W worktree remove --force unsaved
2|a HEAD that git cannot read blocks|git -C $RDT_R worktree remove --force $RDT_T/bad
2|a changed worktree outside temp blocks|W=$RDT_R; T=$RDT_G; git -C \$W worktree remove --force \$T/outdirty
2|a clean worktree outside temp blocks|W=$RDT_R; T=$RDT_G; git -C \$W worktree remove --force \$T/out
2|a changed worktree outside temp by name blocks|W=$RDT_R; git -C \$W worktree remove --force outdirty
2|a -C variable set twice blocks|W=$RDT_G/session; W=$RDT_R; git -C \$W worktree remove --force outdirty
2|a -C variable from a command blocks|W=\$(cat f); git -C \$W worktree remove --force base
2|a -C variable that is not set blocks|git -C \$W worktree remove --force base
2|two -C options with a name block|git -C $RDT_G -C repo worktree remove --force base
2|a --git-dir beside -C with a name blocks|git -C $RDT_R --git-dir=$RDT_R/.git worktree remove --force base
2|a relative variable operand blocks|T=trees; git -C $RDT_R worktree remove --force \$T/base
2|an operand variable from a command blocks|T=\$(cat f); git -C $RDT_R worktree remove --force \$T/base
2|a single-quoted variable operand blocks|T=$RDT_T; git -C $RDT_R worktree remove --force '\$T/base'
2|a -C folder that is no repository blocks|git -C $RDT_T worktree remove --force base
2|a temp root through a variable blocks|T=/tmp; git -C $RDT_R worktree remove --force \$T
EOF2
rdt_fw 'the command of the report allowed' 0 'W=~/worktrees/one; T=/var/tmp/x; git -C $W worktree remove --force $T/base'
rdt_fw 'a home folder for -C with a name in no repository blocks' 2 'W=~/worktrees/one; git -C $W worktree remove --force base'
rdt_fw 'a mktemp folder allowed' 0 "W=$RDT_R; T=\$(mktemp -d); git -C \$W worktree add --detach \$T/base; git -C \$W worktree remove --force \$T/base"
rdt_fw 'a locked worktree in the session repository blocks' 2 'git worktree remove -f -f locked' "$RDT_R"

rdt_why() {
  guard_invoke --cwd "$RDT_G/session" --command "git -C $RDT_R worktree remove --force $RDT_T/$1" -- "HOME=$RDT_AH"
  assert_contains "forced worktree: the reason for '$1'" "$GUARD_ERR" "$2"
}
rdt_why locked 'a locked worktree'
rdt_why unsaved 'commits that no branch or remote has'
rdt_why unsaved 'put the commits on a branch first'
rdt_why bad 'whose state git did not report'

rdt_finish
