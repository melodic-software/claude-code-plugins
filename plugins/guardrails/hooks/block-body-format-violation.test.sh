#!/usr/bin/env bash

# test-scope: plugins/guardrails/.claude-plugin/plugin.json plugins/guardrails/lib/github-post/github-post-body.sh plugins/guardrails/hooks/hooks.json config/source-control.yaml lib/automation-conventions.sh lib/automation-conventions-query.jq lib/automation-conventions-query.mjs lib/standards-checkout.sh
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$HOOK_DIR/block-body-format-violation.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
unset CLAUDE_PLUGIN_OPTION_BLOCK_BODY_FORMAT_VIOLATION_ENABLED CLAUDE_PROJECT_DIR

mkrepo() {
  local d="$TEST_TMPDIR/$1"
  mkdir -p "$d/docs/conventions" "$d/.github/workflows"
  git init -q "$d"
  git -C "$d" remote add origin "https://github.com/acme/$1.git"
  printf 'docs/conventions/**/*.local.*\n' >"$d/.gitignore"
  if [[ -n "$2" ]]; then
    printf '%s\n' "$2" >"$d/docs/conventions/source-control.yaml"
    git -C "$d" add docs/conventions/source-control.yaml
  fi
  printf 'jobs:\n  c:\n    steps:\n      - uses: ./.github/actions/pr-require-checks/check-contract\n' >"$d/.github/workflows/ci.yml"
  printf '%s' "$d"
}

FULL=$(mkrepo widgets $'pr_body_required_sections:\n  - Summary\n  - Fix\nlinkage_gate_uses_pattern: \'pr-require-checks/check-contract\'')
NONE=$(mkrepo plain "")
NOKEY=$(mkrepo nokey 'pr_open_state: ready')
NONEKW=$(mkrepo nonekw 'pr_body_required_sections: none')
BRIEF=$(mkrepo brief 'pr_body_required_sections: briefing')
OFF=$(mkrepo off $'pr_body_required_sections:\n  - Summary\npr_body_format_gate: false')
LOCALOFF=$(mkrepo localoff $'pr_body_required_sections:\n  - Summary')
printf 'pr_body_format_gate: false\n' >"$LOCALOFF/docs/conventions/source-control.local.yaml"
NOORIGIN=$(mkrepo noorigin $'pr_body_required_sections:\n  - Summary')
git -C "$NOORIGIN" remote remove origin

GOOD=$'Closes #12\n\n## Summary\nWhy it changes.\n\n## Fix\nWhat changed.'
NOFIX=$'Closes #12\n\n## Summary\nWhy it changes.'
EMPTYFIX=$'Refs: #12\n\n## Summary\nWhy.\n\n## Fix\n\n## Notes\nx'
NOOPEN=$'## Summary\nWhy.\n\n## Fix\nWhat.'
FENCED=$'No related issue: a test\n\n## Summary\nWhy.\n\n~~~\n## Fix\nnot real\n~~~'
printf '%s\n' "$GOOD" >"$FULL/good.md"
printf '%s\n' "$NOFIX" >"$FULL/nofix.md"
printf '%s\n' 'Closes #12' '' '## Summary' 'Why.' '' '````markdown' 'An unclosed example:' '```bash' 'echo hi' '````' '' '## Fix' 'What changed.' >"$FULL/nested-fence.md"
printf '%s\n' 'Closes #12' '' '## Summary' 'Why.' '' '~~~' '```' '## Fix' 'inside' '~~~~' >"$FULL/mixed-fence.md"

payload() {
  jq -n --arg t "${3:-Bash}" --arg c "$1" --arg d "$2" '{tool_name:$t,cwd:$d,tool_input:{command:$c}}'
}

verdict() {
  local rd=0 rr=0 json="$1"
  shift
  (($#)) || set -- block-body-format-violation.sh
  OUT_D=$(bash "$HOOK" <<<"$json" 2>&1) || rd=$?
  OUT_R=$(bash "$HOOK_DIR/run-guards.sh" "$@" <<<"$json" 2>&1) || rr=$?
  RCS="$rd $rr"
}

deny() {
  verdict "$(payload "$2" "$3")"
  assert_eq "deny: $1 (direct, dispatched)" "2 2" "$RCS"
  assert_contains "deny: $1 -> names what is missing" "$OUT_D" "$4"
  assert_contains "deny: $1 -> the dispatcher relays it" "$OUT_R" "$4"
}

pass() {
  verdict "$(payload "$2" "$3" "${4:-Bash}")"
  assert_eq "pass: $1 (direct, dispatched)" "0 0" "$RCS"
}

q() { printf '%q' "$1"; }
hd() { printf "%s --body-file - <<'EOF'\n%s\nEOF" "$1" "$2"; }
piped() { printf "%s <<'EOF' | gh pr create -t t -F -\n%s\nEOF" "$1" "$2"; }

pass "--body, compliant" "gh pr create --title t --body $(q "$GOOD")" "$FULL"
deny "--body, a section missing" "gh pr create --title t --body $(q "$NOFIX")" "$FULL" 'Missing a "## Fix" section: add the heading "## Fix"'
deny "--body=, a section missing" "gh pr create --title t --body=$(q "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
deny "-b, a section missing" "gh pr create -t t -b $(q "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
deny "--body, an empty section" "gh pr create --title t --body $(q "$EMPTYFIX")" "$FULL" 'The "## Fix" section is empty'
deny "--body, no opener" "gh pr create --title t --body $(q "$NOOPEN")" "$FULL" 'does not open with a linkage line'
assert_contains "the opener refusal names its source" "$OUT_D" "linkage_gate_uses_pattern in docs/conventions/source-control.yaml, matched by .github/workflows/ci.yml"
assert_contains "the refusal names the off switch" "$OUT_D" "pr_body_format_gate: false"
assert_contains "the refusal names the target repository" "$OUT_D" "acme/widgets"
deny "--body, a bare Refs without its colon" "gh pr create --title t --body $(q $'Refs #12\n\n## Summary\nx\n\n## Fix\ny')" "$FULL" 'does not open with a linkage line'
pass "--body, Fixed: and an owner/repo reference" "gh pr create --title t --body $(q $'Fixed: acme/widgets#12\n\n## Summary\nx\n\n## Fix\ny')" "$FULL"
deny "--body, a heading only inside a fence" "gh pr create --title t --body $(q "$FENCED")" "$FULL" 'Missing a "## Fix" section'
pass "a four-backtick fence holding a three-backtick example closes only on its own delimiter" "gh pr create --title t --body-file nested-fence.md" "$FULL"
deny "a tilde fence closes only on tildes at least as long, so a heading inside it stays hidden" "gh pr create --title t --body-file mixed-fence.md" "$FULL" 'Missing a "## Fix" section'
pass "--body-file, compliant" "gh pr create --title t --body-file good.md" "$FULL"
_repo_root="$HOOK_DIR"
while [[ -n "$_repo_root" && ! -f "$_repo_root/.claude-plugin/marketplace.json" ]]; do _repo_root="${_repo_root%/*}"; done
[[ -n "$_repo_root" ]] || {
  echo 'cannot locate repo root (.claude-plugin/marketplace.json)' >&2
  exit 2
}
[[ -f "$_repo_root/config/source-control.yaml" ]] || {
  echo 'missing config/source-control.yaml in repo root' >&2
  exit 2
}
OWNCFG=$(mkrepo owncfg "$(<"$_repo_root/config/source-control.yaml")")
printf '%s\n' 'No related issue: a test' '' '## Summary' 'Why.' '' '## Fix' 'What.' '' '## Verification' 'Ran it.' '' '## Loosened checks' '' '- The pre-push budget moves to the hook budget gate, which still fails a slow hook.' '' '## Related' 'None.' >"$OWNCFG/loosened-no-issue.md"
pass "this repository's format leaves a Loosened checks section with no linked issue to review" "gh pr create --title t --body-file loosened-no-issue.md" "$OWNCFG"
deny "--body-file, a section missing" "gh pr create --title t --body-file nofix.md" "$FULL" 'Missing a "## Fix" section'
deny "-F, a section missing" "gh pr create --title t -F $FULL/nofix.md" "$FULL" 'Missing a "## Fix" section'
for flag in '-dF nofix.md' '-dFnofix.md' '-dfF nofix.md'; do
  deny "clustered $flag, a section missing" "gh pr create --title t $flag" "$FULL" 'Missing a "## Fix" section'
done
deny "clustered -dF- with a heredoc, a section missing" "gh pr create -t t -dF- <<'EOF'"$'\n'"$NOFIX"$'\n'"EOF" "$FULL" 'Missing a "## Fix" section'
deny "clustered -db, a section missing" "gh pr create -t t -db $(q "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
pass "a title spelled -bPreview is not the body" "gh pr create -dt -bPreview --body $(q "$GOOD")" "$FULL"
pass "a title spelled -Fnofix.md is not the body file" "gh pr create -dt -Fnofix.md -b $(q "$GOOD")" "$FULL"
pass "an inline body after --" "gh pr create -t t -- -bPreview" "$FULL"
for flag in -b= -db=; do
  pass "$flag, compliant" "gh pr create -t t $flag$(q "$GOOD")" "$FULL"
  deny "$flag, a section missing" "gh pr create -t t $flag$(q "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
done
deny "-dF=, a section missing" "gh pr create -t t -dF=nofix.md" "$FULL" 'Missing a "## Fix" section'
deny "a body naming -R does not change the target" "gh pr create -t t -b $(q "$NOFIX"$'\n'"Run gh pr list -R other/repo")" "$FULL" 'Missing a "## Fix" section'
deny "-R= before the subcommand names this repository" "gh pr -R=acme/widgets create -t t -b $(q "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
pass "clustered -dF, compliant" "gh pr create --title t -dF good.md" "$FULL"
pass "clustered -dR naming another repository" "gh pr create -dR other/repo -t t -b $(q "$NOFIX")" "$FULL"
pass "a clustered body file after --" "gh pr create -t t -- -dF nofix.md" "$FULL"
deny "-bF attaches an inline body, not a body file" "gh pr create -t t -bFgood.md" "$FULL" 'Missing a "## Summary" section'
pass "--body-file, a file the command writes first" "printf x > nofix.md && gh pr create --title t --body-file nofix.md" "$FULL"
pass '--body "$(cat <<EOF)", compliant' "gh pr create --title t --body \"\$(cat <<'EOF'"$'\n'"$GOOD"$'\n'"EOF"$'\n'")\"" "$FULL"
deny '--body "$(cat <<EOF)", a section missing' "gh pr create --title t --body \"\$(cat <<'EOF'"$'\n'"$NOFIX"$'\n'"EOF"$'\n'")\"" "$FULL" 'Missing a "## Fix" section'
deny '--body "$(cat file)", a section missing' 'gh pr create --title t --body "$(cat nofix.md)"' "$FULL" 'Missing a "## Fix" section'
pass "--body-file - with a heredoc, compliant" "$(hd 'gh pr create --title t' "$GOOD")" "$FULL"
deny "--body-file - with a heredoc, a section missing" "$(hd 'gh pr create --title t' "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
deny "gh pr edit --body, a section missing" "gh pr edit 5 --body $(q "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
pass "gh pr edit without a body" "gh pr edit 5 --title t --add-label x" "$FULL"
pass "gh pr create --fill" "gh pr create --fill" "$FULL"
pass "a body in a variable" 'gh pr create --title t --body "$B"' "$FULL"
pass "gh issue create: no key declares an issue format" "gh issue create --title t --body $(q "$NOOPEN")" "$FULL"
pass "gh pr comment" "gh pr comment 5 --body $(q "$NOOPEN")" "$FULL"
deny "-R naming this repository" "gh pr create -R acme/widgets --title t --body $(q "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
deny "-R before the action, naming this repository" "gh pr -R Acme/Widgets create --title t --body $(q "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
pass "gh pr edit with a PR URL of another repository" "gh pr edit https://github.com/other/repo/pull/12 --body $(q "$NOFIX")" "$FULL"
deny "gh pr edit with a PR URL of this repository" "gh pr edit https://github.com/Acme/widgets/pull/12 --body $(q "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
pass "a PR URL of another repository beside -R naming this one" "gh pr edit -R acme/widgets https://github.com/other/repo/pull/12 --body $(q "$NOFIX")" "$FULL"
deny "a body that is only a PR URL is a body, not a target" "gh pr edit 5 --body https://github.com/other/repo/pull/12" "$FULL" 'Missing a "## Summary" section'
pass "-R naming another repository" "gh pr create -R other/repo --title t --body $(q "$NOFIX")" "$FULL"
pass "after a cd" "cd /tmp && gh pr create --title t --body $(q "$NOFIX")" "$FULL"
pass "PowerShell" "gh pr create --title t --body 'x'" "$FULL" PowerShell
pass "a repository that declares no format" "gh pr create --title t --body x" "$NONE"
pass "a checkout with a declared format and no origin remote" "gh pr create --title t --body x" "$NOORIGIN"
pass "a team file without the key" "gh pr create --title t --body x" "$NOKEY"
pass "pr_body_required_sections: none" "gh pr create --title t --body x" "$NONEKW"
deny "briefing preset" "gh pr create --title t --body $(q $'## Why\nx\n## What changed\ny')" "$BRIEF" 'Missing a "## Scope" section'
pass "briefing preset, compliant" "gh pr create --title t --body $(q $'## Why\nx\n## What changed\ny\n## Scope\nz\n## Verification\nv')" "$BRIEF"
pass "the team layer turns the gate off" "gh pr create --title t --body x" "$OFF"
pass "the personal override turns the gate off" "gh pr create --title t --body x" "$LOCALOFF"
git -C "$LOCALOFF" add -f docs/conventions/source-control.local.yaml
deny "a tracked personal override is not read" "gh pr create --title t --body x" "$LOCALOFF" 'Missing a "## Summary" section'
assert_contains "a tracked personal override is named" "$OUT_D" "is not ignored by git"

CLAUDE_PLUGIN_OPTION_BLOCK_BODY_FORMAT_VIOLATION_ENABLED=false
export CLAUDE_PLUGIN_OPTION_BLOCK_BODY_FORMAT_VIOLATION_ENABLED
pass "the userConfig switch turns the guard off" "gh pr create --title t --body $(q "$NOFIX")" "$FULL"
unset CLAUDE_PLUGIN_OPTION_BLOCK_BODY_FORMAT_VIOLATION_ENABLED

mcp() {
  jq -n --arg t "mcp__plugin_github_github__$1" --arg b "$2" --arg o "$3" --arg d "$FULL" \
    '{tool_name:$t,cwd:$d,tool_input:{owner:$o,repo:"widgets",title:"t",body:$b,head:"h",base:"main"}}'
}
mcp_verdict() { verdict "$1" block-fix-request-post.sh block-body-format-violation.sh; }
mcp_verdict "$(mcp create_pull_request "$NOFIX" acme)"
assert_eq "MCP create_pull_request, a section missing" "2 2" "$RCS"
assert_contains "MCP create_pull_request names the section" "$OUT_D" 'Missing a "## Fix" section'
mcp_verdict "$(mcp create_pull_request "$GOOD" acme)"
assert_eq "MCP create_pull_request, compliant" "0 0" "$RCS"
mcp_verdict "$(mcp update_pull_request "$NOOPEN" acme)"
assert_eq "MCP update_pull_request, no opener" "2 2" "$RCS"
mcp_verdict "$(mcp create_pull_request "$NOFIX" someone-else)"
assert_eq "MCP create_pull_request to another repository" "0 0" "$RCS"
mcp_verdict "$(mcp issue_write "$NOFIX" acme)"
assert_eq "MCP issue_write" "0 0" "$RCS"

IKEY=$'issue_body_required_sections:\n  bug:\n    - Steps to reproduce\n    - Expected behavior\n  feature:\n    - User story\n    - Acceptance criteria'
ISSUE=$(mkrepo tracker "$IKEY"$'\npr_body_format_gate: false')
INONE=$(mkrepo inone 'issue_body_required_sections: none')
IOFF=$(mkrepo ioff "$IKEY"$'\nissue_body_format_gate: false')
ILOCALOFF=$(mkrepo ilocaloff "$IKEY")
printf 'issue_body_format_gate: false\n' >"$ILOCALOFF/docs/conventions/source-control.local.yaml"
IGOOD=$'### User story\n\nAs a maintainer I want X.\n\n### Acceptance criteria\n\n- [ ] X works'
IGOOD2=$'## Steps to reproduce\n1. run it\n\n## Expected behavior\nIt works.'
INOAC=$'### User story\n\nAs a maintainer I want X.'
INORESP=$'### User story\n\nAs a maintainer I want X.\n\n### Acceptance criteria\n\n_No response_'
printf '%s\n' "$INOAC" >"$ISSUE/noac.md"

pass "gh issue create --body, a declared kind complete" "gh issue create --title t --body $(q "$IGOOD")" "$ISSUE"
pass "gh issue create, another kind complete with ## headings" "gh issue create --title t --body $(q "$IGOOD2")" "$ISSUE"
deny "gh issue create --body, a heading missing" "gh issue create --title t --body $(q "$INOAC")" "$ISSUE" 'Missing a "### Acceptance criteria" heading'
assert_contains "the issue refusal names the closest kind" "$OUT_D" "Closest kind, feature, requires: User story, Acceptance criteria."
assert_contains "the issue refusal names the key and its layer" "$OUT_D" "issue_body_required_sections in docs/conventions/source-control.yaml: bug feature"
assert_contains "the issue refusal names its off switch" "$OUT_D" "issue_body_format_gate: false"
deny "gh issue create, an answer of _No response_" "gh issue create --title t --body $(q "$INORESP")" "$ISSUE" 'The "### Acceptance criteria" heading is empty or answered _No response_'
deny "gh issue create --body-file, a heading missing" "gh issue create --title t --body-file noac.md" "$ISSUE" 'Missing a "### Acceptance criteria" heading'
deny 'gh issue create --body "$(cat <<EOF)", a heading missing' "gh issue create --title t --body \"\$(cat <<'EOF'"$'\n'"$INOAC"$'\n'"EOF"$'\n'")\"" "$ISSUE" 'Missing a "### Acceptance criteria" heading'
deny "gh issue create --body-file - with a heredoc, a heading missing" "$(hd 'gh issue create --title t' "$INOAC")" "$ISSUE" 'Missing a "### Acceptance criteria" heading'
pass "gh issue create -R naming another repository" "gh issue create -R other/repo --title t --body $(q "$INOAC")" "$ISSUE"
pass "gh issue create where no issue format is declared" "gh issue create --title t --body $(q "$INOAC")" "$FULL"
pass "issue_body_required_sections: none" "gh issue create --title t --body x" "$INONE"
pass "the team layer turns the issue gate off" "gh issue create --title t --body $(q "$INOAC")" "$IOFF"
pass "the personal override turns the issue gate off" "gh issue create --title t --body $(q "$INOAC")" "$ILOCALOFF"
pass "an issue format declares no PR format" "gh pr create --title t --body x" "$ISSUE"
deny "a required ## heading whose only content is the next required heading at ###" "gh issue create --title t --body $(q $'## User story\n\n### Acceptance criteria\n\n- [ ] X works')" "$ISSUE" 'The "### User story" heading is empty or answered _No response_'
deny "## Steps to reproduce directly followed by ### Expected behavior" "gh issue create --title t --body $(q $'## Steps to reproduce\n### Expected behavior\nIt works.')" "$ISSUE" 'The "### Steps to reproduce" heading is empty or answered _No response_'
deny "a required heading holding only a deeper heading" "gh issue create --title t --body $(q $'### User story\nAs a maintainer I want X.\n### Acceptance criteria\n#### Checks\n')" "$ISSUE" 'The "### Acceptance criteria" heading is empty or answered _No response_'
pass "a deeper heading that is not required keeps its content in the section" "gh issue create --title t --body $(q $'### User story\n#### Who\nA maintainer.\n### Acceptance criteria\n- [ ] X works')" "$ISSUE"
deny "gh issue create with an empty --body" 'gh issue create --title t --body ""' "$ISSUE" 'Missing a "### Steps to reproduce" heading'

PWNED="$TEST_TMPDIR/pwned"
export PWNED
INJ=$(mkrepo inj $'issue_body_required_sections:\n  "$(touch $PWNED)":\n    - Summary\n  feature:\n    - User story')
deny "a kind id that is not a lowercase id is skipped" "gh issue create --title t --body x" "$INJ" 'names an issue kind that is not a lowercase id'
if [[ -e "$PWNED" ]]; then bad "a quoted kind key holding \$(...) ran a command"; else ok "a quoted kind key holding \$(...) runs nothing (direct, dispatched)"; fi
mcp_inj() {
  jq -n --arg b "x" --arg d "$INJ" '{tool_name:"mcp__plugin_github_github__issue_write",cwd:$d,tool_input:{method:"create",owner:"acme",repo:"inj",title:"t",body:$b}}'
}
mcp_verdict "$(mcp_inj)"
assert_eq "MCP issue_write create in a checkout with an injected kind key" "2 2" "$RCS"
if [[ -e "$PWNED" ]]; then bad "the MCP path ran the injected kind key"; else ok "the MCP path runs nothing from the kind key"; fi
if grep -nE -- '-v[[:space:]]+"?[A-Za-z_][A-Za-z0-9_]*\[' "$HOOK"; then
  bad "the hook tests an array subscript with -v, which bash before 5.2 expands twice"
else
  ok "the hook tests no array subscript with -v"
fi

mcp_issue() {
  jq -n --arg t "mcp__plugin_github_github__$1" --arg b "$2" --arg o "$3" --arg m "${4-}" --arg d "$ISSUE" \
    '{tool_name:$t,cwd:$d,tool_input:({owner:$o,repo:"tracker",title:"t",body:$b} + (if $m == "" then {} else {method:$m} end))}'
}
mcp_verdict "$(mcp_issue issue_write "$INOAC" acme create)"
assert_eq "MCP issue_write create, a heading missing" "2 2" "$RCS"
assert_contains "MCP issue_write create names the heading" "$OUT_D" 'Missing a "### Acceptance criteria" heading'
mcp_verdict "$(mcp_issue issue_write "$IGOOD" acme create)"
assert_eq "MCP issue_write create, complete" "0 0" "$RCS"
mcp_verdict "$(mcp_issue issue_write "$INOAC" acme update)"
assert_eq "MCP issue_write update is not judged" "0 0" "$RCS"
mcp_verdict "$(mcp_issue create_issue "$INOAC" acme)"
assert_eq "MCP create_issue, a heading missing" "2 2" "$RCS"
mcp_verdict "$(mcp_issue issue_write "$INOAC" someone-else create)"
assert_eq "MCP issue_write create to another repository" "0 0" "$RCS"
mcp_verdict "$(mcp_issue issue_write "" acme create)"
assert_eq "MCP issue_write create with an empty body" "2 2" "$RCS"
assert_contains "MCP issue_write create with an empty body names a heading" "$OUT_D" 'Missing a "### Steps to reproduce" heading'

printf '%s\n' 'Thanks, rebased.' >"$FULL/comment.md"
pass "C3 replay: a label edit, then a comment whose body is not a PR body" "gh pr edit 21656 --remove-label needs-human 2>&1 | grep github.com/ | head -1; gh pr comment 21656 --body-file comment.md 2>&1 | grep github.com/" "$FULL"
deny "a label edit, then a create whose body breaks the format" "gh pr edit 5 --add-label x; gh pr create --title t --body-file nofix.md" "$FULL" 'Missing a "## Fix" section'
deny "a comment, then a create whose body breaks the format" "gh pr comment 5 --body hi; gh pr create --title t --body-file nofix.md" "$FULL" 'Missing a "## Fix" section'
deny "a compliant create, then an edit whose body breaks the format" "gh pr create --title t --body-file good.md; gh pr edit 5 --body-file nofix.md" "$FULL" 'Missing a "## Fix" section'
deny "another repository's create, then this repository's create breaking the format" "gh issue create -R other/repo --title t --body x; gh pr create -R acme/widgets --title t --body-file nofix.md" "$FULL" 'Missing a "## Fix" section'
pass "a compliant create here, then a short body for another repository named before the action" "gh pr -R acme/widgets create -t t -F good.md; gh pr -R other/repo create -t t -b short" "$FULL"
deny "a breaking create here, then a short body for another repository named before the action" "gh pr -R acme/widgets create -t t -F nofix.md; gh pr -R other/repo create -t t -b short" "$FULL" 'Missing a "## Fix" section'
pass "--repo= before the action naming another repository" "gh pr --repo=other/repo create -t t -F nofix.md" "$FULL"
deny "--repo= before the action naming this repository" "gh pr --repo=acme/widgets create -t t -F nofix.md" "$FULL" 'Missing a "## Fix" section'
pass "two compliant segments" "gh pr create --title t --body-file good.md && gh pr edit 5 --body-file good.md" "$FULL"
pass "two segments each reading its own compliant heredoc" "$(hd 'gh pr create --title t' "$GOOD")"$'\n'"$(hd 'gh pr edit 5' "$GOOD")" "$FULL"
deny "a compliant heredoc create, then an edit whose heredoc breaks the format" "$(hd 'gh pr create --title t' "$GOOD")"$'\n'"$(hd 'gh pr edit 5' "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
deny "a heredoc create breaking the format, then a compliant heredoc edit" "$(hd 'gh pr create --title t' "$NOFIX")"$'\n'"$(hd 'gh pr edit 5' "$GOOD")" "$FULL" 'Missing a "## Fix" section'
deny "a piped heredoc for each of two creates, the second breaking the format" "cat <<'EOF' | gh pr create --title t --body-file -"$'\n'"$GOOD"$'\n'"EOF"$'\n'"cat <<'EOF' | gh pr create --title u -F -"$'\n'"$NOFIX"$'\n'"EOF" "$FULL" 'Missing a "## Fix" section'
deny "a piped body for one create, then a heredoc create breaking the format" "printf x | gh issue create -t t -F -; $(hd 'gh pr create --title t' "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
UNREL="cat >/dev/null <<'EOF'"$'\n'"$NOFIX"$'\n'"EOF"
pass "an unrelated heredoc, a piped create, then a compliant heredoc create" "$UNREL"$'\n'"cat good.md | gh pr create -t t -F -"$'\n'"$(hd 'gh pr create --title u' "$GOOD")" "$FULL"
pass "a piped create, then an unrelated heredoc it does not read" "printf x | gh pr create -t t -F -; $UNREL" "$FULL"
deny "an unrelated heredoc, then a heredoc create breaking the format" "$UNREL"$'\n'"$(hd 'gh pr create --title t' "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
deny "cat - feeding its heredoc to a create breaking the format" "$(piped 'cat -' "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
deny "envsubst feeding its heredoc to a create breaking the format" "envsubst <<'EOF' | gh pr create -t t --body-file -"$'\n'"$NOFIX"$'\n'"EOF" "$FULL" 'Missing a "## Fix" section'
pass "tee writing its heredoc to a file and /dev/null, piped into a create" "$(piped 'tee notes.md >/dev/null' "$NOFIX")" "$FULL"
printf '\n## Fix\nWhat changed.\n' >"$FULL/fixpart.md"
pass "a python heredoc piped into a create is a program, not the body" "python3 - <<'PY' | gh pr create -t t -F -"$'\n'"print('x')"$'\n'"PY" "$FULL"
pass "cat of a heredoc and a file: the heredoc alone is not the body" "$(piped 'cat - fixpart.md' "$NOFIX")" "$FULL"
pass "a python heredoc, then a create reading its own stdin redirect" "python3 - <<'PY'"$'\n'"print('x')"$'\n'"PY"$'\n'"gh pr create -t t -F - < good.md" "$FULL"
pass "a cat heredoc, then a create reading its own stdin redirect" "cat <<'EOF'"$'\n'"$NOFIX"$'\n'"EOF"$'\n'"gh pr create -t t -F - < good.md" "$FULL"
pass "a cat heredoc, then a create reading stdin duplicated from another fd" "cat <<'EOF'"$'\n'"$NOFIX"$'\n'"EOF"$'\n'"gh pr create -t t -F - 3<good.md <&3" "$FULL"
pass "a cat heredoc, then a create reading stdin opened read-write" "cat <<'EOF'"$'\n'"$NOFIX"$'\n'"EOF"$'\n'"gh pr create -t t -F - <>good.md" "$FULL"
pass "a cat heredoc sent to stderr before a piped create" "cat <<'EOF' >&2 | gh pr create -t t -F -"$'\n'"$NOFIX"$'\n'"EOF" "$FULL"
pass "a cat heredoc replaced by a later stdin redirect before a piped create" "cat <<'EOF' <good.md | gh pr create -t t -F -"$'\n'"$NOFIX"$'\n'"EOF" "$FULL"
deny "a stdin redirect replaced by a later cat heredoc before a piped create" "$(piped 'cat <good.md' "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
pass "a create's own heredoc replaced by a later stdin redirect" "gh pr create -t t -F - <<'EOF' <good.md"$'\n'"$NOFIX"$'\n'"EOF" "$FULL"
deny "a create's stdin redirect replaced by a later heredoc" "gh pr create -t t -F - <good.md <<'EOF'"$'\n'"$NOFIX"$'\n'"EOF" "$FULL" 'Missing a "## Fix" section'
deny "an assignment before cat feeding its heredoc to a create" "$(piped 'LC_ALL=C cat' "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
deny "tee feeding its heredoc to a create breaking the format" "$(piped 'tee notes.md' "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
deny "--body-file /dev/stdin reading a piped heredoc breaking the format" "cat <<'EOF' | gh pr create -t t --body-file /dev/stdin"$'\n'"$NOFIX"$'\n'"EOF" "$FULL" 'Missing a "## Fix" section'
deny "-F /dev/fd/0 reading a piped heredoc breaking the format" "cat <<'EOF' | gh pr create -t t -F /dev/fd/0"$'\n'"$NOFIX"$'\n'"EOF" "$FULL" 'Missing a "## Fix" section'
pass "python3 interpreting its heredoc into a compliant create body" "python3 <<'PY' | gh pr create -t t -F -"$'\n'"$NOFIX"$'\n'"PY" "$FULL"
pass "sed transforming its heredoc before a create" "sed 's/TODO/## Fix/' <<'EOF' | gh pr create -t t -F -"$'\n'"$NOFIX"$'\n'"EOF" "$FULL"
pass "cat concatenating a file with its heredoc before a create" "$(piped 'cat extra.md -' "$NOFIX")" "$FULL"
deny "tee passing its heredoc to a create breaking the format" "$(piped 'tee' "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
pass "envsubst -v lists variables, so its heredoc is not the body" "$(piped 'envsubst -v' "$NOFIX")" "$FULL"
deny "env before cat feeding its heredoc to a create breaking the format" "$(piped 'env cat' "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
deny "command before cat feeding its heredoc to a create breaking the format" "$(piped 'command cat' "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
pass "env before cat feeding a compliant heredoc to a create" "$(piped 'env cat' "$GOOD")" "$FULL"
pass "command -v only looks cat up, so its heredoc is not the body" "$(piped 'command -v cat' "$NOFIX")" "$FULL"
pass "command -V only describes cat, so its heredoc is not the body" "$(piped 'command -V cat' "$NOFIX")" "$FULL"
deny "command -p cat feeding its heredoc to a create breaking the format" "$(piped 'command -p cat' "$NOFIX")" "$FULL" 'Missing a "## Fix" section'
BOTH=$(mkrepo both $'pr_body_required_sections:\n  - Summary\n  - Fix\n'"$IKEY")
pass "an issue heredoc then a PR heredoc, each judged against its own template" "$(hd 'gh issue create --title t' "$IGOOD")"$'\n'"$(hd 'gh pr create --title t' "$GOOD")" "$BOTH"
deny "an issue heredoc then a PR heredoc missing a section" "$(hd 'gh issue create --title t' "$IGOOD")"$'\n'"$(hd 'gh pr create --title t' "$NOFIX")" "$BOTH" 'Missing a "## Fix" section'
RC=0
OUT=$(GUARDRAILS_BFV_SEGMENT=9 bash "$HOOK" <<<"$(payload "gh pr create --title t --body-file good.md" "$FULL")" 2>&1) || RC=$?
assert_eq "an inherited segment index without its parent marker -> ignored" "0" "$RC"
RC=0
OUT=$(GUARDRAILS_BFV_SEGMENT=9 GUARDRAILS_BFV_PARENT=1 bash "$HOOK" <<<"$(payload "gh pr create --title t --body-file nofix.md" "$FULL")" 2>&1) || RC=$?
assert_eq "an inherited index with a foreign parent marker -> judged normally" "2" "$RC"
assert_contains "an inherited index with a foreign parent marker -> names what is missing" "$OUT" 'Missing a "## Fix" section'

printf '%s\n' "$INOAC" >"$ISSUE/edited.md"
deny "C4 replay: sed -i on the body file, then issue create" "sed -i 's/^## Problem\$/## Context/' edited.md; gh issue create --title t --body-file edited.md" "$ISSUE" 'edit the file in a separate call' # portability-ok: payload text fed to the guard, never run
deny "a python edit of the body file, then pr create" "python3 -c 'open(\"nofix.md\",\"a\").write(\"x\")'; gh pr create --title t --body-file nofix.md" "$FULL" 'edit the file in a separate call'
deny "another file whose name ends in the body file's name, then pr create" "cat old-nofix.md; gh pr create --title t --body-file nofix.md" "$FULL" 'Missing a "## Fix" section'
assert_eq "a longer file name -> no stale-file note" "" "$(grep 'separate call' <<<"$OUT_D")"
deny "a title naming the body file" "gh pr create --title 'update nofix.md' --body-file nofix.md" "$FULL" 'Missing a "## Fix" section'
assert_eq "a title naming the body file -> no stale-file note" "" "$(grep 'separate call' <<<"$OUT_D")"
deny "a body file named only by the flag gets the plain reason" "gh issue create --title t --body-file edited.md" "$ISSUE" 'Missing a "### Acceptance criteria" heading'
assert_absent "a body file named only by the flag has no separate-call note" "$OUT_D" 'separate call'
pass "a conforming body file the command also touches first" "touch good.md; gh pr create --title t --body-file good.md" "$FULL"

CFG_ONLY="$TEST_TMPDIR/cfg_only"
mkdir -p "$CFG_ONLY/config"
git -C "$CFG_ONLY" init -q
git -C "$CFG_ONLY" remote add origin https://github.com/acme/widgets.git
printf 'pr_body_required_sections:\n  - Summary\n  - Fix\n' >"$CFG_ONLY/config/source-control.yaml"
git -C "$CFG_ONLY" add config/source-control.yaml
git -C "$CFG_ONLY" -c user.name=t -c user.email=t@t commit -q -m init
deny "config/-only repo enforces pr_body_required_sections" "gh pr create --title t --body $(q "$NOFIX")" "$CFG_ONLY" 'Missing a "## Fix" section'
pass "config/-only repo passes compliant body" "gh pr create --title t --body $(q "$GOOD")" "$CFG_ONLY"

seed_org_standards() {
  local repo="$1" org_yaml="$2"
  local std="$repo/.git/info/lefthook-remotes/standards-main"
  mkdir -p "$std/docs/conventions"
  git -C "$std" init -q
  git -C "$std" remote add origin https://github.com/acme/standards.git
  printf '%s\n' "$org_yaml" >"$std/docs/conventions/source-control.org.yaml"
  git -C "$std" add docs/conventions/source-control.org.yaml
  git -C "$std" -c user.name=t -c user.email=t@t commit -q -m init
}

ORG_YAML=$'pr_body_required_sections:\n  - Summary\n  - Fix'

ORG_AUTO=$(mkrepo org_auto "")
printf '{"schemaVersion":1,"conventions":{"standardsRepository":"acme/standards"}}\n' >"$ORG_AUTO/automation.json"
git -C "$ORG_AUTO" add automation.json
seed_org_standards "$ORG_AUTO" "$ORG_YAML"
deny "org baseline via automation.json enforces pr_body_required_sections with no local source-control.yaml" "gh pr create --title t --body $(q "$NOFIX")" "$ORG_AUTO" 'Missing a "## Fix" section'
pass "org baseline via automation.json passes compliant body" "gh pr create --title t --body $(q "$GOOD")" "$ORG_AUTO"

ORG_SC=$(mkrepo org_sc $'standards_repository: acme/standards\npr_open_state: ready')
seed_org_standards "$ORG_SC" "$ORG_YAML"
deny "org baseline via standards_repository in source-control.yaml enforces pr_body_required_sections" "gh pr create --title t --body $(q "$NOFIX")" "$ORG_SC" 'Missing a "## Fix" section'
pass "org baseline via standards_repository passes compliant body" "gh pr create --title t --body $(q "$GOOD")" "$ORG_SC"

ORG_OVER=$(mkrepo org_over $'standards_repository: acme/standards\npr_body_required_sections:\n  - Summary')
seed_org_standards "$ORG_OVER" "$ORG_YAML"
pass "local source-control.yaml overrides org pr_body_required_sections selectively" "gh pr create --title t --body $(q "$NOFIX")" "$ORG_OVER"

ORG_NONE=$(mkrepo org_none $'standards_repository: acme/standards\npr_body_required_sections: none')
seed_org_standards "$ORG_NONE" "$ORG_YAML"
pass "local pr_body_required_sections: none disables org baseline" "gh pr create --title t --body $(q "$NOFIX")" "$ORG_NONE"

ORG_OPT_OUT=$(mkrepo org_opt_out $'standards_repository: acme/standards')
printf '{"schemaVersion":1,"conventions":{"standardsRepository":"none"}}\n' >"$ORG_OPT_OUT/automation.json"
git -C "$ORG_OPT_OUT" add automation.json
seed_org_standards "$ORG_OPT_OUT" "$ORG_YAML"
pass "automation.json standardsRepository: none suppresses org baseline lookup" "gh pr create --title t --body $(q "$NOFIX")" "$ORG_OPT_OUT"

ORG_MISSING=$(mkrepo org_missing "")
printf '{"schemaVersion":1,"conventions":{"standardsRepository":"acme/standards"}}\n' >"$ORG_MISSING/automation.json"
git -C "$ORG_MISSING" add automation.json
RC=0
OUT=$(bash "$HOOK" <<<"$(payload "gh pr create --title t --body $(q "$NOFIX")" "$ORG_MISSING")" 2>&1) || RC=$?
assert_eq "missing standards checkout stays non-blocking (exit 0)" "0" "$RC"
assert_contains "missing standards checkout surfaces STANDARDS_PROBLEM on stderr" "$OUT" "no checkout of acme/standards"

time_judged() {
  local t0 t1 ms
  t0=${EPOCHREALTIME/./}
  for _ in 1 2 3 4 5 6 7 8 9 10; do bash "$HOOK" <<<"$2" >/dev/null 2>&1; done
  t1=${EPOCHREALTIME/./}
  ms=$(((t1 - t0) / 10000))
  printf 'block-body-format-violation: %s ms per %s (mean of 10)\n' "$ms" "$1"
  if ((ms < 1000)); then ok "a $1 runs under 1 s ($ms ms)"; else bad "a $1 took $ms ms"; fi
}
time_judged "judged call" "$(payload "gh pr create --title t --body-file good.md" "$FULL")"
time_judged "judged issue call" "$(payload "gh issue create --title t --body-file noac.md" "$ISSUE")"

report
