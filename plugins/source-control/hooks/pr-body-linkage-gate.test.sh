#!/usr/bin/env bash
# test-scope: plugins/source-control/hooks/hooks.json plugins/source-control/hooks/monitor-poll-background-gate.sh
# test-scope: plugins/source-control/hooks/session-end-release-claims.sh plugins/source-control/hooks/worktree-add-claim.sh
# test-scope: plugins/source-control/hooks/worktree-add-containment-gate.sh plugins/source-control/hooks/worktree-create-gate.sh
# test-scope: plugins/source-control/hooks/worktree-remove-gate.sh

set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG CLAUDE_PLUGIN_DATA STANDARDS_DIR GHQ_ROOT PR_PREFLIGHT_ALLOW_LEFTHOOK_REMOTE PR_PREFLIGHT_STANDARDS_REPO
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$HOOK_DIR/pr-body-linkage-gate.sh"

PASS=0
FAIL=0
fail() {
  echo "FAIL: $*" >&2
  FAIL=$((FAIL + 1))
}
ok() {
  echo "ok: $*"
  PASS=$((PASS + 1))
}

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: jq not on PATH -- pr-body-linkage-gate tests skipped"
  exit 0
fi

WORK="$(mktemp -d)" || exit 2
UNRELATED="$(mktemp -d)" || exit 2
cleanup() { rm -rf "$WORK" "$UNRELATED"; }
trap cleanup EXIT

FIXTURE_RE='\.github/actions/pr-require-checks/(check-contract|report-ci-status)([@[:space:]]|$)'
new_repo() {
  local r="$1" gated="$2"
  mkdir -p "$r/docs/conventions"
  git -C "$r" init -q 2>/dev/null
  printf "linkage_gate_uses_pattern: '%s'\n" "$FIXTURE_RE" >"$r/docs/conventions/source-control.yaml"
  case "$gated" in
    yml | yaml)
      mkdir -p "$r/.github/workflows"
      printf 'jobs:\n  ci-status:\n    steps:\n      - uses: melodic-software/ci-workflows/.github/actions/pr-require-checks/check-contract@5e18f3d6cebd6fa5e66b0941ee0f7ed6ba288d6c # v0.58.0\n' \
        >"$r/.github/workflows/ci.$gated"
      ;;
    composite)
      mkdir -p "$r/.github/workflows"
      printf 'jobs:\n  ci-status:\n    steps:\n      - uses: melodic-software/ci-workflows/.github/actions/pr-require-checks/report-ci-status@9c5bedfbfdbdfe733b9ce4cd7ca80c1574bd4cb8 # v0.76.3\n' \
        >"$r/.github/workflows/pr-require-checks.yml"
      ;;
    nostep)
      mkdir -p "$r/.github/workflows"
      printf 'jobs:\n  ci-status:\n    steps:\n      - uses: actions/checkout@v5\n' \
        >"$r/.github/workflows/ci.yml"
      ;;
    *) ;;
  esac
}

GATED="$WORK/gated"
UNGATED="$WORK/ungated"
NOSTEP="$WORK/nostep"
GATED_YAML="$WORK/gated-yaml"
OTHER="$WORK/other"
new_repo "$GATED" yml
new_repo "$UNGATED" plain
new_repo "$NOSTEP" nostep
new_repo "$GATED_YAML" yaml
GATED_COMPOSITE="$WORK/gated-composite"
new_repo "$GATED_COMPOSITE" composite
new_repo "$OTHER" yml

mk_payload() {
  jq -n --arg cwd "$1" --arg cmd "$2" \
    '{session_id:"test",cwd:$cwd,tool_name:"Bash",tool_input:{command:$cmd}}'
}

RC=0
ERR=""
run() {
  local repo="$1" cmd="$2" payload
  payload=$(mk_payload "$repo" "$cmd")
  ERR=$(cd "$UNRELATED" && printf '%s' "$payload" | bash "$HOOK" 2>&1 >/dev/null)
  RC=$?
}

assert_allow() {
  run "$2" "$3"
  if ((RC == 0)); then ok "$1"; else fail "$1: expected allow, got rc=$RC ($ERR)"; fi
}
assert_block() {
  run "$2" "$3"
  if ((RC == 2)); then ok "$1"; else fail "$1: expected block(2), got rc=$RC ($ERR)"; fi
}

gh_body() {
  printf "gh pr create --title 'T' --body '%s'" "$1"
}

SECTIONS=$'\n\n## Summary\n\nx\n\n## Fix\n\nx\n\n## Verification\n\nx\n\n## Related\n\n- x'
GOOD=$'Closes #5'"$SECTIONS"
NO_RELATED=$'Closes #5\n\n## Summary\n\nx\n\n## Fix\n\nx\n\n## Verification\n\nx'
NO_KEYWORD=$'## Summary\n\nx\n\n## Fix\n\nx\n\n## Verification\n\nx\n\n## Related\n\n- refs #9'
ISSUE_3205=$'No linked issue\n\n## Summary\n\nwhat\n\n## Verification\n\nevidence\n\n## Related\n\n- N/A'
BAD=$'Refs: #5\n\nThis does not close #5.'"$SECTIONS"
PR_GOOD="gh pr create -t T --body '$GOOD'"
PR_BAD="gh pr create -t T --body '$BAD'"

assert_allow "ungated repo: bad body allowed" "$UNGATED" "$(gh_body "$BAD")"
assert_allow "workflows present but none wires check-contract: bad body allowed" "$NOSTEP" "$(gh_body "$BAD")"
assert_allow "a good body in a zsh command is allowed" "$GATED" "echo \${(f)x}; $(gh_body "$GOOD")"
assert_block "a bad body in a zsh command is blocked" "$GATED" "echo \${(f)x}; $(gh_body "$BAD")"
assert_allow "non-gh command allowed" "$GATED" "git commit -m 'x'"
assert_allow "gh command that is not pr create/edit allowed" "$GATED" "gh pr view 5"

set_yaml() {
  if [[ "$2" == - ]]; then rm -f "$1/docs/conventions/source-control.yaml"; else printf '%s\n' "$2" >"$1/docs/conventions/source-control.yaml"; fi
}
PATTERN_REPO="$WORK/pattern"
new_repo "$PATTERN_REPO" yml
set_yaml "$PATTERN_REPO" -
assert_allow "no linkage_gate_uses_pattern anywhere: the gate is off" "$PATTERN_REPO" "$(gh_body "$BAD")"
set_yaml "$PATTERN_REPO" "pr_open_state: ready"
assert_allow "a team YAML without the key leaves the gate off" "$PATTERN_REPO" "$(gh_body "$BAD")"
export CLAUDE_PLUGIN_OPTION_LINKAGE_GATE_USES_PATTERN="$FIXTURE_RE"
assert_block "the userConfig value alone turns the gate on" "$PATTERN_REPO" "$(gh_body "$BAD")"
set_yaml "$PATTERN_REPO" "linkage_gate_uses_pattern: 'no-such-step'"
assert_allow "the team YAML wins over the userConfig value" "$PATTERN_REPO" "$(gh_body "$BAD")"
unset CLAUDE_PLUGIN_OPTION_LINKAGE_GATE_USES_PATTERN
set_yaml "$PATTERN_REPO" "linkage_gate_uses_pattern: 'actions/checkout|pr-require-checks/check-contract@'"
assert_block "a consumer's own pattern gates its own step" "$PATTERN_REPO" "$(gh_body "$BAD")"
set_yaml "$PATTERN_REPO" "linkage_gate_uses_pattern: '(unclosed'"
assert_allow "an invalid pattern leaves the gate off" "$PATTERN_REPO" "$(gh_body "$BAD")"
if [[ "$ERR" == *"not a valid POSIX ERE"* ]]; then ok "an invalid pattern says so"; else fail "an invalid pattern gave no note: $ERR"; fi
set_yaml "$PATTERN_REPO" $'linkage_gate_uses_pattern: a\nlinkage_gate_uses_pattern: b'
export CLAUDE_PLUGIN_OPTION_LINKAGE_GATE_USES_PATTERN="$FIXTURE_RE"
assert_allow "a team YAML that does not parse stops the lookup" "$PATTERN_REPO" "$(gh_body "$BAD")"
if [[ "$ERR" == *"does not parse"* ]]; then ok "an unparsable team YAML says so"; else fail "an unparsable team YAML gave no note: $ERR"; fi
unset CLAUDE_PLUGIN_OPTION_LINKAGE_GATE_USES_PATTERN

assert_allow "compliant body allowed" "$GATED" "$(gh_body "$GOOD")"
assert_allow "missing ## Related is not blocked" "$GATED" "$(gh_body "$NO_RELATED")"
assert_allow "missing closing line is not blocked" "$GATED" "$(gh_body "$NO_KEYWORD")"
assert_allow "empty ## Related is not blocked" "$GATED" \
  "$(gh_body $'Closes #5\n\n## Summary\n\nx\n\n## Fix\n\nx\n\n## Verification\n\nx\n\n## Related\n\n## Test plan\n\n- ran it')"
assert_allow "#3205 body (no ## Fix) is not blocked" "$GATED" "$(gh_body "$ISSUE_3205")"
assert_allow "an empty literal body is not blocked" "$GATED" "gh pr create -t T --body ''"

printf '%s\n' $'Refs: #5\n\n```\nThis does not close #5.\n```'"$SECTIONS" >"$GATED/fenced-negated.md"
printf '%s\n' $'Refs: #5\n\n    This does not close #5.'"$SECTIONS" >"$GATED/indented-negated.md"
printf '%s\n' $'Refs: #5\n\n\tThis does not close #5.'"$SECTIONS" >"$GATED/tab-indented-negated.md"
assert_allow "a negated closer inside a fenced sample is masked" "$GATED" "gh pr create -t T --body-file fenced-negated.md"
assert_allow "a negated closer in indented code is masked" "$GATED" "gh pr create -t T --body-file indented-negated.md"
assert_allow "a negated closer in tab-indented code is masked" "$GATED" "gh pr create -t T --body-file tab-indented-negated.md"
assert_block "a line starting with a lowercase t is not code" "$GATED" \
  "$(gh_body $'this PR does not close #5'"$SECTIONS")"
{
  printf 'Refs: #5\n\n'
  printf 'crafted '
  t=1
  while ((t <= 80)); do
    printf '%*s' "$t" '' | tr ' ' '`'
    printf x
    t=$((t + 1))
  done
  printf '\n\nThis does not close #5.%s\n' "$SECTIONS"
} >"$GATED/superlinear-ticks.md"
start_s=$SECONDS
assert_block "a crafted unmatched-tick line does not hide a later negated closer" "$GATED" "gh pr create -t T --body-file superlinear-ticks.md"
elapsed=$((SECONDS - start_s))
if ((elapsed < 5)); then
  ok "crafted unmatched-tick line stays well under the 15s hook timeout (${elapsed}s)"
else
  fail "crafted unmatched-tick line took ${elapsed}s (must stay under 5s here)"
fi
printf '%s\n' $'Refs: #5\n\nSee the format: `` does not close #5 `x` `` for reference.'"$SECTIONS" >"$GATED/nested-ticks.md"
assert_allow "a negated closer inside nested backticks is masked" "$GATED" \
  "gh pr create -t T --body-file nested-ticks.md"
printf '%s\n' $'This does not close #5.\n\nSee the format: `` closes #9 `x` `` for reference.'"$SECTIONS" >"$GATED/nested-ticks-plus-real.md"
assert_block "a real negated closer is not hidden by nested backtick decoys" "$GATED" \
  "gh pr create -t T --body-file nested-ticks-plus-real.md"
printf '%s\n' $'Refs: #5\n\nUse `` ` `` because `does not close #5` is shown.'"$SECTIONS" >"$GATED/escaped-tick.md"
assert_allow "a negated closer after an escaped-backtick idiom is masked" "$GATED" \
  "gh pr create -t T --body-file escaped-tick.md"

run "$GATED" "$(gh_body "$BAD")"
if [[ "$ERR" == *'Negated closing reference'* && "$ERR" == *'Refs: #N'* && "$ERR" == *'is advisory'* ]]; then
  ok "block message names the negated closer, the Refs: remedy and the advisory rest"
else
  fail "block message lacks the negated closer, the Refs: remedy or the advisory note: $ERR"
fi

for kw in Closes closes Closed Fixes fix fixed Resolves resolve resolved; do
  assert_allow "keyword '$kw' accepted" "$GATED" \
    "$(gh_body "$kw #5$SECTIONS")"
done
assert_allow "colon form accepted" "$GATED" \
  "$(gh_body $'Closes: #5'"$SECTIONS")"
assert_allow "owner/repo#N form accepted" "$GATED" \
  "$(gh_body $'Closes melodic-software/standards#5'"$SECTIONS")"
assert_allow "No linked issue marker accepted" "$GATED" \
  "$(gh_body $'No linked issue'"$SECTIONS")"
assert_allow "No related issue: marker accepted" "$GATED" \
  "$(gh_body $'No related issue: drift sweep'"$SECTIONS")"

assert_allow "Refs: #N on its own line accepted" "$GATED" \
  "$(gh_body $'Refs: #1234'"$SECTIONS")"
assert_allow "Relates to: #N on its own line accepted" "$GATED" \
  "$(gh_body $'Relates to: #1234'"$SECTIONS")"
assert_allow "Refs: owner/repo#N accepted" "$GATED" \
  "$(gh_body $'Refs: melodic-software/standards#5'"$SECTIONS")"
assert_allow "Refs: marker indented three spaces accepted" "$GATED" \
  "$(gh_body $'   REFS:  #5  '"$SECTIONS")"

assert_allow "Linear closing link line accepted" "$GATED" \
  "$(gh_body $'Closes ENG-123'"$SECTIONS")"
assert_allow "Linear non-closing link line (no colon) accepted" "$GATED" \
  "$(gh_body $'Refs ENG-123'"$SECTIONS")"
assert_allow "Jira non-closing link line accepted" "$GATED" \
  "$(gh_body $'Refs: SW2-12345'"$SECTIONS")"
assert_allow "Relates to: with a tracker key accepted" "$GATED" \
  "$(gh_body $'Relates to: SW2-7'"$SECTIONS")"
assert_allow "local-markdown non-closing link line accepted" "$GATED" \
  "$(gh_body $'Refs: local-markdown:local/markdown#7'"$SECTIONS")"

assert_block "negated closer blocks" "$GATED" \
  "$(gh_body $'This does not close #5.'"$SECTIONS")"
assert_block "negated closer blocks even beside a Refs: marker" "$GATED" \
  "$(gh_body $'Refs: #5\n\nThis PR deliberately never fixes #5.'"$SECTIONS")"
assert_block "negated closer blocks even beside a real closing keyword" "$GATED" \
  "$(gh_body $'Closes #4\n\nThis is not meant to resolve #5 here.'"$SECTIONS")"
printf '%s\n' "Refs: #5"$'\n\n'"This doesn't close #5.$SECTIONS" >"$GATED/negated-apostrophe.md"
assert_block "an n't contraction negates a closer" "$GATED" \
  "gh pr create -t T --body-file negated-apostrophe.md"
printf '%s\n' "Refs: #5"$'\n\n'$'This doesn\xe2\x80\x99t close #5.'"$SECTIONS" >"$GATED/negated-typographic.md"
assert_block "a typographic-apostrophe contraction negates a closer" "$GATED" \
  "gh pr create -t T --body-file negated-typographic.md"
assert_allow "\"not only\" is affirmative" "$GATED" \
  "$(gh_body $'This not only closes #5 but more.'"$SECTIONS")"
assert_allow "a negation before the last comma does not reach the closer" "$GATED" \
  "$(gh_body $'Not a draft, closes #5'"$SECTIONS")"
assert_allow "a negation more than five words back does not reach the closer" "$GATED" \
  "$(gh_body $'Not one two three four five closes #5'"$SECTIONS")"
printf '%s\n' $'Closes #4\n\nThe template example `does not close #5` is shown.'"$SECTIONS" >"$GATED/negated-inline.md"
assert_allow "a negated closer inside inline code is masked" "$GATED" \
  "gh pr create -t T --body-file negated-inline.md"

run "$GATED" "$(gh_body $'This does not close #5. We never fix #6.\nIt does not close #5 either.'"$SECTIONS")"
if [[ "$ERR" == *'Negated closing reference ("close #5" (trigger "not"), "fix #6" (trigger "never")): GitHub still auto-closes'* &&
  "$ERR" != *'No closing line'* ]]; then
  ok "negated-closer message lists each distinct closer once with its trigger, and nothing about missing linkage"
else
  fail "negated-closer message wrong: $ERR"
fi

assert_allow "trailing word char after #N is not a match" "$GATED" \
  "$(gh_body $'Refs: #5\n\nThis does not close #12abc.'"$SECTIONS")"
assert_allow "keyword glued to a preceding word is not a match" "$GATED" \
  "$(gh_body $'Refs: #5\n\nThis does not unclose #5.'"$SECTIONS")"

assert_allow "a negated closer inside a terminated comment is stripped" "$GATED" \
  "$(gh_body $'Refs: #5\n\n<!-- This does not close #5. -->'"$SECTIONS")"
assert_allow "an unterminated comment swallows a later negated closer" "$GATED" \
  "$(gh_body $'Refs: #5\n<!-- oops\nThis does not close #5.'"$SECTIONS")"
assert_block "a negated closer beside a comment still blocks" "$GATED" \
  "$(gh_body $'This does not close #5 <!-- issue -->'"$SECTIONS")"

printf '%s\n' "$BAD" >"$GATED/body.md"
assert_block "--body-file reads the file" "$GATED" "gh pr create -t T --body-file body.md"
assert_block "cwd with a trailing newline still reads a relative --body-file" \
  "$GATED"$'\n' "gh pr create -t T --body-file body.md"
printf '%s\n' "$GOOD" >"$GATED/good.md"
assert_allow "--body-file with a compliant file allowed" "$GATED" "gh pr create -t T -F good.md"
assert_allow "--body-file naming a missing file allowed" "$GATED" "gh pr create -t T -F absent.md"

assert_block "--body-file - reads the sole heredoc" "$GATED" \
  "$(printf "gh pr create -t T --body-file - <<'EOF'\n%s\nEOF\n" "$BAD")"
assert_allow "--body-file - with a compliant heredoc allowed" "$GATED" \
  "$(printf "gh pr create -t T --body-file - <<'EOF'\n%s\nEOF\n" "$GOOD")"
assert_block "--body \$(cat <<EOF) substitution is read" "$GATED" \
  "$(printf "gh pr create -t T --body \"\$(cat <<'EOF'\n%s\nEOF\n)\"\n" "$BAD")"
assert_allow "two heredocs are undeterminable" "$GATED" \
  "$(printf "cat <<'A' >x\njunk\nA\ngh pr create -t T --body-file - <<'EOF'\n%s\nEOF\n" "$BAD")"
assert_block "an unterminated heredoc is refused by the reader" "$GATED" \
  "$(printf "gh pr create -t T --body-file - <<'EOF'\n%s\n" "$GOOD")"
if [[ "$ERR" == *'got no parse'*'unclosed here-document'* || "$ERR" == *'got no parse (a here-doc with no closing delimiter line'* ]]; then
  ok "the refusal names the unclosed here-doc"
else
  fail "the refusal for an unterminated heredoc: [$ERR]"
fi
assert_allow "a variable body is undeterminable" "$GATED" 'gh pr create -t T --body "$BODY"'
assert_allow "--fill carries no body flag" "$GATED" "gh pr create -t T --fill"
assert_allow "interactive create carries no body flag" "$GATED" "gh pr create"
assert_block "attached short-flag value is read" "$GATED" "$(printf "gh pr create -t T -b'%s'" "$BAD")"
assert_block "--body=VALUE form is read" "$GATED" "$(printf "gh pr create -t T --body='%s'" "$BAD")"
assert_allow "a trailing --body with no value is malformed, not empty" "$GATED" "gh pr create -t T --body"
assert_allow "a trailing --body-file with no value is malformed" "$GATED" "gh pr create -t T --body-file"
assert_allow "everything after -- is positional" "$GATED" "gh pr create -t T -- --body bad"
assert_allow "a body-file naming a directory is unreadable" "$GATED" "gh pr create -t T --body-file ."

assert_allow "a label value spelled --body is not the body" "$GATED" \
  "gh pr create -t T -l --body --fill"

assert_block "gh pr edit --body is gated" "$GATED" "$(printf "gh pr edit 5 --body '%s'" "$BAD")"
assert_block "gh pr edit --body-file is gated" "$GATED" "gh pr edit 5 --body-file body.md"
assert_allow "gh pr edit changing no body allowed" "$GATED" "gh pr edit 5 --add-label ready"
assert_allow "gh pr new alias with a compliant body allowed" "$GATED" \
  "$(printf "gh pr new -t T --body '%s'" "$GOOD")"

assert_block "env-assignment wrapper is unwrapped" "$GATED" "GH_TOKEN=x $PR_BAD"
assert_block "env(1) wrapper is unwrapped" "$GATED" "env GH_TOKEN=x $PR_BAD"
assert_block "sh -c operand is re-parsed" "$GATED" "bash -c \"$PR_BAD\""
assert_allow "--repo targets a repo whose gate is unknown" "$GATED" \
  "$(printf "gh pr create -R other/repo -t T --body '%s'" "$BAD")"
assert_allow "-R attached form is out of scope too" "$GATED" \
  "$(printf "gh pr create -Rother/repo -t T --body '%s'" "$BAD")"
assert_block "sudo wrapper is unwrapped" "$GATED" "sudo $PR_BAD"
assert_block "sudo -u root consumes its value" "$GATED" "sudo -u root $PR_BAD"
assert_block "sudo -uroot attaches its value" "$GATED" "sudo -uroot $PR_BAD"
assert_block "sudo --user=root attaches its value" "$GATED" "sudo --user=root $PR_BAD"
assert_block "sudo -- ends its own options" "$GATED" "sudo -- $PR_BAD"
assert_block "env -u VAR consumes its value" "$GATED" "env -u GH_TOKEN $PR_BAD"
assert_block "sudo -r role consumes its SELinux value" "$GATED" "sudo -r staff_r $PR_BAD"
assert_block "sudo -t type consumes its SELinux value" "$GATED" "sudo -t sysadm_t $PR_BAD"

assert_allow "env -C moves the directory" "$GATED" "env -C $UNGATED $PR_BAD"
assert_allow "env --chdir= moves the directory" "$GATED" "env --chdir=$UNGATED $PR_BAD"
assert_allow "sudo -D moves the directory" "$GATED" "sudo -D $UNGATED $PR_BAD"
assert_allow "sudo -R moves the filesystem root" "$GATED" "sudo -R $UNGATED $PR_BAD"

assert_block "env -S operand is re-parsed" "$GATED" "env -S \"$PR_BAD\""
assert_block "env --split-string= operand is re-parsed" "$GATED" "env --split-string=\"$PR_BAD\""
assert_allow "env -S carrying a compliant body allowed" "$GATED" "env -S \"$PR_GOOD\""
assert_block "env -S prefix splices the trailing argv" "$GATED" \
  "$(printf "env -S 'gh pr create' -t T --body '%s'" "$BAD")"
assert_block "env --split-string= prefix splices the trailing argv" "$GATED" \
  "env --split-string='gh pr create' -t T --body-file body.md"
assert_allow "a spliced compliant body is allowed" "$GATED" \
  "$(printf "env -S 'gh pr create' -t T --body '%s'" "$GOOD")"

assert_block "command -p is an execution wrapper" "$GATED" "command -p $PR_BAD"
assert_allow "command -v runs nothing" "$GATED" "command -v $PR_BAD"

assert_block "a sudo-wrapped cd does not poison later segments" "$GATED" "sudo cd /tmp || $PR_BAD"
assert_block "an env-wrapped cd does not poison later segments" "$GATED" "env cd /tmp && $PR_BAD"
assert_allow "command cd relocates the current shell" "$GATED" "command cd $UNGATED && $PR_BAD"
assert_allow "builtin cd relocates the current shell" "$GATED" "builtin cd $UNGATED && $PR_BAD"
assert_allow "eval cd relocates the current shell" "$GATED" "eval cd $UNGATED && $PR_BAD"
assert_allow "command -p cd executes the builtin" "$GATED" "command -p cd $UNGATED && $PR_BAD"
assert_block "command -v cd only prints, so nothing moves" "$GATED" "command -v cd && $PR_BAD"

assert_allow "env --help runs nothing" "$GATED" "env --help $PR_BAD"
assert_allow "env --version runs nothing" "$GATED" "env --version $PR_BAD"
assert_allow "sudo -V runs nothing" "$GATED" "sudo -V $PR_BAD"

assert_allow "an unrecognized sudo option bails" "$GATED" "sudo --future-option x $PR_BAD"
assert_allow "an unrecognized sudo shorthand bails" "$GATED" "sudo -Z $PR_BAD"
assert_block "recognized sudo booleans are stepped over" "$GATED" "sudo -EH $PR_BAD"
assert_block "recognized env booleans are stepped over" "$GATED" "env -i $PR_BAD"
assert_block "env --block-signal takes no separate word" "$GATED" "env --block-signal $PR_BAD"
assert_block "env --ignore-signal=SIG is attached" "$GATED" "env --ignore-signal=TERM $PR_BAD"
assert_block "sudo -B is a boolean" "$GATED" "sudo -B $PR_BAD"

assert_block "sudo -Eu root is a cluster ending in a value" "$GATED" "sudo -Eu root $PR_BAD"
assert_block "sudo -Euroot attaches the clustered value" "$GATED" "sudo -Euroot $PR_BAD"
assert_block "env -iu VAR is a cluster ending in a value" "$GATED" "env -iu GH_TOKEN $PR_BAD"
assert_allow "a chdir letter inside a cluster still moves the directory" "$GATED" "env -iC $UNGATED $PR_BAD"

assert_allow "sudo -i is login mode" "$GATED" "sudo -i $PR_BAD"
assert_allow "sudo --login is login mode" "$GATED" "sudo --login $PR_BAD"
assert_block "sudo -s keeps the current directory" "$GATED" "sudo -s $PR_BAD"

for spelling in "gh.exe" "/usr/bin/gh" "./gh" "/c/Program Files/GitHub CLI/gh.exe"; do
  assert_block "'$spelling' is the same call" "$GATED" \
    "$(printf "'%s' pr create -t T --body '%s'" "$spelling" "$BAD")"
done
assert_allow "a command merely containing gh is not gh" "$GATED" \
  "npm run lighthouse-prod --body bad"

printf '%s\n' "$GOOD" >"$OTHER/bad.md"
assert_allow "cd retargets a relative --body-file" "$GATED" \
  "cd $OTHER && gh pr create -t T --body-file bad.md"
assert_allow "cd into an ungated repo is not gated" "$GATED" \
  "cd $UNGATED && $(gh_body "$BAD")"
assert_allow "pushd counts as a directory change" "$GATED" \
  "pushd $UNGATED && $(gh_body "$BAD")"
assert_allow "a cd inside sh -c still counts" "$GATED" \
  "bash -c \"cd $UNGATED && gh pr create -t T --body 'bad'\""
assert_block "a cd AFTER the gh call does not excuse it" "$GATED" \
  "$(gh_body "$BAD") && cd $UNGATED"

assert_block "-db takes the next word as the body" "$GATED" \
  "$(printf "gh pr create -db '%s'" "$BAD")"
assert_block "-dbVALUE takes the rest of the word" "$GATED" "$(printf "gh pr create -db'%s'" "$BAD")"
assert_block "-dF takes the next word as the body file" "$GATED" "gh pr create -dF body.md"
assert_block "-dFVALUE takes the rest of the word" "$GATED" "gh pr create -dFbody.md"
assert_allow "-dF with a compliant file allowed" "$GATED" "gh pr create -dF good.md"
assert_allow "-dR retargets the repo" "$GATED" \
  "$(printf "gh pr create -dR other/repo -t T --body '%s'" "$BAD")"
assert_allow "a value-taking shorthand before b consumes the body word" "$GATED" \
  "gh pr create -tb T"
assert_allow "an unknown shorthand letter is not guessed at" "$GATED" \
  "$(printf "gh pr create -zb '%s'" "$BAD")"
assert_allow "a trailing value-taking cluster has nothing to take" "$GATED" "gh pr create -t T -db"

assert_block "--body-file=X attached form" "$GATED" "gh pr create -t T --body-file=body.md"
assert_block "-FX attached form" "$GATED" "gh pr create -t T -Fbody.md"
assert_block "an absolute body-file path is read" "$GATED" "gh pr create -t T --body-file $GATED/body.md"
assert_allow "an absolute path to a compliant body allowed" "$GATED" \
  "gh pr create -t T --body-file $GATED/good.md"

printf '%s\n' "$BAD" >"$GATED_YAML/body.md"
assert_block "a .yaml gate workflow enforces too" "$GATED_YAML" "gh pr create -t T --body-file body.md"
printf '%s\n' "$BAD" >"$GATED_COMPOSITE/body.md"
assert_block "the report-ci-status composite enforces too" "$GATED_COMPOSITE" "gh pr create -t T --body-file body.md"

locale_case() {
  local label="$1" body="$2" payload utf c
  printf '%s' "$body" >"$GATED/u.md"
  payload=$(mk_payload "$GATED" "gh pr create -t T --body-file u.md")
  printf '%s' "$payload" | LC_ALL=en_US.UTF-8 bash "$HOOK" >/dev/null 2>&1
  utf=$?
  printf '%s' "$payload" | LC_ALL=C bash "$HOOK" >/dev/null 2>&1
  c=$?
  if ((utf == 2 && c == 2)); then
    ok "$label (locale-independent)"
  else
    fail "$label: utf8 rc=$utf, C rc=$c (both should block)"
  fi
}

locale_case "NBSP between keyword and issue" $'This does not close:\xc2\xa0#5.'"$SECTIONS"
locale_case "em space between keyword and issue" $'This does not close\xe2\x80\x83#5.'"$SECTIONS"

printf 'Closes #5\r\n\r\n## Summary\r\n\r\nx\r\n\r\n## Fix\r\n\r\nx\r\n\r\n## Verification\r\n\r\nx\r\n\r\n## Related\r\n\r\n- x\r\n' >"$GATED/crlf-good.md"
printf 'Refs: #5\r\n\r\nThis does not close #5.\r\n' >"$GATED/crlf-bad.md"
assert_allow "a CRLF body validates" "$GATED" "gh pr create -t T --body-file crlf-good.md"
assert_block "a CRLF body still fails when it should" "$GATED" "gh pr create -t T --body-file crlf-bad.md"

timed_run() {
  local label="$1" file="$2" want="$3" t0 t1 ms
  t0=${EPOCHREALTIME:-}
  run "$GATED" "gh pr create -t T --body-file $file"
  t1=${EPOCHREALTIME:-}
  if ((RC != want)); then
    fail "$label: expected rc=$want, got rc=$RC"
  elif [[ -z "$t0" || -z "$t1" ]]; then
    echo "SKIP: EPOCHREALTIME unavailable -- $label timing not measured"
  else
    ms=$(awk -v s="${t0/,/.}" -v e="${t1/,/.}" 'BEGIN{printf "%d", (e-s)*1000}')
    if ((ms < 8000)); then
      ok "$label judged in ${ms}ms (hooks.json timeout is 15s)"
    else
      fail "$label took ${ms}ms -- exceeds the 8s bound"
    fi
  fi
}

{
  printf 'Closes #5\n\n'
  dense_i=0
  while ((dense_i < 16000)); do
    printf 'aa\n'
    dense_i=$((dense_i + 1))
  done
  printf '\nThis does not close #6.\n'
} >"$GATED/dense.md"
timed_run "16000 two-char-line body" dense.md 2

blank_run="$(printf '%20000s' '')"
printf 'Closes #5\n\n## Summary\n\nx%s\n\n## Fix\n\nx\n\n## Verification\n\nx\n\n## Related\n\n- x\n' "$blank_run" >"$GATED/blanks.md"
timed_run "20000 trailing blanks" blanks.md 0

for tmp_case in "compliant:$GOOD:0" "blocked:$BAD:2" "dense:@dense.md:2"; do
  tmp_name="${tmp_case%%:*}"
  tmp_rest="${tmp_case#*:}"
  tmp_want="${tmp_rest##*:}"
  tmp_body="${tmp_rest%:*}"
  if [[ "$tmp_body" == @* ]]; then
    tmp_cmd="gh pr create -t T --body-file ${tmp_body#@}"
  else
    tmp_cmd="$(gh_body "$tmp_body")"
  fi
  tmp_dir="$(mktemp -d "$WORK/tmp.XXXX")" || exit 2
  tmp_payload=$(mk_payload "$GATED" "$tmp_cmd")
  tmp_rc=0
  (cd "$UNRELATED" && printf '%s' "$tmp_payload" | TMPDIR="$tmp_dir" bash "$HOOK" >/dev/null 2>&1) || tmp_rc=$?
  tmp_left="$(ls -A "$tmp_dir")"
  if ((tmp_rc != tmp_want)); then
    fail "$tmp_name body: expected rc=$tmp_want, got rc=$tmp_rc"
  elif [[ -n "$tmp_left" ]]; then
    fail "$tmp_name body left files in TMPDIR: $tmp_left"
  else
    ok "$tmp_name body leaves TMPDIR empty"
  fi
done

export LC_ALL=C
# shellcheck source=pr-linkage-validator.sh
source "$HOOK_DIR/pr-linkage-validator.sh"
expect_split() {
  local name="$1" text="$2"
  shift 2
  linkage::split_lines "$text"
  if ((${#LINKAGE_LINES[@]} != $#)); then
    fail "$name: expected $# elements, got ${#LINKAGE_LINES[@]}"
    return
  fi
  local i=0
  for want in "$@"; do
    if [[ "${LINKAGE_LINES[i]}" != "$want" ]]; then
      fail "$name: element $i mismatch"
      return
    fi
    i=$((i + 1))
  done
  ok "$name"
}
expect_split "empty text is one empty element" "" ""
expect_split "no trailing newline still yields the last line" $'a\nb' a b
expect_split "trailing newline yields a final empty element" $'a\nb\n' a b ""
expect_split "only a newline is two empty elements" $'\n' "" ""
split_pad="$(printf 'x%.0s' {1..16000})"
expect_split "text past the here-string limit splits the same" "$split_pad"$'\nb\n' "$split_pad" b ""

unlinked_body=$'Some prose.\n\n## Summary\ns\n\n## Fix\nf\n\n## Verification\nv\n\n## Related\nr\n'
if linkage::problems "$unlinked_body"; then
  fail "linkage::problems passed a body with no closing line"
elif [[ "${LINKAGE_PROBLEMS[*]}" == *"No closing line"* ]]; then
  ok "linkage::problems reports missing linkage on a body with every section"
else
  fail "linkage::problems did not name the missing closing line: ${LINKAGE_PROBLEMS[*]}"
fi
if linkage::problems $'Closes #5\n\n## Summary\ns\n'; then
  fail "linkage::problems passed a body missing three sections"
elif [[ "${LINKAGE_PROBLEMS[*]}" == *'Missing a "## Fix" section.'* ]]; then
  ok "linkage::problems reports a missing contract section"
else
  fail "linkage::problems did not name the missing Fix section: ${LINKAGE_PROBLEMS[*]}"
fi
if linkage::blocking_problems "$unlinked_body"; then
  ok "linkage::blocking_problems allows a body with no closing line"
else
  fail "linkage::blocking_problems blocked an advisory-only body: ${LINKAGE_PROBLEMS[*]}"
fi

for bullet_ref in '- Refs: #1234' '* Relates to: #1234' '+ Refs: melodic-software/standards#5' '  - Refs: #1234'; do
  if linkage::problems "${bullet_ref}${SECTIONS}"; then
    ok "linkage::problems accepts bulleted marker '${bullet_ref}'"
  else
    fail "linkage::problems rejected bulleted marker '${bullet_ref}': ${LINKAGE_PROBLEMS[*]}"
  fi
done
for bad_bullet_ref in '- Refs: #1234 extra prose' '* Relates to: #1234 trailing prose' '-Refs: #1234'; do
  if linkage::problems "${bad_bullet_ref}${SECTIONS}"; then
    fail "linkage::problems accepted invalid bulleted marker '${bad_bullet_ref}'"
  elif [[ "${LINKAGE_PROBLEMS[*]}" == *"No closing line"* ]]; then
    ok "linkage::problems rejects invalid bulleted marker '${bad_bullet_ref}'"
  else
    fail "linkage::problems gave unexpected error for '${bad_bullet_ref}': ${LINKAGE_PROBLEMS[*]}"
  fi
done

{
  printf 'Closes #5\n\n'
  perf_i=0
  while ((perf_i < 1000)); do
    printf 'filler line %d with several words on it\n' "$perf_i"
    perf_i=$((perf_i + 1))
  done
  printf '\n## Summary\n\nx\n\n## Fix\n\nx\n\n## Verification\n\nx\n\n## Related\n\n- x\n'
} >"$GATED/big.md"
timed_run "1000-line body" big.md 0

{
  yes w | head -n 30000 | tr '\n' ' '
  printf 'closes #1\n\n## Summary\n\nx\n\n## Fix\n\nx\n\n## Verification\n\nx\n\n## Related\n\n- x\n'
} >"$GATED/long-words.md"
timed_run "30000-word line ending in closes #1" long-words.md 0

{
  yes "\`w\`" | head -n 15000 | tr '\n' ' '
  printf 'closes #1\n\n## Summary\n\nx\n\n## Fix\n\nx\n\n## Verification\n\nx\n\n## Related\n\n- x\n'
} >"$GATED/long-spans.md"
timed_run "15000 inline spans on a line ending in closes #1" long-spans.md 0

{
  printf 'This does not close #5.\n<!--\n'
  printf '\n%.0s' {1..65400}
  printf 'x'
} >"$GATED/long-newlines.md"
timed_run "a negated closer, an unterminated comment, 65400 newlines and x" long-newlines.md 2

{
  printf 'This does not close #5.\n```\n'
  printf '\n%.0s' {1..65400}
  printf 'x'
} >"$GATED/long-fence.md"
timed_run "a negated closer, an unclosed fence, 65400 newlines and x" long-fence.md 2

old_chomp_to() {
  local __plv_dest="$1" __plv_s="$2"
  while [[ "$__plv_s" == *$'\n' ]]; do __plv_s="${__plv_s%$'\n'}"; done
  printf -v "$__plv_dest" '%s' "$__plv_s"
}
old_negation_trigger_to() {
  local __plv_dest="$1" tail="${2##*[.!?;,]}" lower n first i
  local -a words=()
  printf -v "$__plv_dest" '%s' ""
  tail="${tail//$'\xe2\x80\x99'/\'}"
  while [[ "$tail" =~ $_PLV_WORD_ERE ]]; do
    words+=("${BASH_REMATCH[0]}")
    tail="${tail#*"${BASH_REMATCH[0]}"}"
  done
  n=${#words[@]}
  first=0
  ((n > 5)) && first=$((n - 5))
  for ((i = first; i < n; i++)); do
    lower="${words[i],,}"
    [[ "$lower" == not ]] && ((i + 1 < n)) && [[ "${words[i + 1],,}" == only ]] && continue
    case "$lower" in
      not | never | no | without | deliberately | intentionally | *"n't")
        printf -v "$__plv_dest" '%s' "${words[i]}"
        return 0
        ;;
      *) ;;
    esac
  done
}

diff_chomp_inputs=("" $'\n' $'\n\n\n' "x" $'x\n' $'x\n\n\n' $'\nx' $'a\n\nb\n\n' $'a\r\n' $'  \n \n' $'\n\nx\n')
diff_chomp_inputs+=($'\xff\n' $'a\xff\n\n' $'\xc3\n' $'\xe2\x80\n\n\n')
printf -v diff_nl_run '%300s' ''
diff_nl_run="${diff_nl_run// /$'\n'}"
diff_chomp_inputs+=("$diff_nl_run" "x$diff_nl_run" "x${diff_nl_run}y$diff_nl_run" "$(printf 'a\n%.0s' {1..50})")
diff_chomp_bad=0
_old="" _new=""
for diff_in in "${diff_chomp_inputs[@]}"; do
  old_chomp_to _old "$diff_in"
  linkage::chomp_to _new "$diff_in"
  [[ "$_old" == "$_new" ]] || diff_chomp_bad=$((diff_chomp_bad + 1))
done
if ((diff_chomp_bad == 0)); then
  ok "chomp_to matches the old loop on ${#diff_chomp_inputs[@]} inputs, an all-newline string included"
else
  fail "chomp_to differs from the old loop on $diff_chomp_bad of ${#diff_chomp_inputs[@]} inputs"
fi
linkage::chomp_to _new $'\n\n\n'
if [[ -z "$_new" ]]; then
  ok "an all-newline input chomps to the empty string"
else
  fail "an all-newline input chomped to '$_new'"
fi

diff_neg_inputs=(
  "" "closes" "we do not " "this does not only " "not only " "We never, ever " "No. Fixes "
  "this does not close it; instead " "isn't " "it isn’t " "don't want to " "'not' " "''not "
  "a b c d e not " "not a b c d e " "not a b c d " "without any of the other words " "x-not " "n't "
  "deliberately  ,  intentionally  " "never only " "not not only " "!!! " "word1 word2 not 3 4 " "a'b'c not " "'' ' ''' "
  "Not Only the first " "the NEVER of it " "intentionally; just " "tab	not	"
  "$(printf 'w %.0s' {1..2000})" "not $(printf 'w %.0s' {1..2000})" "$(printf 'w %.0s' {1..2000})not "
  "$(printf 'w.%.0s' {1..300})not " "$(printf '%1000s' '')not "
)
diff_neg_bad=0
for diff_in in "${diff_neg_inputs[@]}"; do
  old_negation_trigger_to _old "$diff_in"
  negation_trigger_to _new "$diff_in"
  [[ "$_old" == "$_new" ]] || {
    diff_neg_bad=$((diff_neg_bad + 1))
    echo "  differs on: ${diff_in:0:60}: old='$_old' new='$_new'" >&2
  }
done
if ((diff_neg_bad == 0)); then
  ok "negation_trigger_to matches the old function on ${#diff_neg_inputs[@]} inputs"
else
  fail "negation_trigger_to differs from the old function on $diff_neg_bad of ${#diff_neg_inputs[@]} inputs"
fi

STUB="$WORK/stub-bin"
mkdir -p "$STUB"
jq_stub_ok=1
BASH_ABS="${BASH:-$(command -v bash)}"
for tool in dirname tr; do
  if tool_path="$(command -v "$tool" 2>/dev/null)" && [[ -n "$tool_path" ]]; then
    cp "$tool_path" "$STUB/" 2>/dev/null || jq_stub_ok=0
  else
    jq_stub_ok=0
  fi
done
if ((jq_stub_ok)) && [[ -x "$BASH_ABS" ]] && ! PATH="$STUB" command -v jq >/dev/null 2>&1; then
  payload=$(mk_payload "$GATED" "$(gh_body "$BAD")")
  if (printf '%s' "$payload" | PATH="$STUB" "$BASH_ABS" "$HOOK" >/dev/null 2>&1); then
    ok "a missing jq fails open"
  else
    fail "a missing jq did not fail open"
  fi
  JQ_DATA="$WORK/jq-data"
  mkdir -p "$JQ_DATA/skip-notices"
  first=$(printf '%s' "$payload" | PATH="$STUB" CLAUDE_PLUGIN_DATA="$JQ_DATA" "$BASH_ABS" "$HOOK" 2>/dev/null)
  second=$(printf '%s' "$payload" | PATH="$STUB" CLAUDE_PLUGIN_DATA="$JQ_DATA" "$BASH_ABS" "$HOOK_DIR/pr-linkage-mcp-gate.sh" 2>/dev/null)
  if [[ "$first" == *systemMessage* && -z "$second" ]]; then
    ok "one jq notice per session across the plugin's hooks"
  else
    fail "jq notice not shared across hooks: first=$first second=$second"
  fi
else
  echo "SKIP: could not build a jq-free PATH -- missing-jq fail-open not measured"
fi

payload=$(mk_payload "$GATED" "$(gh_body "$BAD")")
if (cd "$UNRELATED" &&
  CLAUDE_PLUGIN_OPTION_PR_BODY_LINKAGE_GATE_ENABLED=false bash "$HOOK" <<<"$payload" >/dev/null 2>&1); then
  ok "kill switch disables the gate"
else
  fail "kill switch did not disable the gate"
fi

HOOKS_JSON="$HOOK_DIR/hooks.json"
BPS_MAX=$(sed -n 's/^HOOK_BPS_TIMEOUT_MAX=\([0-9]*\)$/\1/p' "$HOOK_DIR/hook-bash-parse.sh")
[[ "$BPS_MAX" =~ ^[1-9][0-9]*$ ]] || fail "hook-bash-parse.sh declares no HOOK_BPS_TIMEOUT_MAX"
BPS_FN=$(sed -n '/^hook::_bps_shfmt_to() {$/,/^}$/p' "$HOOK_DIR/hook-bash-parse.sh")
BPS_READS=$(grep -cE '(shfmt|"\$__hu_bs_sh") -ln (bash|zsh)' <<<"$BPS_FN")
BPS_SHARED=$(grep -cF '(timeout "$__hu_bs_left")' <<<"$BPS_FN")
BPS_BOUNDS=$((BPS_READS - BPS_SHARED))
if ((BPS_READS > 0 && BPS_BOUNDS > 0)); then
  ok "hook::_bps_shfmt_to reads through shfmt $BPS_READS times, $BPS_SHARED of them on the time the parse left: $BPS_BOUNDS full bound(s)"
else
  fail "hook::_bps_shfmt_to: $BPS_READS shfmt reads and $BPS_SHARED on the time the parse left give no bound count"
fi
rows_checked=0
while IFS=$'\t' read -r row_script row_timeout; do
  row_script=${row_script##*/}
  grep -q 'source "$HOOK_DIR/hook-bash-parse.sh"' "$HOOK_DIR/$row_script" || continue
  rows_checked=$((rows_checked + 1))
  row_cap=$(sed -n 's/^hook::bps_cap_timeout \([0-9]*\)$/\1/p' "$HOOK_DIR/$row_script")
  row_cap=${row_cap:-$BPS_MAX}
  if ((BPS_BOUNDS * row_cap + 4 <= row_timeout)); then
    ok "$row_script: $BPS_BOUNDS shfmt read bound(s) of $row_cap s leave 4 s of its $row_timeout s row timeout"
  else
    fail "$row_script: $BPS_BOUNDS shfmt read bound(s) of $row_cap s do not leave 4 s of its $row_timeout s row timeout; call hook::bps_cap_timeout"
  fi
done < <(jq -r '.hooks[][] | .hooks[] | select(.args != null) | [(.args[] | select(endswith(".sh"))), (.timeout // 600)] | @tsv' "$HOOKS_JSON" | tr -d '\r')
((rows_checked >= 3)) || fail "only $rows_checked hook rows run a script that reads commands through shfmt"

if command -v node >/dev/null 2>&1; then
  MOCK_STD="$WORK/mock-standards"
  mkdir -p "$MOCK_STD/components/repo-preflight"
  MOCK_LOG="$WORK/mock-preflight.log"
  cat >"$MOCK_STD/components/repo-preflight/cli.mjs" <<'EOF'
import { appendFileSync, readFileSync } from "node:fs";
import process from "node:process";

const args = process.argv.slice(2);
const logFile = process.env.MOCK_PREFLIGHT_LOG;
if (logFile) {
  appendFileSync(logFile, JSON.stringify({ source: process.env.MOCK_TAG || "env", args }) + "\n");
}
if (process.env.MOCK_MODE === "config-error") {
  process.stderr.write("repo-preflight: error: simulated config error\n");
  process.exitCode = 2;
} else if (process.env.MOCK_MODE === "crash") {
  process.stderr.write("Error: simulated uncaught crash\n");
  process.exitCode = 1;
} else if (process.env.MOCK_MODE === "title-only-error") {
  process.stdout.write(JSON.stringify({
    ok: false,
    diagnostics: [{ checkId: "pr-contract", severity: "error", message: "[title-not-conventional] title: bad title" }],
  }) + "\n");
  process.exitCode = 1;
} else {
  const titleIdx = args.indexOf("--title");
  const bodyIdx = args.indexOf("--body-file");
  const title = titleIdx >= 0 ? args[titleIdx + 1] : "";
  const body = bodyIdx >= 0 ? readFileSync(args[bodyIdx + 1], "utf8") : "";
  const diagnostics = [];
  if (!/^(feat|fix|chore)(\([^)]+\))?: .+/.test(title)) {
    diagnostics.push({ checkId: "pr-contract", severity: "error", message: "[title-not-conventional] title: invalid title" });
  }
  if (/does not close #/i.test(body)) {
    diagnostics.push({ checkId: "pr-contract", severity: "error", message: "[negated-closing-keyword] body: negated closer" });
  }
  const ok = diagnostics.length === 0;
  process.stdout.write(JSON.stringify({ ok, diagnostics }) + "\n");
  process.exitCode = ok ? 0 : 1;
}
EOF

  run_env() {
    local repo="$1" cmd="$2" payload
    shift 2
    payload=$(mk_payload "$repo" "$cmd")
    ERR=$(cd "$UNRELATED" && env "$@" bash "$HOOK" <<<"$payload" 2>&1 >/dev/null)
    RC=$?
  }

  : >"$MOCK_LOG"
  run_env "$GATED" "gh pr create --title 'feat(hooks): ok' --body '$GOOD'" STANDARDS_DIR="$MOCK_STD" MOCK_PREFLIGHT_LOG="$MOCK_LOG"
  if ((RC == 0)) && grep -q '"--repo"' "$MOCK_LOG" && grep -q '"--json"' "$MOCK_LOG"; then
    ok "delegation to mock cli.mjs allows valid title + body and passes --repo and --json"
  else
    fail "mock delegation allow failed (rc=$RC, err=$ERR, log=$(cat "$MOCK_LOG"))"
  fi

  run_env "$GATED" "gh pr create --title 'bad title' --body '$GOOD'" STANDARDS_DIR="$MOCK_STD" MOCK_PREFLIGHT_LOG="$MOCK_LOG"
  if ((RC == 2)) && [[ "$ERR" == *"[title-not-conventional]"* ]]; then
    ok "delegation blocks on invalid PR title reported by cli.mjs"
  else
    fail "mock delegation title block failed (rc=$RC, err=$ERR)"
  fi

  run_env "$GATED" "gh pr create --title 'feat(hooks): ok' --body '$BAD'" STANDARDS_DIR="$MOCK_STD"
  if ((RC == 2)) && [[ "$ERR" == *"[negated-closing-keyword]"* ]]; then
    ok "delegation blocks on negated closing keyword passed via inline --body"
  else
    fail "mock delegation inline body block failed (rc=$RC, err=$ERR)"
  fi

  run_env "$GATED" "gh pr create --title 'feat(hooks): ok' --body-file body.md" STANDARDS_DIR="$MOCK_STD"
  if ((RC == 2)) && [[ "$ERR" == *"[negated-closing-keyword]"* ]]; then
    ok "delegation blocks on negated closing keyword passed via --body-file"
  else
    fail "mock delegation body-file block failed (rc=$RC, err=$ERR)"
  fi

  run_env "$GATED" "gh pr edit 5 --body '$BAD'" STANDARDS_DIR="$MOCK_STD"
  if ((RC == 2)) && [[ "$ERR" == *"[negated-closing-keyword]"* ]]; then
    ok "delegation blocks body-only gh pr edit on body diagnostic"
  else
    fail "mock delegation body-only edit block failed (rc=$RC, err=$ERR)"
  fi

  run_env "$GATED" "gh pr edit 5 --body '$GOOD'" STANDARDS_DIR="$MOCK_STD" MOCK_MODE="title-only-error"
  if ((RC == 0)); then
    ok "delegation ignores title-only diagnostics when gh pr edit passes no --title"
  else
    fail "body-only gh pr edit should ignore title diagnostics (rc=$RC, err=$ERR)"
  fi

  run_env "$GATED" "gh pr create --title 'feat(hooks): ok' --body '$BAD'" STANDARDS_DIR="$MOCK_STD" MOCK_MODE="config-error"
  if ((RC == 2)) && [[ "$ERR" == *"Negated closing reference"* ]]; then
    ok "config error (exit 2) from cli.mjs falls back cleanly to local pr-linkage-validator.sh"
  else
    fail "config error fallback failed (rc=$RC, err=$ERR)"
  fi

  run_env "$GATED" "gh pr create --title 'feat(hooks): ok' --body '$BAD'" STANDARDS_DIR="$MOCK_STD" MOCK_MODE="crash"
  if ((RC == 2)) && [[ "$ERR" == *"Negated closing reference"* ]]; then
    ok "CLI crash (exit 1 with empty stdout) fails closed via local pr-linkage-validator.sh"
  else
    fail "crash fallback failed (rc=$RC, err=$ERR)"
  fi

  deleg_tmp="$(mktemp -d "$WORK/deleg-tmp.XXXX")" || exit 2
  run_env "$GATED" "gh pr create --title 'feat(hooks): ok' --body '$GOOD'" STANDARDS_DIR="$MOCK_STD" TMPDIR="$deleg_tmp"
  if ((RC == 0)) && [[ -z "$(ls -A "$deleg_tmp")" ]]; then
    ok "delegation leaves TMPDIR empty"
  else
    fail "delegation TMPDIR check failed (rc=$RC, left=$(ls -A "$deleg_tmp"))"
  fi

  RES_REPO="$WORK/res-repo"
  new_repo "$RES_REPO" yml
  git -C "$RES_REPO" remote add origin https://github.com/acme-org/demo.git 2>/dev/null
  git -C "$RES_REPO" add -A 2>/dev/null
  git -C "$RES_REPO" -c user.name=test -c user.email=test@example.com commit -q -m init 2>/dev/null
  make_tagged_mock() {
    local dir="$1" tag="$2"
    mkdir -p "$dir/components/repo-preflight"
    sed "s/process.env.MOCK_TAG || \"env\"/\"$tag\"/" "$MOCK_STD/components/repo-preflight/cli.mjs" \
      >"$dir/components/repo-preflight/cli.mjs"
  }

  UNTRUSTED_REPO="$WORK/untrusted-repo"
  new_repo "$UNTRUSTED_REPO" yml
  PLANTED_GHQ="$WORK/planted-outside-ghq"
  make_tagged_mock "$PLANTED_GHQ/github.com/acme-org/standards" planted-local-ghq
  git -C "$UNTRUSTED_REPO" config --local ghq.root "$PLANTED_GHQ"
  make_tagged_mock "$UNTRUSTED_REPO/.git/info/lefthook-remotes/standards-main" planted-lefthook
  DECOY_GLOBAL_CFG="$WORK/decoy-global.gitconfig"
  printf '# ghq\n' >"$DECOY_GLOBAL_CFG"
  : >"$MOCK_LOG"
  run_env "$UNTRUSTED_REPO" "gh pr create --title 'bad title' --body '$GOOD'" GIT_CONFIG_GLOBAL="$DECOY_GLOBAL_CFG" PR_PREFLIGHT_STANDARDS_REPO="acme-org/standards" MOCK_PREFLIGHT_LOG="$MOCK_LOG"
  if ((RC == 0)) && [[ ! -s "$MOCK_LOG" ]]; then ok "untrusted repo-local ghq.root (outside repo) and non-opt-in lefthook-remotes never execute"; else fail "untrusted planted CLI executed (rc=$RC, err=$ERR, log=$(cat "$MOCK_LOG"))"; fi

  GHQ_ROOT_DIR="$WORK/ghq-root"
  GHQ_STD="$GHQ_ROOT_DIR/github.com/acme-org/standards"
  make_tagged_mock "$GHQ_STD" ghq
  GHQ_INC="$WORK/ghq-inc.gitconfig"
  git config --file "$GHQ_INC" ghq.root "$GHQ_ROOT_DIR"
  GHQ_CFG="$WORK/ghq.gitconfig"
  git config --file "$GHQ_CFG" include.path "$GHQ_INC"
  : >"$MOCK_LOG"
  run_env "$RES_REPO" "gh pr create --title 'bad title' --body '$GOOD'" GIT_CONFIG_GLOBAL="$GHQ_CFG" MOCK_PREFLIGHT_LOG="$MOCK_LOG"
  if ((RC == 0)) && [[ ! -s "$MOCK_LOG" ]]; then ok "ghq.root never executes without explicit PR_PREFLIGHT_STANDARDS_REPO"; else fail "ghq.root executed without slug (rc=$RC, err=$ERR, log=$(cat "$MOCK_LOG"))"; fi

  new_repo "$GHQ_STD" yml
  git -C "$GHQ_STD" add -A 2>/dev/null
  git -C "$GHQ_STD" -c user.name=test -c user.email=test@example.com commit -q -m init 2>/dev/null
  : >"$MOCK_LOG"
  run_env "$GHQ_STD" "gh pr create --title 'bad title' --body '$GOOD'" GIT_CONFIG_GLOBAL="$GHQ_CFG" PR_PREFLIGHT_STANDARDS_REPO="acme-org/standards" MOCK_PREFLIGHT_LOG="$MOCK_LOG"
  if ((RC == 0)) && [[ ! -s "$MOCK_LOG" ]]; then ok "ghq.root refuses cli.mjs inside the gated repository itself"; else fail "self-repo cli.mjs executed (rc=$RC, err=$ERR, log=$(cat "$MOCK_LOG"))"; fi

  GHQ_STD_WT="$WORK/ghq-std-wt"
  git -C "$GHQ_STD" worktree add -q -b std-wt "$GHQ_STD_WT" 2>/dev/null
  : >"$MOCK_LOG"
  run_env "$GHQ_STD_WT" "gh pr create --title 'bad title' --body '$GOOD'" GIT_CONFIG_GLOBAL="$GHQ_CFG" PR_PREFLIGHT_STANDARDS_REPO="acme-org/standards" MOCK_PREFLIGHT_LOG="$MOCK_LOG"
  if ((RC == 0)) && [[ ! -s "$MOCK_LOG" ]]; then ok "ghq.root refuses main-checkout cli.mjs from a linked worktree of the standards repo"; else fail "worktree self-repo cli.mjs executed (rc=$RC, err=$ERR, log=$(cat "$MOCK_LOG"))"; fi

  GHQ_LINK="$WORK/ghq-link"
  ln -s "$GHQ_ROOT_DIR" "$GHQ_LINK"
  : >"$MOCK_LOG"
  run_env "$GHQ_STD" "gh pr create --title 'bad title' --body '$GOOD'" GHQ_ROOT="$GHQ_LINK" PR_PREFLIGHT_STANDARDS_REPO="acme-org/standards" MOCK_PREFLIGHT_LOG="$MOCK_LOG"
  if ((RC == 0)) && [[ ! -s "$MOCK_LOG" ]]; then ok "symlinked GHQ_ROOT still refuses cli.mjs inside the gated repository"; else fail "symlinked GHQ_ROOT self-repo cli.mjs executed (rc=$RC, err=$ERR, log=$(cat "$MOCK_LOG"))"; fi

  : >"$MOCK_LOG"
  run_env "$RES_REPO" "gh pr create --title 'feat(hooks): ok' --body '$GOOD'" GIT_CONFIG_GLOBAL="$GHQ_CFG" PR_PREFLIGHT_STANDARDS_REPO="acme-org/standards" MOCK_PREFLIGHT_LOG="$MOCK_LOG"
  if ((RC == 0)) && grep -q '"source":"ghq"' "$MOCK_LOG"; then ok "resolution falls back to global ghq.root/github.com/<PR_PREFLIGHT_STANDARDS_REPO>"; else fail "ghq.root resolution failed (rc=$RC, err=$ERR, log=$(cat "$MOCK_LOG"))"; fi

  LH_STD="$RES_REPO/.git/info/lefthook-remotes/standards-main"
  make_tagged_mock "$LH_STD" lefthook
  : >"$MOCK_LOG"
  run_env "$RES_REPO" "gh pr create --title 'feat(hooks): ok' --body '$GOOD'" PR_PREFLIGHT_ALLOW_LEFTHOOK_REMOTE=1 GIT_CONFIG_GLOBAL="$GHQ_CFG" PR_PREFLIGHT_STANDARDS_REPO="acme-org/standards" MOCK_PREFLIGHT_LOG="$MOCK_LOG"
  if ((RC == 0)) && grep -q '"source":"lefthook"' "$MOCK_LOG"; then ok "opt-in lefthook-remotes/standards-main takes precedence over ghq.root"; else fail "lefthook-remotes precedence failed (rc=$RC, err=$ERR, log=$(cat "$MOCK_LOG"))"; fi

  RES_WT="$WORK/res-wt"
  git -C "$RES_REPO" worktree add -q -b wt-check "$RES_WT" 2>/dev/null
  : >"$MOCK_LOG"
  run_env "$RES_WT" "gh pr create --title 'feat(hooks): ok' --body '$GOOD'" PR_PREFLIGHT_ALLOW_LEFTHOOK_REMOTE=1 MOCK_PREFLIGHT_LOG="$MOCK_LOG"
  if ((RC == 0)) && grep -q '"source":"lefthook"' "$MOCK_LOG"; then ok "opt-in lefthook-remotes/standards-main resolves from a linked git worktree"; else fail "worktree lefthook-remotes resolution failed (rc=$RC, err=$ERR, log=$(cat "$MOCK_LOG"))"; fi

  ENV_STD="$WORK/env-standards"
  make_tagged_mock "$ENV_STD" env-override
  : >"$MOCK_LOG"
  run_env "$RES_REPO" "gh pr create --title 'feat(hooks): ok' --body '$GOOD'" STANDARDS_DIR="$ENV_STD" PR_PREFLIGHT_ALLOW_LEFTHOOK_REMOTE=1 GIT_CONFIG_GLOBAL="$GHQ_CFG" PR_PREFLIGHT_STANDARDS_REPO="acme-org/standards" MOCK_PREFLIGHT_LOG="$MOCK_LOG"
  if ((RC == 0)) && grep -q '"source":"env-override"' "$MOCK_LOG"; then ok "STANDARDS_DIR takes precedence over opt-in lefthook-remotes and ghq.root"; else fail "STANDARDS_DIR precedence failed (rc=$RC, err=$ERR, log=$(cat "$MOCK_LOG"))"; fi

  NO_NODE_BIN="$WORK/no-node-bin"
  mkdir -p "$NO_NODE_BIN"
  for t in bash sh jq git awk tr sed dirname mktemp rm shfmt timeout; do
    if tp=$(command -v "$t" 2>/dev/null); then ln -sf "$tp" "$NO_NODE_BIN/$t"; fi
  done
  if PATH="$NO_NODE_BIN" command -v node >/dev/null 2>&1; then
    echo "SKIP: could not build a node-free PATH -- missing-node fallback not measured"
  else
    run_env "$GATED" "gh pr create --title 'bad title' --body '$BAD'" PATH="$NO_NODE_BIN" STANDARDS_DIR="$MOCK_STD"
    if ((RC == 2)) && [[ "$ERR" == *"Negated closing reference"* ]]; then
      ok "missing node on PATH falls back gracefully to local pr-linkage-validator.sh"
    else
      fail "missing-node fallback failed (rc=$RC, err=$ERR)"
    fi
  fi

  LIVE_STD="${LIVE_STANDARDS_DIR:-}"
  if [[ -n "$LIVE_STD" && -f "$LIVE_STD/components/repo-preflight/cli.mjs" ]]; then
    run_env "$GATED" "gh pr create --title 'feat(hooks): add preflight adapter' --body '$GOOD'" STANDARDS_DIR="$LIVE_STD"
    if ((RC == 0)); then ok "live standards cli.mjs allows compliant title + body"; else fail "live allow failed (rc=$RC, err=$ERR)"; fi

    run_env "$GATED" "gh pr create --title 'not conventional' --body '$GOOD'" STANDARDS_DIR="$LIVE_STD"
    if ((RC == 2)) && [[ "$ERR" == *"[title-not-conventional]"* ]]; then
      ok "live standards cli.mjs blocks non-conventional title"
    else
      fail "live title block failed (rc=$RC, err=$ERR)"
    fi

    run_env "$GATED" "gh pr create --title 'feat(hooks): add preflight adapter' --body '$BAD'" STANDARDS_DIR="$LIVE_STD"
    if ((RC == 2)) && [[ "$ERR" == *"[negated-closing-keyword]"* ]]; then
      ok "live standards cli.mjs blocks negated closing keyword"
    else
      fail "live negated closer block failed (rc=$RC, err=$ERR)"
    fi

    run_env "$GATED" "gh pr edit 5 --body '$GOOD'" STANDARDS_DIR="$LIVE_STD"
    if ((RC == 0)); then ok "live standards cli.mjs allows body-only gh pr edit with valid body"; else fail "live edit allow failed (rc=$RC, err=$ERR)"; fi
  else
    echo "SKIP: live standards cli.mjs not present at $LIVE_STD -- live delegation checks skipped"
  fi
else
  echo "SKIP: node not on PATH -- repo-preflight delegation tests skipped"
fi

echo
echo "passed: $PASS  failed: $FAIL"
((FAIL == 0)) || exit 1
