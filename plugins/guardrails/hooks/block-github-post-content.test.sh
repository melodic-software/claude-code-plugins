#!/usr/bin/env bash

# test-scope: plugins/guardrails/.claude-plugin/plugin.json
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$HOOK_DIR/block-github-post-content.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
unset CLAUDE_PLUGIN_OPTION_BLOCK_GITHUB_POST_CONTENT_ENABLED CLAUDE_PROJECT_DIR \
  CLAUDE_PLUGIN_OPTION_SECRET_PATTERN_DETECTION_ENABLED CLAUDE_PLUGIN_OPTION_HARDCODED_PATH_CHECK_ENABLED \
  CLAUDE_PLUGIN_OPTION_BLOCK_GITHUB_POST_CONTENT_BLOCKED_TERMS GUARDRAILS_PRIVATE_REPO_NAMES

GH_PREFIX='ghp_'
TOK="${GH_PREFIX}$(printf 'x%.0s' {1..36})"
HOME_PATH="/ho""me/alice/repos/project/notes.md"
WRAP="bash /ho""me/alice/.work/gate.sh run lane-key --"

WD="$TEST_TMPDIR/wd"
mkdir -p "$WD"
printf 'Rotated the token: %s\n' "$TOK" >"$WD/secret.md"
printf 'See %s for the log.\n' "$HOME_PATH" >"$WD/path.md"
printf 'Looks good to me.\n' >"$WD/plain.md"

payload() {
  jq -n --arg t "$1" --arg c "$2" --arg d "$WD" '{tool_name:$t,cwd:$d,tool_input:{command:$c}}'
}

verdict() {
  local rd=0 rr=0
  OUT_D=$(bash "$HOOK" <<<"$1" 2>&1) || rd=$?
  OUT_R=$(bash "$HOOK_DIR/run-guards.sh" block-fix-request-post.sh block-github-post-content.sh <<<"$1" 2>&1) || rr=$?
  RCS="$rd $rr"
}

deny() {
  verdict "$(payload "${4:-Bash}" "$2")"
  assert_eq "deny: $1 (direct, dispatched)" "2 2" "$RCS"
  if [[ "$3" == secret ]]; then
    assert_contains "deny: $1 -> names the class" "$OUT_D" "GitHub PAT"
    if [[ "$OUT_D$OUT_R" == *"$TOK"* ]]; then
      bad "deny: $1 -> the reason echoes the secret value"
    else
      ok "deny: $1 -> the reason never echoes the value"
    fi
  elif [[ "$3" == triage ]]; then
    assert_contains "deny: $1 -> names internal triage" "$OUT_D" "internal debug/triage"
  elif [[ "$3" == term ]]; then
    assert_contains "deny: $1 -> names blocked term" "$OUT_D" "configured blocked term"
  else
    assert_contains "deny: $1 -> names the path class" "$OUT_D" "path detected"
  fi
}

quiet() {
  verdict "$(payload "${3:-Bash}" "$2")"
  assert_eq "quiet: $1 (direct, dispatched)" "0 0" "$RCS"
}

priv_deny() { GUARDRAILS_PRIVATE_REPO_NAMES="my-private-repo" deny "$@"; }
priv_quiet() { GUARDRAILS_PRIVATE_REPO_NAMES="my-private-repo" quiet "$@"; }

deny "gh pr comment --body" "gh pr comment 12 --body \"token $TOK\"" secret
deny "gate.sh-wrapped gh pr comment --body" "$WRAP gh pr comment 12 -R o/r --body \"token $TOK\"" secret
deny "gate.sh batch, second command" "bash ./gate.sh batch k -- gh pr edit 1 --add-label x +++ gh issue comment 3 --body 'x $TOK'" secret
deny "wrapper script run by path" "./wrap.sh call -- gh pr comment 12 --body '$TOK'" secret
deny "body value starting with -H" "gh pr comment 12 --body '-Hi, the token is $TOK'" secret
deny "gh pr comment --body-file" "gh pr comment 12 --body-file secret.md" secret
deny "heredoc to --body-file -" "gh pr comment 12 --body-file - <<'EOF'
note $TOK
EOF" secret
deny "\$(cat <<EOF) inside --body" "gh pr create --title t --body \"\$(cat <<'EOF'
## Summary
$TOK
EOF
)\"" secret
deny "gh api -f body=" "gh api repos/o/r/issues/1/comments -f body='$TOK'" secret
deny "curl with short flags written together" "curl -sSd '{\"body\":\"$TOK\"}' https://api.github.com/repos/o/r/issues/1/comments" secret
deny "curl POST to the API" "curl -X POST https://api.github.com/repos/o/r/issues/1/comments -d '{\"body\":\"$TOK\"}'" secret
deny "bash -c wrapper" "bash -c 'gh pr comment 1 --body \"$TOK\"'" secret
deny "PowerShell gh pr comment" "gh pr comment 12 --body '$TOK'" secret PowerShell
verdict "$(payload PowerShell "\$args2 = @('pr','edit','5','--repo','o/r','--body-file','plain.md'); foreach (\$f in \$files) { \$args2 += @('--attach', \$f) }; & gh @args2")"
assert_eq "refused: PowerShell loop-built splat (direct, dispatched)" "2 2" "$RCS"
assert_contains "refused: PowerShell splat -> names the array" "$OUT_D" 'an `@(...)` array'
assert_contains "refused: PowerShell splat -> names the splat" "$OUT_D" "a splatted argument list"
assert_contains "refused: PowerShell splat -> names the Bash tool" "$OUT_D" "from the Bash tool with literal arguments"
assert_absent "refused: PowerShell splat -> no shfmt install advice" "$OUT_D" "install shfmt"
assert_contains "refused: PowerShell splat -> the dispatcher relays it" "$OUT_R" "from the Bash tool with literal arguments"

deny "gh pr comment --body naming a home path" "gh pr comment 12 --body 'log at $HOME_PATH'" path
deny "body file naming a home path" "gh pr comment 12 --body-file path.md" path
printf 'Summary.\n' >"$WD/s"
deny "home path in the body, same path read by cat elsewhere" "cat $HOME_PATH && gh pr comment 12 --body 'Notes are at $HOME_PATH'" path
deny "home path in the title beside a short body-file name" "gh pr create --title 'Fix /Use""rs/alice/x' --body-file s" path
deny "wrapped heredoc naming a home path" "$WRAP gh issue comment 3 --body-file - <<'EOF'
see $HOME_PATH
EOF" path

quiet "clean body" "gh pr comment 12 --body 'Looks good to me.'"
quiet "gate.sh-wrapped clean body under a home-dir wrapper path" "$WRAP gh pr comment 12 --body 'Looks good.'"
quiet "absolute --body-file holding a clean body" "$WRAP gh pr comment 12 --body-file $WD/plain.md"
quiet "home-dir --body-file operand" "$WRAP gh pr comment 12 --body-file /ho""me/alice/body.md"
quiet "token in a command that posts nothing" "grep -rn '$TOK' ."
quiet "token in an env prefix, not the body" "GH_TOKEN=$TOK gh pr comment 12 --body 'ok'"
quiet "token in a gh api GET" "gh api repos/o/r/issues -X GET -f q='$TOK'"
quiet "home path in a read-only gh call" "gh pr view 12 --json body --jq '.body' > $HOME_PATH"
quiet "home path in a here-doc that feeds another command, not the post" "python3 - <<'EOF'
print(open('$HOME_PATH').read())
EOF
gh pr comment 12 --body 'done'"
BF="/ho""me/alice/wt/.work/pr-body-2586.md"
quiet "python heredoc writing the --body-file it then posts" "python3 - <<'EOF'
new = 'Closes #2586'
open('$BF','w').write(new)
EOF
gh pr edit 2586 -R o/r --body-file $BF"
deny "python heredoc writing the --body-file, its body naming that same path" "python3 - <<'EOF'
open('$BF','w').write('draft kept at $BF')
EOF
gh pr edit 2586 -R o/r --body-file $BF" path
deny "a heredoc body naming its own path in prose, written by a redirect" "cat > $BF <<'EOF'
draft kept at $BF
EOF
gh pr edit 2586 -R o/r --body-file $BF" path
deny "python heredoc writing the --body-file, its body naming another home path" "python3 - <<'EOF'
new = 'log at $HOME_PATH'
open('$BF','w').write(new)
EOF
gh pr edit 2586 -R o/r --body-file $BF" path
deny "a stdin body naming another post's body-file path" "gh pr edit 1 -R o/r --body-file $BF; gh issue comment 2 -R o/r --body-file - <<'EOF'
see $BF
EOF" path
SBF="/ho""me/alice/b"
deny "a short body-file path does not mask a longer home path it starts" "cat > $SBF <<'EOF'
log at ${SBF}uild/x.log
EOF
gh pr edit 2586 -R o/r --body-file $SBF" path
deny "heredoc body naming a home path that only shares the body file's prefix" "cat > $BF <<'EOF'
see ${BF%.md}-notes.md
EOF
gh pr edit 2586 -R o/r --body-file $BF" path
quiet "hosted-runner path in a quoted CI log" "gh pr comment 12 --body 'CI failed: /ho""me/runner/work/r/r/x.sh: line 3: unbound variable'"
quiet "generic Windows checkout root in a bug report" "gh pr comment 12 --body 'Reproduced on the Windows lane in D:\\re""pos\\claude-code-plugins: the hook exits 2.'"
quiet "home-dir body file through a quoted \$(cat)" "gh pr comment 12 --body \"\$(cat /ho""me/alice/r/.tmp/body.md)\""
deny "single-quoted \$(cat home path) posted as written" "gh pr comment 12 --body 'To repost: gh pr comment 12 --body \"\$(cat /ho""me/alice/repo/.tmp/body.md)\"'" path
quiet "home-dir body file joined to curl -d@" "curl -d@/ho""me/alice/r/body.json https://api.github.com/repos/o/r/issues/1/comments"
quiet "token in an Authorization header, clean body" "curl -X POST -H 'Authorization: Bearer $TOK' -d '{\"body\":\"Looks good\"}' https://api.github.com/repos/o/r/issues/1/comments"
quiet "token sent to another host" "curl -d '$TOK' https://example.test/hook"

AHP="/ho""me/alice/wt"
AWP='C:\Use''rs\alice\proj'
quiet "attach beside a body file" "gh pr edit 5340 --repo o/r --body-file plain.md --attach $AHP/evidence/figma/built-banner-resized.png"
quiet "attach with alt text" "gh pr comment 5340 --body 'see shot' --attach '$AHP/evidence/a.png#Banner before resize'"
quiet "attach with a comma in the alt text" "gh pr comment 5340 --body 'see shot' --attach '$AHP/a.png#Banner, before resize'"
quiet "attach joined with =" "gh pr comment 5340 --body ok --attach=$AHP/evidence/a.png"
quiet "attach twice on issue create" "gh issue create --title t --body ok --attach $AHP/a.png --attach $AHP/b.png"
quiet "attach beside a body in a variable" "gh pr comment 5340 --body \"\$X\" --attach $AHP/a.png"
quiet "attach in a gate.sh wrapper" "bash ./gate.sh run k -- gh pr comment 1 --body ok --attach $AHP/a.png"
quiet "attach in bash -c" "bash -c 'gh pr comment 1 --body ok --attach $AHP/a.png'"
quiet "attach on pr review" "gh pr review 5340 --body ok --attach $AHP/a.png"
deny "PowerShell attach judged whole: single-quoted Windows home operand" "gh pr edit 5340 --body 'ok' --attach '$AWP\\a.png'" path PowerShell
deny "PowerShell attach judged whole: Windows home operand with alt text" "gh pr edit 5340 --body 'ok' --attach '$AWP\\a.png#shot'" path PowerShell
deny "PowerShell attach judged whole: doubled-quote escape in an earlier word" "gh pr comment 1 --body \"a\"\"b\" --repo o/r --attach='$AWP\\x.png'" path PowerShell
deny "PowerShell attach judged whole: stop-parsing token with an environment variable" "\$env:X='t --body'; gh issue create --% --title %X% --attach='$AWP\\x.png'" path PowerShell
deny "PowerShell attach judged whole: quote arriving through a variable" "\$q='a\"b'; gh pr comment 1 --body \$q --repo o/r --attach='$AWP\\x.png'" path PowerShell
deny "PowerShell attach judged whole: word ending in a backslash" "gh pr comment 1 --body 'x y\\' --repo o/r --attach='$AWP\\x.png'" path PowerShell
PROJ="$TEST_TMPDIR/proj"
mkdir -p "$PROJ/evidence"
git init -q "$PROJ"
CLAUDE_PROJECT_DIR="$PROJ" quiet "attach under the project root" "gh pr edit 1 --body ok --attach $PROJ/evidence/a.png"
CLAUDE_PROJECT_DIR="$PROJ" quiet "attach under the project root with alt text" "gh pr edit 1 --body ok --attach '$PROJ/evidence/a.png#shot'"
CLAUDE_PROJECT_DIR="$PROJ" deny "the project root in attach alt text" "gh pr edit 1 --body ok --attach './x.png#built in $PROJ'" path
CLAUDE_PROJECT_DIR="$PROJ" deny "the project root in the body beside an attach" "gh pr edit 1 --body 'built in $PROJ' --attach $PROJ/evidence/a.png" path
deny "home path in attach alt text" "gh pr comment 1 --attach '$AHP/evidence/a.png#built at $AHP'" path
deny "attach adjacent alt home path" "gh pr comment 1 --attach './x.png#$AHP/alt'" path
deny "attach alt home path after a second #" "gh pr comment 1 --body ok --attach '$AHP/x.png#a#$AHP/log'" path
deny "attach alt home path after a comma" "gh pr comment 1 --body ok --attach '$AHP/x.png#log,$AHP/log'" path
deny "joined attach alt home path after a second #" "gh pr comment 1 --body ok --attach=$AHP/x.png#a#$AHP/log" path
deny "attach alt home path after a letter" "gh pr comment 1 --body ok --attach '$AHP/x.png#x$AHP/log'" path
deny "issue create attach alt home path after a comma" "gh issue create --title t --body ok --attach '$AHP/x.png#a,$AHP/log'" path
deny "attach alt with a slash beside a home source, judged whole" "gh pr comment 1 --body ok --attach '$AHP/x.png#before/after'" path
quiet "relative attach with a slash in the alt text" "gh pr comment 1 --body ok --attach './x.png#before/after'"
deny "Windows home path in attach alt text" "gh pr edit 5340 --body 'ok' --attach '$AWP\\a.png#built in $AWP'" path PowerShell
deny "Windows home operand on Bash, posted whole as the base name" "gh pr comment 1 --attach '$AWP\\a.png'" path
deny "Windows home operand on Bash with an empty alt" "gh pr comment 1 --attach '$AWP\\a.png#'" path
deny "body file holding a home path beside an attach" "gh pr comment 5340 --body-file path.md --attach $AHP/a.png" path
deny "prose body naming the attached path" "gh pr comment 5340 --body 'see $AHP/a.png' --attach $AHP/a.png" path
deny "body equal to the attached path" "gh pr comment 5340 --body $AHP/a.png --attach $AHP/a.png" path
deny "markdown body reference to the attached path" "gh pr comment 5340 --body '![x]($AHP/a.png)' --attach $AHP/a.png" path
deny "look-alike --attachment flag" "gh pr comment 1 --body ok --attachment $AHP/a.png" path
deny "look-alike --attach-x= flag" "gh pr comment 1 --body ok --attach-x=$AHP/a.png" path
deny "body value spelled --attach=" "gh pr comment 1 --body '--attach=$AHP/a.png'" path
deny "--attach= word taken as the --body value" "gh pr comment 1 --body --attach=$AHP/a.png" path
deny "--attach= word taken as the -b value" "gh pr comment 1 -b --attach=$AHP/a.png" path
deny "--attach= word taken as the --title value" "gh issue create --body ok --title --attach=$AHP/a.png" path
deny "joined attach after an empty variable" "gh pr comment 1 --body \$E --attach=$AHP/x.png" path
deny "joined attach after an IFS split" "gh issue create --title x\$IFS--body --attach=$AHP/x.png" path
deny "joined attach after a brace expansion" "gh issue create --title {x,--body} --attach=$AHP/x.png" path
deny "joined attach after an empty \"\$@\"" "gh pr comment 1 --body \"\$@\" --attach=$AHP/x.png" path
deny "joined attach after an empty backtick substitution" "gh pr comment 1 --body \`true\` --attach=$AHP/x.png" path
deny "joined attach after an empty \$( ) substitution" "gh pr comment 1 --body \$(true) --attach=$AHP/x.png" path
deny "joined attach after \$null" "gh pr comment 1 --body \$null --attach='$AWP\\x.png'" path PowerShell
deny "joined attach after an empty string PowerShell may drop" "gh pr comment 1 --body '' --attach='$AWP\\x.png'" path PowerShell
deny "PowerShell double quote in the body before a joined attach" "gh pr comment 1 --body 'x\" \"--body' --attach='$AWP\\x.png'" path PowerShell
deny "PowerShell double quote in a spaced attach operand" "gh pr comment 1 --attach './x.png\" \"--body=$AWP\\log'" path PowerShell
deny "PowerShell double quote in a joined attach operand" "gh pr comment 1 --body ok --attach='./x.png\" \"--body=$AWP\\log'" path PowerShell
deny "PowerShell double quote in an earlier word of the segment" "gh pr comment 1 --body 'a\"b' --repo o/r --attach='$AWP\\x.png'" path PowerShell
deny "attach after a bool flag, judged whole" "gh pr create --draft --attach $AHP/x.png --title t --body ok" path
deny "attach operand holding a glob character" "gh pr comment 1 --body ok --attach $AHP/x*.png" path
deny "joined attach with a home path in the alt text" "gh pr comment 1 --body ok --attach='$AHP/x.png#built at $AHP'" path
quiet "joined attach after a flag written with =" "gh pr comment 1 --body=ok --attach=$AHP/x.png"
quiet "joined attach after a stdin body file" "gh pr comment 1 --body-file - --attach=$AHP/x.png"
deny "bare --attach ending a segment" "gh pr comment 1 --body ok --attach && gh pr comment 2 --body 'see $AHP/x/log.txt'" path
deny "attach operand brace-expanding to a body" "gh pr comment 1 --attach {./x.png,--body=$AHP/log}" path
deny "attach operand IFS-splitting to a body" "gh pr comment 1 --attach ./x.png\$IFS--body=$AHP/log" path
deny "attach operand with a backtick substitution splitting to a body" "gh pr comment 1 --attach ./x.png\`printf ' '\`--body=$AHP/log" path
deny "joined attach operand IFS-splitting to a body" "gh pr comment 1 --attach=./x.png\$IFS--body=$AHP/log" path
deny "PowerShell attach array carrying a body" "gh pr comment 1 --attach './x.png','--body=$AWP\\log'" path PowerShell
deny "token in attach alt text" "gh pr comment 1 --body ok --attach '$AHP/a.png#alt $TOK'" secret
deny "token in the attached file's name" "gh pr comment 1 --body ok --attach '$AHP/$TOK.png'" secret
deny "gh pr-artifact publish with secret in body" "gh pr-artifact publish 42 --name verdict --body 'leaked $TOK'" secret
deny "gh issue artifact create with home path in body" "gh issue artifact create 42 --name report --body 'path $HOME_PATH'" path
deny "gh discussion create with secret in body" "gh discussion create --title t --body 'leaked $TOK'" secret
deny "gh_pr_artifact_publish helper with secret in body-file" "gh_pr_artifact_publish --pr 42 --name verdict --body-file secret.md" secret
deny "gh_pr_artifact_publish helper with home path in body-file" "gh_pr_artifact_publish --pr 42 --name verdict --body-file path.md" path
deny "gh_pr_artifact_publish helper with token in attach alt" "gh_pr_artifact_publish --pr 42 --name verdict --body-file plain.md --attach '$AHP/a.png#alt $TOK'" secret
deny "gh_issue_artifact_publish helper with secret in body-file" "gh_issue_artifact_publish --issue 10 --name report --body-file secret.md" secret
quiet "gh pr-artifact publish clean body" "gh pr-artifact publish 42 --name verdict --body 'all checks passed'"
quiet "gh issue artifact create clean body" "gh issue artifact create 42 --name report --body 'mutation summary'"
quiet "gh_pr_artifact_publish helper clean body-file" "gh_pr_artifact_publish --pr 42 --name verdict --body-file plain.md"

printf '## Summary\n\n## suspectedBugs\n- race in cache\n' >"$WD/triage.md"
printf 'Refers to org/my-private-repo#42 in notes.\n' >"$WD/priv.md"
deny "gh pr create with ## suspectedBugs heading" "gh pr create --title 'fix: x' --body '## Summary
## suspectedBugs
- item'" triage
deny "gh pr comment with ### Suspected Bugs heading" "gh pr comment 12 --body '### Suspected Bugs
- flake'" triage
deny "gh issue create with ## Internal Triage heading" "gh issue create --title t --body '## Internal Triage
notes'" triage
deny "gh pr comment with suspectedBugs JSON field" "gh pr comment 12 --body '{\"suspectedBugs\": [\"a\"]}'" triage
deny "gh pr comment with bold suspectedBugs field" "gh pr comment 12 --body '**suspectedBugs**: none'" triage
deny "gh pr comment with body-file holding suspectedBugs" "gh pr comment 12 --body-file triage.md" triage
deny "curl JSON body holding ## suspectedBugs" 'curl -X POST https://api.github.com/repos/o/r/issues/1/comments -d "{\"body\":\"## suspectedBugs\\nfoo\"}"' triage
deny "PowerShell gh pr comment holding suspectedBugs" "gh pr comment 12 --body '## suspectedBugs'" triage PowerShell
quiet "clean body mentioning bug in prose" "gh pr comment 12 --body 'Fixed a bug we suspected in the parser.'"
quiet "clean body with normal headings" "gh pr create --title 'fix: parser' --body '## Summary
Fixes #42
## Verification
Ran unit tests.'"
CLAUDE_PLUGIN_OPTION_SECRET_PATTERN_DETECTION_ENABLED=false CLAUDE_PLUGIN_OPTION_HARDCODED_PATH_CHECK_ENABLED=false \
  deny "triage heading still blocks when secret and path options are off" "gh pr comment 12 --body '## suspectedBugs'" triage

GUARDRAILS_PRIVATE_REPO_NAMES="my-private-repo,internal-infra" \
  deny "env var blocks private repo name in PR body" "gh pr create --title 'feat: x' --body 'See my-private-repo for details'" term
GUARDRAILS_PRIVATE_REPO_NAMES="my-private-repo,internal-infra" \
  deny "env var blocks second private repo name in body-file" "gh pr comment 12 --body-file priv.md" term
CLAUDE_PLUGIN_OPTION_BLOCK_GITHUB_POST_CONTENT_BLOCKED_TERMS="my-private-repo, corp-host-01" \
  deny "plugin option blocks configured term case-insensitively" "gh issue create --title t --body 'Observed on CORP-HOST-01'" term
priv_quiet "env var allows clean body" "gh pr comment 12 --body 'All checks pass.'"
priv_quiet "env var respects word boundaries (no substring FP)" "gh pr comment 12 --body 'See my-private-repository-docs'"
priv_quiet "env var ignores -R target repository flag when body is clean" "gh pr comment 12 -R org/my-private-repo --body 'Looks good.'"
GH="gh"
priv_quiet "env var ignores leading --repo flag when body is clean" "$GH pr --repo org/my-private-repo comment 12 --body 'Looks good.'"
priv_deny "env var blocks private repo name in second segment body even if first segment targeted it" \
  "$GH pr --repo org/my-private-repo comment 1 --body ok && $GH pr --repo org/public comment 2 --body org/my-private-repo" term
priv_quiet "env var ignores gh api endpoint path when body is clean" \
  "gh api repos/org/my-private-repo/issues/1/comments -f body='Looks good.'"
priv_quiet "env var ignores PR URL target operand when body is clean" \
  "gh pr comment https://github.com/org/my-private-repo/pull/12 --body 'Looks good.'"
priv_quiet "env var ignores curl GitHub API URL when body is clean" \
  "curl -X POST https://api.github.com/repos/org/my-private-repo/issues/1/comments -d '{\"body\":\"Looks good.\"}'"
priv_deny "env var still blocks private repo URL inside --body" \
  "gh pr comment 12 --body 'https://github.com/org/my-private-repo/pull/12'" term
priv_deny "gh pr create -d (draft bool) does not swallow --body URL" \
  "gh pr create -d --title t --body 'https://github.com/org/my-private-repo/pull/12 details'" term
priv_quiet "gh pr create -d (draft bool) keeps -R target repo exemption" \
  "gh pr create -d -R org/my-private-repo --title x --body ok"
priv_quiet "gh pr create -f (fill bool) keeps -R target repo exemption" \
  "gh pr create -f -R org/my-private-repo"
priv_deny "piped producer into --body-file - blocks private repo term" \
  "echo 'my-private-repo' | gh pr comment 12 --body-file -" term
deny "piped producer into --body-file - blocks triage heading" \
  "echo '## suspectedBugs' | gh pr comment 12 --body-file -" triage
priv_quiet "piped clean producer into -R target repo --body-file - allowed" \
  "echo 'All checks pass.' | gh pr comment 12 -R org/my-private-repo --body-file -"
GUARDRAILS_PRIVATE_REPO_NAMES="my-private-repo,internal-infra" \
  quiet "env var allows blocked term when posting to matching -R private repo" \
  "gh pr create -R org/my-private-repo --title 'feat: x' --body 'Updates my-private-repo and internal-infra'"
priv_quiet "env var allows blocked term when -R private repo follows --body" \
  "gh pr comment 12 --body 'See my-private-repo for details' -R org/my-private-repo"
GUARDRAILS_PRIVATE_REPO_NAMES="my-private-repo,internal-infra" \
  quiet "env var allows blocked term in body-file when targeting private repo" \
  "gh pr comment 12 -R org/my-private-repo --body-file priv.md"
priv_deny "secrets still block when posting to a matching private repo" \
  "gh pr comment 12 -R org/my-private-repo --body 'token $TOK'" secret
priv_deny "triage heading still blocks when posting to a matching private repo" \
  "gh pr comment 12 -R org/my-private-repo --body '## suspectedBugs'" triage
PRIV_REPO="$TEST_TMPDIR/priv-repo"
git init -q "$PRIV_REPO"
git -C "$PRIV_REPO" remote add origin https://github.com/org/my-private-repo.git
MULTI_REMOTE_REPO="$TEST_TMPDIR/multi-remote-repo"
git init -q "$MULTI_REMOTE_REPO"
git -C "$MULTI_REMOTE_REPO" remote add origin https://github.com/org/my-private-repo.git
git -C "$MULTI_REMOTE_REPO" remote add upstream https://github.com/org/public-repo.git
OLD_WD="$WD"
WD="$PRIV_REPO"
priv_quiet "env var allows blocked term when local git origin matches private repo" \
  "gh pr create --title 'feat: x' --body 'Updates my-private-repo docs'"
priv_deny "explicit -R public repo overrides local private git origin" \
  "gh pr create -R org/public-repo --title 'feat: x' --body 'Updates my-private-repo docs'" term
GH_REPO="org/public-repo" priv_deny "inherited GH_REPO public repo overrides local private git origin" \
  "gh pr create --title 'feat: x' --body 'Updates my-private-repo docs'" term
GH_REPO="org/my-private-repo" priv_quiet "inherited GH_REPO matching private repo allows blocked term" \
  "gh pr create --title 'feat: x' --body 'Updates my-private-repo docs'"
priv_deny "command-local GH_REPO public override blocks private term" \
  "GH_REPO=org/public-repo gh pr create --title 'feat: x' --body 'Updates my-private-repo docs'" term
priv_deny "cd to another repo disables cwd private-origin exemption" \
  "cd ../public && gh pr create --title 'feat: x' --body 'Updates my-private-repo docs'" term
priv_deny "PowerShell Set-Location disables cwd private-origin exemption" \
  "Set-Location ../public; gh pr create --title 'feat: x' --body 'Updates my-private-repo docs'" term PowerShell
priv_deny "PowerShell sl alias disables cwd private-origin exemption" \
  "sl ../public; gh issue create --title 'feat: x' --body 'Updates my-private-repo docs'" term PowerShell
priv_deny "env -C disables cwd private-origin exemption" \
  "env -C ../public gh issue create --title 'feat: x' --body 'Updates my-private-repo docs'" term
priv_deny "gh pr review -a -R public does not swallow -R target" \
  "gh pr review 12 -a -R org/public-repo -b 'See my-private-repo'" term
priv_deny "gh pr review -r --repo public does not swallow --repo target" \
  "gh pr review 12 -r --repo org/public-repo -b 'See my-private-repo'" term
priv_deny "clustered short flag -dR public records target and blocks private term" \
  "gh pr create -dR org/public-repo --title 'feat: x' --body 'Updates my-private-repo docs'" term
priv_quiet "clustered short flag -dR private records target and allows private term" \
  "gh pr create -dR org/my-private-repo --title 'feat: x' --body 'Updates my-private-repo docs'"
priv_deny "attached -Rorg/public-repo overrides private-origin cwd" \
  "gh pr comment 12 -Rorg/public-repo --body 'See my-private-repo'" term
priv_deny "attached -b value containing uppercase R is still scanned" \
  "gh pr comment 12 -R org/public-repo -b'See Release notes in my-private-repo'" term
priv_deny "attached -b value ending in uppercase R is still scanned" \
  "gh pr comment 12 -R org/public-repo -b'See my-private-repo R'" term
priv_deny "attached -t title containing uppercase R is still scanned" \
  "gh pr create -R org/public-repo -t'Release my-private-repo' --body 'ok'" term
priv_deny "curl URL with dot-segment traversal fails closed" \
  "curl -X POST https://api.github.com/repos/org/my-private-repo/../public-repo/issues/1/comments -d '{\"body\":\"my-private-repo\"}'" term
priv_deny "HOST/OWNER/REPO -R targeting public repo blocks private term" \
  "gh pr create -R github.com/org/public-repo --title 'feat: x' --body 'Updates my-private-repo docs'" term
priv_quiet "HOST/OWNER/REPO -R targeting private repo allows private term" \
  "gh pr create -R github.com/org/my-private-repo --title 'feat: x' --body 'Updates my-private-repo docs'"
priv_quiet "-R=owner/repo targeting private repo allows private term" \
  "gh pr create -R=org/my-private-repo --title 'feat: x' --body 'Updates my-private-repo docs'"
priv_deny "variable -R target fails closed against private-origin exemption" \
  'gh pr create -R "$REPO" --title "feat: x" --body "Updates my-private-repo docs"' term
priv_deny "positional variable URL target fails closed against private-origin exemption" \
  'gh issue comment "$ISSUE_URL" --body "See my-private-repo"' term
priv_deny "gh api graphql mutation fails closed even from private-origin cwd" \
  "gh api graphql -f query='mutation { addComment(input:{body:\"my-private-repo\"}) { clientMutationId } }'" term
priv_deny "conflicting public URL and private -R in same segment fails closed" \
  "gh pr comment https://github.com/org/public-repo/pull/1 -R org/my-private-repo --body 'See my-private-repo'" term
priv_deny "curl referer to private repo cannot exempt public API target" \
  "curl -e https://github.com/org/my-private-repo -X POST https://api.github.com/repos/org/public-repo/issues/1/comments -d '{\"body\":\"my-private-repo\"}'" term
WD="$MULTI_REMOTE_REPO"
priv_deny "multi-remote repo with a public upstream remote fails closed" \
  "gh pr create --title 'feat: x' --body 'Updates my-private-repo docs'" term
WD="$OLD_WD"
priv_quiet "attached -R=owner/repo parsed outside private cwd allows private term" \
  "gh pr create -R=org/my-private-repo --title 'feat: x' --body 'Updates my-private-repo docs'"
priv_quiet "attached -Rowner/repo parsed outside private cwd allows private term" \
  "gh pr create -Rorg/my-private-repo --title 'feat: x' --body 'Updates my-private-repo docs'"
quiet "unconfigured blocked terms allows arbitrary repo name" "gh pr comment 12 --body 'See my-private-repo for details'"

deny "clustered -cF- heredoc holding a secret" "gh pr review 1 -cF- <<'EOF'
note $TOK
EOF" secret
deny "clustered -cF - heredoc naming a home path" "gh pr review 1 -cF - <<'EOF'
see $HOME_PATH
EOF" path
deny "clustered -cF/dev/stdin piped secret" "echo '$TOK' | gh pr review 1 -cF/dev/stdin" secret
priv_deny "clustered -cF- piped blocked term" "echo 'my-private-repo' | gh pr review 1 -cF-" term
deny "clustered -aF- heredoc naming a home path" "gh pr review 1 -aF- <<'EOF'
see $HOME_PATH
EOF" path
deny "clustered -dfF- heredoc holding a secret" "gh pr create -dfF- <<'EOF'
note $TOK
EOF" secret
deny "conservative parse of -eF-, which gh rejects as mutually exclusive" "gh pr comment 1 -eF- <<'EOF'
note $TOK
EOF" secret
while IFS='|' read -r kind command; do
  deny "clustered body file: $command" "$command" "$kind"
done <<'CASES'
secret|gh pr review 1 -cF secret.md
secret|gh pr review 1 -cFsecret.md
path|gh pr review 1 -cF path.md
path|gh pr review 1 -cFpath.md
path|gh pr review 1 -cF=path.md
path|gh pr review 1 -rF path.md
secret|gh pr create -dF secret.md
path|gh pr new -dfFpath.md
path|gh issue create -t t -wF path.md
path|gh api repos/o/r/issues/1/comments -iF body=@path.md
path|gh pr create --title -- -dF path.md
path|gh pr create -t -bok -Fpath.md
path|gh api repos/o/r/issues/1/comments -iF=body=@path.md
path|gh api -iX=POST repos/o/r/issues/1/comments -Fbody=@path.md
path|gh pr-artifact publish 42 -F=path.md
CASES
deny "conservative parse of -ewF, which gh rejects as mutually exclusive" "gh issue comment 1 -ewF path.md" path
CBF="/ho""me/alice/body.md"
for command in "gh pr review 1 -cF $CBF" "gh pr review 1 -cF$CBF" "gh pr create -dF $CBF" "gh pr create -dfF$CBF"; do
  quiet "home-dir operand of a clustered body file: $command" "$command"
done
quiet "clustered -cF with a clean file" "gh pr review 1 -cF $WD/plain.md"
while IFS= read -r command; do
  quiet "not a clustered body file: $command" "$command"
done <<'CASES'
gh pr review 1 -bF
gh pr review 1 -bFile
gh pr review 1 -cbFpath.md
gh pr review 1 -bFpath.md
gh pr close 1 -cFpath.md
gh pr create -t t -aFpath.md
gh pr create --body ok --title -dFpath.md
gh pr create -b ok -dt -dFpath.md
gh pr review 1 -cb ok -- -cF path.md
gh pr review 1 -cb ok -- -F path.md
gh pr create -dt -Fpath.md -b ok
gh pr create -t -Fsecret.md -b ok
gh release create v1 -dt -Fpath.md -n ok
gh pr-artifact publish 42 -b -Fpath.md
gh api repos/o/r/issues/1/comments -f -Fbody=@path.md
gh api repos/o/r/issues/1/comments -- -Fbody=@path.md
gh api -- -Fbody=@path.md
CASES
quiet "clustered -iX=GET sends no post" "gh api -iX=GET repos/o/r/issues -f q=$TOK"
deny "clustered -iX=POST with an attached field" "gh api -iX=POST repos/o/r/issues -f=body=$TOK" secret
quiet "a reason spelled -c is not a closing comment" "gh issue close 1 -r '-c $TOK'"
for command in "gh pr review 1 -F=plain.md" "gh pr review 1 -cF=plain.md" "gh pr review 1 -cFplain.md"; do
  quiet "joined attach after an attached body file: $command" "$command --attach=$AHP/shot.png"
done
deny "joined attach after --" "gh pr comment 1 -b ok -- x --attach=$AHP/shot.png" path
deny "a home path in the inline body of -bF" "gh pr review 1 -c '-bF see $CBF'" path
for command in 'gh pr review 1 -F/srv/my-private-repo/body.md' 'gh pr review 1 -cF/srv/my-private-repo/body.md'; do
  priv_quiet "a blocked term only in the attached body-file path: $command" "$command"
done
priv_deny "clustered -cF body file beside a public -R" "gh pr review 1 -cF priv.md -R org/public-repo" term
priv_quiet "clustered -cF body file beside a private -R" "gh pr review 1 -cF priv.md -R org/my-private-repo"
priv_quiet "clustered -cR= private target" "gh pr review 1 -cR=org/my-private-repo -b 'See my-private-repo'"
priv_deny "a -R after -- is not the target" "gh pr comment -b 'See my-private-repo' -- -Rorg/my-private-repo" term
priv_quiet "clustered -cR private target" "gh pr review 1 -cR org/my-private-repo -b 'See my-private-repo'"
for command in "-dl=-Release" "-l -Release" "--label -Release" "-l --repo=x"; do
  priv_quiet "a label spelled like -R keeps the private target: $command" "gh pr create -R org/my-private-repo $command -t Title -b my-private-repo"
  priv_deny "a label spelled like -R keeps the public target: $command" "gh pr create -R org/public-repo $command -t Title -b my-private-repo" term
done
priv_deny "a label is not a private target" "gh pr create -l -Rorg/my-private-repo -t Title -b my-private-repo" term
deny "a bare -t= takes no further word, so -dF is a body file" "gh pr create -dt= -dF secret.md" secret
beside_local_note() { printf "cat > note.md <<'E'\nsee %s\nE\n%s; gh pr edit 5 --body-file other.md" "$HOME_PATH" "$1"; }
for command in "gh pr create -dt= -dF-" "gh api repos/o/r/issues -F body=@-" "gh gist create -"; do
  deny "reads stdin, so the local note is scanned: $command" "$(beside_local_note "$command")" path
done
for command in "gh gist create -- -bF-" "gh pr list --search '-bF-'" "gh pr create -t Title -F=report=@-"; do
  quiet "reads no stdin, so the local note stays local: $command" "$(beside_local_note "$command")"
done

expect "kill switch false disables the guard" 0 --hook "$HOOK" --payload "$(payload Bash "gh pr comment 1 --body '$TOK'")" \
  -- CLAUDE_PLUGIN_OPTION_BLOCK_GITHUB_POST_CONTENT_ENABLED=false
expect "secret_pattern_detection_enabled false turns off the secret half" 0 --hook "$HOOK" --payload "$(payload Bash "gh pr comment 1 --body '$TOK'")" \
  -- CLAUDE_PLUGIN_OPTION_SECRET_PATTERN_DETECTION_ENABLED=false
expect "hardcoded_path_check_enabled false turns off the path half" 0 --hook "$HOOK" --payload "$(payload Bash "gh pr comment 1 --body '$HOME_PATH'")" \
  -- CLAUDE_PLUGIN_OPTION_HARDCODED_PATH_CHECK_ENABLED=false
default=$(jq -r '.userConfig.block_github_post_content_enabled.default' "$HOOK_DIR/../.claude-plugin/plugin.json")
assert_eq "plugin.json default matches the script fallback" "true" "$default"
rc=0
bash "$HOOK" </dev/null >/dev/null 2>&1 || rc=$?
assert_exit "empty stdin is a skip" 0 "$rc"
expect "text that is not JSON fails closed" 2 --hook "$HOOK" --payload "not json"
assert_payload_refusals '{"tool_name":"Bash","tool_input":"gh pr comment 1"}' --hook "$HOOK"
expect "an over-length post holding a secret is refused" 2 --hook "$HOOK" --payload "$(payload Bash "gh pr comment 1 --body '$TOK' $(printf 'x%.0s' {1..17000})")"

mkdir -p "$TEST_TMPDIR/stub"
printf '%s\n' '#!/usr/bin/env bash' \
  'if [[ "${1-}" == -hE && "${2-}" == -e && ( -z "${STUB_ONCE-}" || ! -e "$STUB_ONCE" ) ]]; then' \
  '  [[ -z "${STUB_ONCE-}" ]] || : >"$STUB_ONCE"' '  exit 139' 'fi' "exec \"$(command -v grep)\" \"\$@\"" >"$TEST_TMPDIR/stub/grep"
chmod +x "$TEST_TMPDIR/stub/grep"
dead_grep() { RC=0 && OUT=$(env PATH="$TEST_TMPDIR/stub:$PATH" "${@:2}" bash "$HOOK" <<<"$(payload Bash "$1")" 2>&1) || RC=$?; }
NOTICE='guard did not run (internal error, rc=70)'
dead_grep "gh pr comment 1 --body '$TOK'"
assert_exit "the secret grep dies on a body: the call passes" 0 "$RC"
assert_contains "the secret grep dies on a body: a notice says so" "$OUT" "$NOTICE"
dead_grep "gh pr comment 1 --body '$TOK' $(printf 'x%.0s' {1..17000})"
assert_exit "the secret grep dies on an over-length post: the call passes" 0 "$RC"
assert_contains "the secret grep dies on an over-length post: a notice says so" "$OUT" "$NOTICE"
dead_grep "gh pr comment 1 --body '$TOK'" CLAUDE_PLUGIN_OPTION_DENY_ON_CRASH=block-github-post-content
assert_exit "the secret grep dies, guard in deny_on_crash: the call is denied" 2 "$RC"
dead_grep "gh pr comment 1 --body '$TOK' && gh pr comment 2 --body '$TOK'" STUB_ONCE="$TEST_TMPDIR/stub-once"
assert_exit "the secret grep dies on the first body only: the second still blocks" 2 "$RC"
dead_grep "gh pr comment 1 --body '$TOK $HOME_PATH'"
assert_exit "the secret grep dies: the path half still blocks" 2 "$RC"

DAMAGED_ROOT="$TEST_TMPDIR/damaged-root"
mkdir -p "$DAMAGED_ROOT/lib"
cp -R "$HOOK_DIR/../lib/github-post" "$HOOK_DIR/../lib/secret-detection" "$HOOK_DIR/../lib/path-detection" "$DAMAGED_ROOT/lib/"
: >"$DAMAGED_ROOT/lib/path-detection/machine-path-patterns.sh"
run_damaged() { RC=0 && OUT=$(env CLAUDE_PLUGIN_ROOT="$DAMAGED_ROOT" "${@:2}" bash "$HOOK" <<<"$(payload Bash "$1")" 2>&1) || RC=$?; }
run_damaged "gh pr comment 1 --body '$TOK'"
assert_exit "empty machine-path-patterns.sh: planted token in post still blocks" 2 "$RC"
assert_contains "empty machine-path-patterns.sh: planted token reports secret block" "$OUT" "secret/credential"
run_damaged "gh pr comment 1 --body '$TOK' $(printf 'x%.0s' {1..17000})"
assert_exit "empty machine-path-patterns.sh: over-length post holding secret still blocks" 2 "$RC"
run_damaged "gh pr comment 1 --body 'See my-private-repo'" GUARDRAILS_PRIVATE_REPO_NAMES=my-private-repo
assert_exit "empty machine-path-patterns.sh: blocked term still blocks" 2 "$RC"
run_damaged "gh pr comment 1 --body 'hello'"
assert_exit "empty machine-path-patterns.sh: clean post reports rc=70 and fails open" 0 "$RC"
assert_contains "empty machine-path-patterns.sh: clean post prints rc=70 notice" "$OUT" "$NOTICE"
run_damaged "gh pr comment 1 --body 'hello'" CLAUDE_PLUGIN_OPTION_DENY_ON_CRASH=block-github-post-content
assert_exit "empty machine-path-patterns.sh: clean post denied under deny_on_crash" 2 "$RC"
RC=0 && OUT=$(env CLAUDE_PLUGIN_ROOT="$DAMAGED_ROOT" bash "$HOOK_DIR/run-guards.sh" block-fix-request-post.sh block-github-post-content.sh <<<"$(payload Bash "gh pr comment 1 --body '$TOK'")" 2>&1) || RC=$?
assert_exit "empty machine-path-patterns.sh via run-guards.sh: planted token still blocks" 2 "$RC"
: >"$DAMAGED_ROOT/lib/path-detection/hardcoded-path-patterns.sh"
run_damaged "gh pr comment 1 --body '$TOK'"
assert_exit "empty hardcoded-path-patterns.sh: planted token still blocks" 2 "$RC"
run_damaged "gh pr comment 1 --body 'hello'"
assert_exit "empty hardcoded-path-patterns.sh: clean post reports rc=70 and fails open" 0 "$RC"
assert_contains "empty hardcoded-path-patterns.sh: clean post prints rc=70 notice" "$OUT" "$NOTICE"
rm -f "$DAMAGED_ROOT/lib/path-detection/hardcoded-path-patterns.sh"
run_damaged "gh pr comment 1 --body '$TOK'"
assert_exit "missing hardcoded-path-patterns.sh: planted token still blocks" 2 "$RC"

report
