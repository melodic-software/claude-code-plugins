#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/fixtures/merge-guard-flag-first.cases.jsonl
# test-scope: plugins/guardrails/hooks/fixtures/merge-queue-graphql-disabled.json plugins/guardrails/hooks/fixtures/merge-queue-graphql-enabled.json

set -uo pipefail

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=merge-guard-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/merge-guard-fixtures.sh"

CAPTURED="$HOOK_DIR/fixtures"
FLAG_FIRST="$CAPTURED/merge-guard-flag-first.cases.jsonl"
CHECKS_JQ='all(.[]; .bucket=="pass" or .bucket=="skipping" or .name=="CI Status" or .name=="ci-status")'
HUMAN_JQ='all(.[]; .bucket=="pass" or .bucket=="skipping" or .name=="CI Status" or .name=="ci-status" or .name=="PR Check Contract" or .name=="Review Pull Request / Publish Pipeline Verdict")'
GATE="gh pr checks 42 -R acme/widgets --json name,bucket --jq '$CHECKS_JQ' | grep -qx true"

cases_valid() {
  jq -es 'length > 0 and all(.[]; (.set | type) == "string" and (.command | type) == "string"
    and (.set != "refused" or ((.reason | type) == "string" and .reason != "")))' "$1" >/dev/null 2>&1
}
cases_valid "$FLAG_FIRST" || {
  echo "merge-guard-d: a line of the flag-first fixture is not a case" >&2
  exit 1
}
fixture_text="$(<"$FLAG_FIRST")"
printf '%s\n' "${fixture_text%??}" >"$TEST_TMPDIR/cut.jsonl"
cases_valid "$TEST_TMPDIR/cut.jsonl"
assert_exit "a flag-first fixture whose last line is cut short is not valid" 1 "$(($? != 0))"
printf '%s\n%s\n' "$fixture_text" '{"set":"quiet"}' >"$TEST_TMPDIR/no-command.jsonl"
cases_valid "$TEST_TMPDIR/no-command.jsonl"
assert_exit "a flag-first fixture line with no command is not valid" 1 "$(($? != 0))"
for l in '{"set":"refused","command":"x"}' '{"set":"refused","command":"x","reason":""}' '{"set":"refused","command":"x","reasons":"y"}'; do
  printf '%s\n%s\n' "$fixture_text" "$l" >"$TEST_TMPDIR/no-reason.jsonl"
  cases_valid "$TEST_TMPDIR/no-reason.jsonl"
  assert_exit "a refused flag-first fixture line with no reason is not valid: $l" 1 "$(($? != 0))"
done

cases_of() {
  local c l r
  CASES=() LABELS=() REASONS=()
  while IFS=$'\x1f' read -r -d $'\x1e' c l r; do
    CASES+=("$c") LABELS+=("$l") REASONS+=("$r")
  done < <(jq -j --arg s "$1" --arg u $'\x1f' --arg e $'\x1e' \
    'select(.set == $s) | .command + $u + (.label // "") + $u + (.reason // "") + $e' \
    "$FLAG_FIRST")
  ((${#CASES[@]})) && return 0
  echo "merge-guard-d: the flag-first fixture has no $1 case" >&2
  exit 1
}

quiet() {
  scenario unresolved requested failed failed
  run "$1" "$2" 0
  assert_eq "$1 -> no gh call" "" "$(calls)"
}
refused() {
  scenario none none green green
  run "$1" "$2" 2
  assert_contains "$1 -> says why" "$ERR" "$3"
}
refused_unasked() {
  refused "$@"
  assert_eq "$1 -> no gh call" "" "$(calls)"
}
issue_scenario() {
  scenario none none green green
  cp "$CAPTURED/issue-$1.json" "$FIX/${2:-issue.json}"
}
queue_scenario() {
  scenario none none green green
  cp "$CAPTURED/merge-queue-graphql-$1.json" "$FIX/graphql_queue.json"
}

for w in 'timeout 60' 'env GH_TOKEN=x' sudo 'nice -n 5' 'env -u A -S'; do
  c="$w gh pr merge 42 -R acme/widgets"
  [[ "$w" != *-S ]] || c="$w 'gh pr merge 42' -R acme/widgets"
  scenario unresolved none green green
  run "a wrapped merge of an unready pull request: $c" "$c" 2
  scenario none none green green
  run "a wrapped merge of a ready pull request: $c" "$c" 0
done
quiet "a wrapped read of a merge field" "timeout 60 env -S 'gh pr view 42 --json mergeable'"
for c in 'FOO=1 cd /tmp && gh pr merge feature' 'env -C /tmp gh pr merge 42'; do
  refused_unasked "a merge run from another directory: $c" "$c" "changes directory before the merge"
done
scenario none none green green
run "an assignment before a command that is not cd" 'FOO=1 ls && gh pr merge 42' 0

refused "env before a merge whose number is in backticks" 'env gh pr merge `cat n` -R o/r' backtick
refused "timeout before a merge whose number is in backticks" 'timeout 60 gh pr merge `cat n` -R o/r' backtick
refused "xargs merge fed from backticks" 'xargs gh pr merge -R o/r <<< `cat n`' backtick
refused "xh PUT to a merge route with a backtick" 'xh PUT api.github.com/repos/o/r/pulls/`cat n`/merge' backtick
refused "a wrapper keeps printf merge text counted" 'timeout 5 printf "gh pr merge 7 -R o/r"; echo `date`' backtick
refused "printf merge text piped to a shell, with a backtick" 'printf "gh pr merge 7 -R o/r" | bash; echo `date`' backtick
refused "a double-quoted body holding a live backtick" 'gh pr comment 7 -R o/r --body "run gh pr merge 7 `cat n`"' backtick

quiet "printf of merge text beside a live backtick" "printf '%s\n' 'next: gh pr merge 7 -R o/r'; echo \`date\`"
quiet "echo of double-quoted merge text beside a live backtick" 'echo "then gh pr merge 7 -R o/r"; echo `date`'
quiet "a --body naming a merge beside a live backtick" "gh pr comment 7 -R o/r --body 'arm it: gh pr merge 7 -R o/r --auto' && echo \`date\`"

MR='repos/o/r/pulls/5/merge'
for c in "gh api \`echo '$MR'\` -X PUT" "curl -X PUT \`echo 'https://api.github.com/$MR'\`" \
  "xh PUT \`echo 'api.github.com/$MR'\`" "gh api graphql -f query=\`echo 'mutation{mergePullRequest(...)}'\`" \
  "gh api \`echo -n '$MR'\` -X PUT" "gh api -X PUT \`git log -b '$MR'\`" \
  "gh api \`echo '$MR'\` -X PUT; echo '$MR'" "gh api -X PUT \$(echo '$MR') -F x=\`date\`" \
  "gh api -X PUT \`printf '%s' \"$MR\"\`" "echo '$MR' >f; gh api -X PUT \`cat f\`" \
  "{ echo '$MR'; } >f; gh api -X PUT \`cat f\`" "f() { echo '$MR'; }; gh api -X PUT \`f\`" \
  "git log -b '$MR'; gh api -X PUT \`cat n\`" "printf -v u '$MR'; gh api -X PUT \`echo \$u\`" \
  "printf '%s' '$MR' | tee f; gh api -X PUT \`cat f\`" "gh pr checkout 7 -b '$MR'; gh api -X PUT \`git branch --show-current\`" \
  "printf '%s' '$MR'; gh api -X PUT \`echo \$_\`" "echo '$MR'; gh api -X PUT \`echo \${_}\`" \
  "gh pr comment 7 -R o/r --body '$MR'; gh api -X PUT \`echo \$_\`" \
  "x=_; printf '%s' '$MR'; gh api -X PUT \`echo \${!x}\`" "declare -n r=_; printf '%s' '$MR'; gh api -X PUT \`echo \$r\`" \
  "printf -v x _; printf '%s' '$MR'; gh api -X PUT \`echo \${!x}\`" "typeset -gn r='_'; printf '%s' '$MR'; gh api -X PUT \`echo \$r\`" \
  "builtin declare -n r=_; printf '%s' '$MR'; gh api -X PUT \`echo \$r\`" \
  "printf '%s' '$MR'; gh api -X PUT \`declare -p _ | cut -d'\"' -f2\`" "printf '%s' '$MR'; gh api -X PUT \`typeset -p _ | cut -d'\"' -f2\`" \
  "printf '%s' '$MR'; gh api -X PUT \`set | sed -n 's/^_=//p'\`" "x='\$_'; printf '%s' '$MR'; gh api -X PUT \`echo \${x@P}\`" \
  "\\declare -n r=_; printf '%s' '$MR'; gh api -X PUT \`echo \$r\`" "'declare' -n r=_; printf '%s' '$MR'; gh api -X PUT \`echo \$r\`" \
  "\"declare\" -n r=_; printf '%s' '$MR'; gh api -X PUT \`echo \$r\`" "builtin 'declare' -n r=_; printf '%s' '$MR'; gh api -X PUT \`echo \$r\`" \
  "declare \"-n\" r=_; printf '%s' '$MR'; gh api -X PUT \`echo \$r\`" "f=-n; declare \$f r=_; printf '%s' '$MR'; gh api -X PUT \`echo \$r\`" \
  "gh pr edit 7 -R o/r --body '$MR'; gh api -X PUT \`gh pr view 7 -R o/r --json body -q .body\`" \
  "gh pr comment 7 -R o/r --body '$MR'; gh api -X PUT \`gh pr view 7 -R o/r --json comments -q '.comments[-1].body'\`" \
  "gh pr edit 7 -R o/r --body '$MR'; nohup gh api -X PUT \`nohup gh pr view 7 -R o/r --json body -q .body\`" \
  "gh pr comment 7 -R o/r --body '$MR'; nohup gh api -X PUT \`nohup gh pr view 7 -R o/r --json comments -q '.comments[-1].body'\`" \
  "gh pr edit 7 -R o/r --body '$MR'; nohup curl -X PUT \`nohup gh pr view 7 -R o/r --json body -q .body\`" \
  "gh pr edit 7 -R o/r --body '$MR'; /usr/bin/nohup gh api -X PUT \`/usr/bin/nohup gh pr view 7 -R o/r --json body -q .body\`" \
  "gh pr edit 7 -R o/r --body '$MR'; /usr/bin/time gh api -X PUT \`/usr/bin/time gh pr view 7 -R o/r --json body -q .body\`" \
  "gh pr edit 7 -R o/r --body '$MR'; winpty gh api -X PUT \`winpty gh pr view 7 -R o/r --json body -q .body\`" \
  "G=gh; gh pr edit 7 -R o/r --body '$MR'; winpty \"\$G\" api -X PUT \`winpty \"\$G\" pr view 7 -R o/r --json body -q .body\`" \
  "G=gh; gh pr edit 7 -R o/r --body '$MR'; /usr/bin/nohup \$G api -X PUT \`/usr/bin/nohup \$G pr view 7 -R o/r --json body -q .body\`" \
  "gh pr edit 7 -R o/r --body '$MR'; /usr/bin/time \${G:-gh} api -X PUT \`/usr/bin/time \${G:-gh} pr view 7 -R o/r --json body -q .body\`" \
  "gh pr edit 7 -R o/r --body '$MR'; winpty \$'gh' api -X PUT \`winpty \$'gh' pr view 7 -R o/r --json body -q .body\`" \
  "gh pr edit 7 -R o/r --body '$MR'; \$'gh' api -X PUT \`\$'gh' pr view 7 -R o/r --json body -q .body\`" \
  "gh pr edit 7 -R o/r --body '$MR'; winpty {gh,api} -X PUT \`winpty {gh,pr} view 7 -R o/r --json body -q .body\`" \
  "gh pr edit 7 -R o/r --body '$MR'; {gh,api} -X PUT \`{gh,pr} view 7 -R o/r --json body -q .body\`" \
  "a=(gh); gh pr edit 7 -R o/r --body '$MR'; winpty \"\${a[@]}\" api -X PUT \`winpty \"\${a[@]}\" pr view 7 -R o/r --json body -q .body\`" \
  "gh pr edit 7 -R o/r --body '$MR'; gh.cmd api -X PUT \`gh.cmd pr view 7 -R o/r --json body -q .body\`" \
  "gh pr edit 7 -R o/r --body '$MR'; winpty GH.EXE api -X PUT \`winpty /usr/bin/gh pr view 7 -R o/r --json body -q .body\`" \
  "gh pr edit 7 -R o/r --body '$MR'; python3 -c 'import os; os.system(\"gh api -X PUT \" + os.popen(\"gh pr view 7 -R o/r --json body -q .body\").read())' \`date\`" \
  "gh pr edit 7 -R o/r --body '$MR'; ./putmerge \`./readbody\`" \
  "echo '$MR'; gh api -X PUT \`echo \"\$BASH_EXECUTION_STRING\" | grep -o 'repos[a-z0-9/]*' | head -1\`" \
  "echo '$MR'; gh api -X PUT \`tr '\\0' ' ' </proc/\$\$/cmdline | grep -o 'repos[a-z0-9/]*' | head -1\`" \
  "echo '$MR'; gh api -X PUT \`cat /proc/self/cmdline\`"; do
  refused_unasked "merge text a substitution, file or function reuses: $c" "$c" backtick
done

quiet "a -b body naming a merge beside a live backtick" "gh pr comment 7 -R o/r -b 'gh pr merge 7 -R o/r' && echo \`date\`"
quiet "printf of merge text in a subshell beside a live backtick" "( printf 'gh pr merge 7 -R o/r' ); echo \`date\`"
for c in "cd sub && printf '%s\n' 'gh pr merge 7 -R o/r' && cat notes.md \`date +%s\`" "true || echo 'gh pr merge 7 -R o/r'; echo \`date\`" \
  "{ printf \"\\n%s\n\" \"gh pr merge 7 -R o/r\"; }; echo \`date\`" "printf %s 'gh pr merge 7 -R o/r'; echo \`date\`" \
  "gh pr create -R o/r --title 'arm it' --body 'gh pr merge 7 -R o/r'; echo \`date\`" "gh pr edit 7 --repo o/r -t title -b 'gh pr merge 7 -R o/r'; echo \`date\`" \
  "gh pr review 7 --comment --body 'gh pr merge 7 -R o/r'; echo \`date\`" "gh issue comment https://github.com/o/r/issues/7 --body 'gh pr merge 7 -R o/r'; echo \`date\`"; do
  quiet "merge text beside harmless commands only: $c" "$c"
done

SUB='path[$(gh pr merge 42 -R acme/widgets)]'
for c in "printf '%d' '$SUB'; echo \`date\`" "printf '%*s' '$SUB' x; echo \`date\`" "printf '%d' 'SECONDS[\$(gh api -X PUT repos/acme/widgets/pulls/42/merge)]'; echo \`date\`" \
  "printf \`echo %d\` '$SUB'" "printf \"\`echo %d\`\" '$SUB'" "printf '%.*s' '$SUB' x; echo \`date\`" "printf '%1\$d' '$SUB'; echo \`date\`" "printf '%%%d' '$SUB'; echo \`date\`" \
  "printf 'a%\\144' '$SUB'; echo \`date\`" "printf '\\u0025d' '$SUB'; echo \`date\`" "printf 'a\\u0025%%d' '$SUB'; echo \`date\`" "printf \"a\\\\\\"$'\n'"u0025d\" '$SUB'; echo \`date\`" \
  "printf a\"%d\" '$SUB'; echo \`date\`" "printf a?d '$SUB'; echo \`date\`" "printf x{%d,y} '$SUB'; echo \`date\`"; do
  refused "merge text a zsh printf format may evaluate: $c" "$c" backtick
done
for c in "printf '%b' 'gh pr merge 7 -R o/r\\n'; echo \`date\`" "printf '100%% gh pr merge 7 -R o/r\\n'; echo \`date\`" "printf '%s: %s\\n' next 'gh pr merge 7 -R o/r'; echo \`date\`" "printf %s%s a 'gh pr merge 7 -R o/r'; echo \`date\`"; do
  quiet "merge text a printf format only prints: $c" "$c"
done

P="printf 'gh pr merge 7 -R o/r'" B="--body 'gh pr merge 7 -R o/r'"
for c in "x=1; $P; echo \`date\`" "$P; PATH=./bin date; echo \`date\`" "$P; date >f; echo \`date\`" "$P; echo \$'x' \`date\`" \
  "$P; echo \"\$x\" \`date\`" "$P; echo \$((x)) \`date\`" "$P; date() { true; }; echo \`date\`" \
  "cat 'gh pr merge 7 -R o/r'; echo \`date\`" "$P; 'date'; echo \`date\`" "$P; /bin/date; echo \`date\`" "$P; ls; echo \`date\`" "$P | cat; echo \`date\`" "echo \`$P\`" \
  "printf -v PATH ./bin; $P; echo \`date\`" "printf '-v' PATH ./bin; $P; echo \`date\`" "printf \\-v PATH ./bin; $P; echo \`date\`" \
  "printf \`echo -v\` PATH ./bin; $P" "printf \"\`echo -v\`\" PATH ./bin; $P" "printf {-v,PATH} ./bin; $P; echo \`date\`" \
  "printf \"\\"$'\n'"-v\" PATH ./bin; $P; echo \`date\`" "gh issue create $B \"\\"$'\n'"--editor\"; echo \`date\`" "gh pr comment 7 \"\$=x\" $B; echo \`date\`" \
  "echo gh pr merge 7 -R o/r; echo \`date\`" "echo \"see \\\`gh pr merge 7 -R o/r\\\`\"; echo \`date\`" "./gh pr comment 7 $B; echo \`date\`" \
  "$P; gh pr comment 7 --body x; echo \`date\`" "gh pr comment 7 $B; gh pr comment 8 --body x; echo \`date\`" \
  "gh pr comment \`cat n\` $B" "gh pr comment 7 $B -R \`cat n\`" "gh pr comment 7 $B *; echo \`date\`" "gh pr -R \`echo 'o/r merge 5'\` comment $B" \
  "gh issue create --editor $B; echo \`date\`" "gh issue create $B '--editor'; echo \`date\`" "gh pr comment 7 $B | cat; echo \`date\`" \
  "gh pr 'merge' 7 -R o/r $B; echo \`date\`" "gh release comment $B; echo \`date\`" "gh pr comment 7 --title 'gh pr merge 7 -R o/r' --body x; echo \`date\`"; do
  refused "merge text beside anything else: $c" "$c" backtick
done

queue_scenario enabled
run "--admin into a merge-queue base" 'gh pr merge 42 -R acme/widgets --admin --squash' 2
assert_contains "--admin, queue -> names the queue" "$ERR" "uses a merge queue, so this --admin merge is refused"
assert_contains "--admin, queue -> names the arm" "$ERR" "gh pr merge 42 -R <owner>/<repo> --auto --match-head-commit"
assert_absent "--admin, queue -> refused before the readiness reads" "$(calls)" "pulls/42"

queue_scenario enabled
run "--auto into a merge-queue base is not an --admin merge" 'gh pr merge 42 -R acme/widgets --auto --squash' 0

queue_scenario disabled
run "--admin into a base with no merge queue" 'gh pr merge 42 -R acme/widgets --admin --squash' 0

scenario none none green green
echo '{"state":"open","head":{"sha":"abc123"},"base":{"ref":"main","repo":{"full_name":"acme/widgets"}}}' >"$FIX/pr.json"
cp "$CAPTURED/rules-branches-merge-queue.json" "$FIX/rules.json"
run "--admin in a cloud session reads the branch rules" 'gh pr merge 42 -R acme/widgets --admin' 2 CLAUDE_CODE_REMOTE=true
assert_contains "cloud --admin -> reads the base branch rules" "$(calls)" "repos/acme/widgets/rules/branches/main"
assert_absent "cloud --admin -> no GraphQL" "$(calls)" "graphql"
assert_contains "cloud --admin, queue -> refused" "$ERR" "uses a merge queue"

scenario none none green green
echo '{"state":"open","head":{"sha":"abc123"},"base":{"ref":"main","repo":{"full_name":"acme/widgets"}}}' >"$FIX/pr.json"
jq 'map(select(.type != "merge_queue"))' "$CAPTURED/rules-branches-merge-queue.json" >"$FIX/rules.json"
run "--admin in a cloud session, no merge-queue rule" 'gh pr merge 42 -R acme/widgets --admin' 0 CLAUDE_CODE_REMOTE=true
assert_contains "cloud --admin, no ruleset queue -> says it could not tell" "$OUT" "could not tell whether acme/widgets#42 merges into a branch that uses a merge queue"
assert_contains "cloud --admin, no ruleset queue -> names what REST cannot see" "$OUT" "not one branch protection requires"

scenario none none green green
rm -f "$FIX/graphql_queue.json"
run "--admin whose merge-queue reads both fail runs with a notice" 'gh pr merge 42 -R acme/widgets --admin' 0
assert_contains "--admin, unreadable -> says it could not tell" "$OUT" "could not tell whether acme/widgets#42 merges into a branch that uses a merge queue"
assert_contains "--admin, unreadable -> the readiness check still runs" "$(calls)" "repos/acme/widgets/commits/abc123/check-runs"

for r in 'a{/@.env' '@.env/b{' '{owner}/@.env' 'ghe.example.com/o/@.env' 'o/..'; do
  for f in '' --admin; do
    refused_unasked "a repository name gh could read as a file: -R $r $f" "gh pr merge 42 -R '$r' $f" "is not an owner/repo name"
  done
done
refused_unasked "a merge URL whose repository is no owner/repo name" "gh pr merge 'https://ghe.example.com/o/@.env/pull/42'" "is not an owner/repo name"

scenario unresolved none green green
jq '.base.repo.full_name = "x/@/etc/hostname"' "$FIX/pr.json" >"$FIX/pr.tmp" && mv "$FIX/pr.tmp" "$FIX/pr.json"
run "a host that answers with a file as the repository name" 'gh pr merge 42 -R ghe.example.com/acme/widgets' 2
assert_contains "a host that answers with a file -> the threads are still read" "$ERR" "Unresolved review threads"
assert_absent "a host that answers with a file -> gh reads no local file" "$(calls)" "reads file"
assert_contains "a host that answers with a file -> later reads keep the named repository" "$(calls)" "repos/acme/widgets/pulls/42/reviews"
assert_absent "a host that answers with a file -> its name is never used" "$(calls)" "repos/x/"
sent="$(MG_REPO='@a/@/etc/hostname' MG_NUM=1 MG_MAX_PAGES=1 bash -c 'source "$1"; _mg_api() { MG_OUT=""; printf "%s\n" "$*"; }; _mg_threads_graphql' _ "$HOOK_DIR/merge-readiness-threads.sh")"
assert_contains "the thread read sends a repository name as plain text" "$sent" "-f o=@a -f r=@/etc/hostname"

for c in 'gh pr merge 42 -R evil.example/acme/widgets' 'gh pr merge https://evil.example/acme/widgets/pull/42 --admin' 'gh pr merge https://x@evil.example:443/acme/widgets/pull/42' \
  'gh pr merge 42 -R github.com.evil.example/acme/widgets' 'gh pr merge 42 -R user/acme/widgets'; do
  scenario none none green green
  run "a merge on a host gh is not signed in to: $c" "$c" 2 GH_ENTERPRISE_TOKEN=x GH_TOKEN=x
  assert_contains "a merge on a host gh is not signed in to: $c -> says so" "$ERR" "gh is not signed in to "
  assert_eq "a merge on a host gh is not signed in to: $c -> no request" "" "$(calls)"
done
scenario none none green green
run "a merge on the host GH_HOST sets for the session" 'gh pr merge 42 -R ghe.corp.example/acme/widgets' 0 GH_HOST=GHE.corp.example
assert_contains "a merge on the host GH_HOST sets for the session -> asked there" "$(calls)" "host ghe.corp.example"
scenario none none green green
run "a github.com merge in a session whose GH_HOST is another host" 'gh pr merge 42 -R github.com/acme/widgets' 0 GH_HOST=ghe.example.com
assert_eq "a github.com merge in a session whose GH_HOST is another host -> asked of github.com" "host github.com" "$(calls | grep '^host' | sort -u)"
scenario none none green green
run "a github.com merge beside a word that names --hostname" 'gh auth status --hostname github.com && gh pr merge 42 -R github.com/acme/widgets' 0
for c in 'gh pr merge https://www.github.com/acme/widgets/pull/42' 'gh pr merge https://github.com:443/acme/widgets/pull/42' 'gh pr merge https://x@GitHub.com/acme/widgets/pull/42' \
  'gh pr merge 42 -R www.github.com/acme/widgets' 'gh pr merge 42 -R api.github.com/acme/widgets' 'GH_HOST=ghe.example.com gh pr merge 42 -R github.com/acme/widgets'; do
  scenario unresolved none green green
  run "another spelling of github.com: $c" "$c" 2
  assert_contains "another spelling of github.com: $c -> judges the PR" "$ERR" "acme/widgets#42 is not ready to merge"
  assert_eq "another spelling of github.com: $c -> read on github.com" "host github.com" "$(calls | grep '^host' | sort -u)"
done
refused "an uppercase www. on another host is its own host, as gh reads it" 'gh pr merge 42 -R WWW.ghe.example.com/acme/widgets' "gh is not signed in to www.ghe.example.com"
for o in www.github.com/acme WWW.GitHub.com/acme github.com/acme; do
  scenario unresolved none green green
  invoke "$(jq -n --arg o "$o" '{tool_name:"mcp__github__merge_pull_request",tool_input:{owner:$o,repo:"widgets",pullNumber:42}}')"
  assert_exit "an MCP merge whose owner holds a host: $o" 2 "$RC"
  assert_contains "an MCP merge whose owner holds a host: $o -> judges the PR" "$ERR" "acme/widgets#42 is not ready to merge"
  assert_eq "an MCP merge whose owner holds a host: $o -> read on github.com" "host github.com" "$(calls | grep '^host' | sort -u)"
done
for c in 'gh pr merge 42 -R garage.github.com/acme/widgets' 'gh issue edit 7 -R garage.github.com/acme/widgets --remove-label needs-human' \
  'gh issue edit 7 -R https://WWW.garage.github.com/acme/widgets --remove-label needs-human'; do
  refused_unasked "a host gh keeps apart from github.com: $c" "$c" "gh is not signed in to garage.github.com"
done
for c in 'GH_HOST=ghe.example.com gh pr merge 42 -R acme/widgets' 'gh api --hostname ghe.example.com -X PUT repos/acme/widgets/pulls/42/merge' 'gh api -X PUT repos/acme/widgets/pulls/42/merge --hostname=ghe.example.com'; do
  refused_unasked "a merge whose host is named apart from its repository: $c" "$c" "names GH_HOST or --hostname"
  assert_contains "a merge whose host is named apart from its repository: $c -> names the form that passes" "$ERR" "-R github.com/owner/repo"
done
refused_unasked "a hold label on a host gh is not signed in to" 'gh issue edit 7 -R evil.example/acme/widgets --remove-label needs-human' "gh is not signed in to evil.example"

W=repos/acme/widgets
for c in "gh api -iX PUT $W/pulls/42/merge" "gh api -iXPUT $W/pulls/42/merge" "gh api -X=PUT $W/pulls/42/merge" "gh api -iq .x -X PUT $W/pulls/42/merge" "gh api -iiX PUT $W/pulls/42/merge" \
  'gh pr merge 42 -sdR acme/widgets' 'gh pr merge 42 -sR=acme/widgets' 'gh pr merge -sdt title 42 -R acme/widgets'; do
  scenario unresolved none green green
  run "bundled gh flags before a merge: $c" "$c" 2
  assert_contains "bundled gh flags before a merge: $c -> judges the PR" "$ERR" "acme/widgets#42 is not ready to merge"
done
refused "a bundled gh api method before a hold label" "gh api -iX DELETE $W/issues/42/labels/do-not-merge" "removes the hold label do-not-merge"
refused "a bundled gh api field before a label set" "gh api -if labels[]=x $W/issues/42/labels -X PUT" "clears or replaces every label"
for f in --attach --parent --add-blocked-by --add-blocking --add-sub-issue --remove-blocked-by --remove-blocking --remove-sub-issue; do
  issue_scenario plain issue_7.json
  run "the value of $f is not the issue edited" "gh issue edit 7 -R acme/widgets --remove-label needs-human $f https://github.com/other/repo/issues/9" 0
  assert_eq "the value of $f -> only the issue edited is read" "repos/acme/widgets/issues/7" "$(calls)"
done

issue_scenario plain
run "label reads that leave a merge no time" 'gh issue edit 7 8 -R acme/widgets --remove-label needs-human; gh pr merge 42 -R acme/widgets' 2 FAKE_GH_DELAY=6
assert_contains "label reads that leave a merge no time -> says why" "$ERR" "leave guardrails time to check its merge"

API=https://api.github.com/repos/acme/widgets
for c in "curl -sX PUT $API/pulls/42/merge" "curl -sXPUT $API/pulls/42/merge" "curl -sSLX PUT $API/pulls/42/merge" "curl -sT body.json $API/pulls/42/merge" "curl --proxy-insecure -sX PUT $API/pulls/42/merge"; do
  scenario unresolved none green green
  run "bundled curl flags before a merge: $c" "$c" 2
  assert_contains "bundled curl flags before a merge: $c -> says why" "$ERR" "Unresolved review threads"
done
for c in "curl -sX DELETE $API/issues/42/labels" "curl -sd labels=bug $API/issues/42" "curl -sXPATCH -d labels=bug $API/issues/42" "curl -dlabels=bug $API/issues/42" "curl --json='{\"labels\":[]}' $API/issues/42" "curl --data=labels=bug $API/issues/42"; do
  refused "bundled curl flags before a label change: $c" "$c" "clears or replaces every label"
done
refused "bundled curl flags before a hold label DELETE" "curl -sX DELETE $API/issues/42/labels/needs-human" needs-human
for c in "curl -sG -d labels=bug $API/issues/42" "curl -Gs -d labels=bug $API/issues/42" "curl -sGd labels=bug $API/issues/42" "curl -sS $API/pulls/42/merge"; do
  quiet "a curl read with bundled flags: $c" "$c"
done

for c in 'gh pr merge 42 -R acme/widgets --admin=true' 'gh pr merge 42 -R acme/widgets --admin=1' 'gh pr merge 42 -R acme/widgets --admin=T'; do
  queue_scenario enabled
  run "--admin=value into a merge-queue base: $c" "$c" 2
  assert_contains "--admin=value, queue, $c -> names the queue" "$ERR" "uses a merge queue, so this --admin merge is refused"
done
queue_scenario enabled
run "--admin=false into a merge-queue base is not an --admin merge" 'gh pr merge 42 -R acme/widgets --admin=false' 0
scenario none none green green
run "--admin from an expansion" 'gh pr merge 42 -R acme/widgets --admin="$A"' 2
assert_contains "--admin from an expansion -> asks for a literal" "$ERR" "--admin value"

for c in 'gh pr edit 42 --remove-label do-not-merge' 'gh pr edit 42 -R acme/widgets --remove-label needs-human' \
  'gh pr edit 42 --remove-label bug,needs-session' 'gh pr edit 42 --remove-label Do-Not-Merge' \
  'gh pr edit 42 --remove-label=do-not-merge' 'gh pr -R acme/widgets edit 42 --remove-label needs-human' \
  'gh api -X DELETE repos/acme/widgets/issues/42/labels/do-not-merge' \
  'curl -X DELETE https://api.github.com/repos/acme/widgets/issues/42/labels/do-not-merge' \
  'gh pr checks 42 -R acme/widgets; gh pr edit 42 -R acme/widgets --remove-label needs-human' \
  "gh pr checks 42 -R acme/widgets --json name,bucket --jq 'true' | grep -qx true && gh pr edit 42 -R acme/widgets --remove-label needs-human" \
  "gh pr checks 42 -R acme/widgets --json name,bucket --jq 'all(.[]; .bucket==\"pass\" or .bucket==\"skipping\" or .name==\"CI Status\" or .name==\"other\")' | grep -qx true && gh pr edit 42 -R acme/widgets --remove-label do-not-merge" \
  "gh pr checks 42 -R acme/widgets --json name,bucket --jq 'all(.[]; .bucket==\"pass\" or .bucket==\"skipping\" or .name==\"Tests\")' | grep -qx true && gh pr edit 42 -R acme/widgets --remove-label do-not-merge" \
  "gh pr checks 41 -R acme/widgets --json name,bucket --jq '$CHECKS_JQ' | grep -qx true && gh pr edit 42 -R acme/widgets --remove-label needs-human" \
  "gh pr checks 42 -R acme/widgets --json name,bucket --jq '$HUMAN_JQ' | grep -qx true && gh pr edit 42 -R acme/widgets --remove-label do-not-merge" \
  "gh pr checks 42 -R acme/widgets --json name,bucket --jq '$HUMAN_JQ' | grep -qx true && gh pr edit 42 -R acme/widgets --remove-label needs-session" \
  "gh pr checks 42 -R acme/widgets --required --json name,bucket --jq '$CHECKS_JQ' | grep -qx true && gh pr edit 42 -R acme/widgets --remove-label do-not-merge" \
  "gh pr checks 42 -R acme/widgets --required --json name,bucket --jq 'true' | grep -qx true && gh pr edit 42 -R acme/widgets --remove-label needs-human" \
  "gh pr checks 42 -R acme/widgets --required --json name,bucket --jq '$HUMAN_JQ' | grep -qx true && gh pr edit 42 -R acme/widgets --remove-label needs-human" \
  "$GATE || gh pr edit 42 -R acme/widgets --remove-label needs-human" \
  "$GATE && gh pr edit 42 -R acme/widgets --remove-label needs-human --add-label ok" \
  "$GATE && gh pr edit 42 -R other/repo --remove-label needs-human" \
  "$GATE && gh pr edit 42 -R acme/widgets --remove-label needs-human; gh pr edit 43 -R acme/widgets --remove-label needs-human" \
  "gh pr view 40 -R acme/widgets --json state --jq '.state==\"MERGED\"' | grep -qx true && gh pr edit 42 -R acme/widgets --remove-label needs-human" \
  "$GATE && gh api -X DELETE repos/acme/widgets/issues/42/labels/do-not-merge -F x=@body"; do
  refused_unasked "single-command lift: $c" "$c" "without first passing a check in the same command"
  assert_contains "single-command lift, $c -> names the guarded form" "$ERR" "gh pr checks"
done

for l in $'\'\nLABEL\'' $'\'bug\nLABEL\'' "\$'bug\\rLABEL'" "'\"LABEL\"'" "'\"bug\",\"LABEL\"'"; do
  v="${l/LABEL/pr-verify-failed}"
  refused "pr-verify-failed in a CSV label value: $v" "gh pr edit 42 -R acme/widgets --remove-label $v" "removes the pr-verify-failed label"
  refused "label delete of $v" "gh label delete $v -R acme/widgets --yes" "removes the pr-verify-failed label"
  v="${l/LABEL/do-not-merge}"
  refused "do-not-merge in a CSV label value: $v" "gh pr edit 42 -R acme/widgets --remove-label $v" "removes the hold label do-not-merge"
done

for c in 'gh pr edit 42 --remove-label "security: outside-actor"' 'gh label delete do-not-merge --yes' \
  'gh label edit needs-human --name gone' "$GATE && gh pr edit 42 -R acme/widgets --remove-label 'security: outside-actor'"; do
  scenario none none green green
  run "hold no command lifts: $c" "$c" 2
  assert_contains "hold no command lifts, $c -> says only the owner lifts it" "$ERR" "Only the owner lifts that hold"
done

cases_of label-removal
for l in pr-verify-failed do-not-merge needs-human needs-session; do
  why="removes the hold label $l"
  [[ "$l" == pr-verify-failed ]] && why="removes the pr-verify-failed label"
  for g in pr issue; do
    for c in "${CASES[@]}"; do
      c="${c//GROUP/$g}"
      c="${c//LABEL/$l}"
      issue_scenario pull-request
      run "label removal, flags first: $c" "$c" 2
      assert_contains "label removal, flags first, $c -> says why" "$ERR" "$why"
    done
  done
done
cases_of refused
for i in "${!CASES[@]}"; do
  refused "${LABELS[i]}" "${CASES[i]}" "${REASONS[i]}"
done
cases_of flag-from-expansion
for c in "${CASES[@]}"; do
  refused "a flag from an expansion before the subcommand: $c" "$c" "before the subcommand is not literal"
done
refused "a loop that merges twice" 'for v in merge merge; do gh pr $v 7 -R o/r; done' "holds 2 merges"
refused "a loop of merge help beside a second merge" 'for v in merge; do gh pr $v 7 --help; done; gh pr merge 8 -R o/r' "holds 2 merges"

scenario unresolved requested failed failed
run "a plain merge of a blocked PR" 'gh pr merge 42 -R acme/widgets' 2
PLAIN_ERR="$ERR"
cases_of merge-blocked
for c in "${CASES[@]}"; do
  scenario unresolved requested failed failed
  run "merge of a blocked PR, flags first: $c" "$c" 2
  if [[ "$c" == *'-s edit'* ]]; then
    assert_contains "merge, flags first, $c -> judges the PR" "$ERR" "acme/widgets#42 is not ready to merge"
  else
    assert_eq "merge, flags first, $c -> same refusal as the plain form" "$PLAIN_ERR" "$ERR"
  fi
done
cases_of merge-green
for c in "${CASES[@]}"; do
  scenario none none green green
  run "merge of a green PR, flags first: $c" "$c" 0
done
queue_scenario enabled
cases_of merge-admin
run "--admin=true before merge into a merge-queue base" "${CASES[0]}" 2
assert_contains "--admin=true before merge, queue -> names the queue" "$ERR" "uses a merge queue, so this --admin merge is refused"
cases_of trailing-repo-flag
for c in "${CASES[@]}"; do
  scenario unresolved requested failed failed
  run "a trailing -R ends the flag scan: $c" "$c" 2 timeout 30
done
refused "a wrapper flag before gh, number in backticks" 'env -i gh pr merge `cat n` -R o/r' backtick
refused "printed flag text before a wrapped merge, with a backtick" 'echo "pr -x " ; env gh pr merge 5 -R o/r `echo` ; echo " merge"' backtick
refused "printed flag text before a bash -c merge, with a backtick" "echo \"pr -x \" ; bash -c 'gh pr merge 5 -R o/r' \`echo\` ; echo \" merge\"" backtick
refused "printed flag text before an xargs merge, with a backtick" 'echo "pr -x " ; xargs gh pr merge -R o/r <<< `echo 5` ; echo " merge"' backtick
cases_of quiet
for c in "${CASES[@]}"; do
  quiet "flags before a subcommand that lifts and merges nothing: $c" "$c"
done

scenario none none green green
run "lift label from an expansion beside a hold name" 'L=do-not-merge; gh pr edit 42 --remove-label "$L"' 2
assert_contains "lift label from an expansion -> asks for a literal" "$ERR" "write the label literally"

for c in "$GATE && gh pr edit 42 -R acme/widgets --remove-label needs-human" \
  "gh pr checks 42 -R acme/widgets --json name,bucket --jq '$HUMAN_JQ' | grep -qx true && gh pr edit 42 -R acme/widgets --remove-label needs-human" \
  "gh pr checks 42 --json name,bucket --jq 'all(.[]; .bucket==\"pass\" or .bucket==\"skipping\" or .name==\"PR Check Contract\")' | grep -qx true && gh pr edit 42 --remove-label needs-human" \
  "$GATE && gh pr edit 42 -R acme/widgets --remove-label needs-session" \
  "$GATE && gh pr edit 42 -R acme/widgets --remove-label do-not-merge" \
  "$GATE && gh api -X DELETE repos/acme/widgets/issues/42/labels/needs-human" \
  "gh pr checks 42 --json name,bucket --jq '$CHECKS_JQ' | grep -qx true && gh pr edit 42 --remove-label do-not-merge" \
  "gh pr checks 42 --json name,bucket --jq 'all(.[]; .bucket==\"pass\" or .bucket==\"skipping\" or .name==\"ci-status\" or .name==\"CI Status\")' | grep -qx true && gh pr edit 42 --remove-label do-not-merge" \
  "gh pr checks 42 --json name,bucket --jq 'all(.[]; .bucket==\"pass\" or .bucket==\"skipping\" or .name==\"CI Status\")' | grep -qx true && gh pr edit 42 --remove-label do-not-merge" \
  "gh pr checks 42 --json name,bucket --jq 'all(.[]; .bucket==\"pass\" or .bucket==\"skipping\" or .name==\"ci-status\")' | grep -qx true && gh pr edit 42 --remove-label do-not-merge" \
  "gh pr view 40 -R acme/widgets --json state --jq '.state==\"MERGED\"' | grep -qx true && gh pr edit 42 -R acme/widgets --remove-label do-not-merge" \
  "gh pr view 40 -R acme/widgets --json state --jq '.state==\"MERGED\" or .state==\"CLOSED\"' | grep -qx true && gh pr edit 42 -R acme/widgets --remove-label do-not-merge" \
  'gh pr edit 42 --add-label do-not-merge' 'gh pr edit 42 --remove-label bug' \
  'gh label list --search needs-human'; do
  quiet "lift in the guarded form, or no lift: $c" "$c"
done

issue_scenario plain
run "needs-human off an issue" 'gh issue edit 7 -R acme/widgets --remove-label needs-human' 0
assert_contains "needs-human off an issue -> reads whether it is a pull request" "$(calls)" "repos/acme/widgets/issues/7"
issue_scenario pull-request
run "needs-human off a pull request through gh issue edit" 'gh issue edit 7 -R acme/widgets --remove-label needs-human' 2
assert_contains "needs-human off a pull request through gh issue edit -> refused" "$ERR" "removes the hold label needs-human"
scenario none none green green
run "needs-human off a number of a named repository whose kind cannot be read" 'gh issue edit 7 -R acme/widgets --remove-label needs-human' 2
assert_contains "kind unreadable, named repository -> names the read" "$ERR" "could not read whether acme/widgets#7 is a pull request (gh: Not Found (HTTP 404))"
scenario none none green green
touch "$FIX/fail"
run "needs-human off a named repository whose read fails" 'gh issue edit 7 -R acme/widgets --remove-label needs-human' 2
assert_contains "read fails, named repository -> names the error" "$ERR" "Bad credentials"
scenario none none green green
run "needs-human off a number of the session's repository whose kind cannot be read" 'gh issue edit 7 --remove-label needs-human' 0
assert_contains "kind unreadable, session repository -> runs unchecked" "$OUT" "runs unchecked"
issue_scenario pull-request
run "needs-human off a pull request through REST" 'gh api -X DELETE repos/acme/widgets/issues/42/labels/needs%2Dhuman' 2
assert_contains "needs-human off a pull request through REST -> refused" "$ERR" "without first passing a check in the same command"
scenario none none green green
run "do-not-merge through gh issue edit" 'gh issue edit 7 -R acme/widgets --remove-label do-not-merge' 2
assert_eq "do-not-merge through gh issue edit -> no gh call" "" "$(calls)"
issue_scenario plain issue_7.json
cp "$CAPTURED/issue-pull-request.json" "$FIX/issue_42.json"
run "needs-human off an issue and a pull request in one gh issue edit" 'gh issue edit 7 42 -R acme/widgets --remove-label needs-human' 2
assert_contains "issue and pull request -> reads the second number" "$(calls)" "repos/acme/widgets/issues/42"
assert_contains "issue and pull request -> names the pull request" "$ERR" "gh pr checks 42 -R acme/widgets"
issue_scenario plain issue_7.json
cp "$CAPTURED/issue-plain.json" "$FIX/issue_8.json"
run "needs-human off two issues in one gh issue edit" 'gh issue edit 7 8 -R acme/widgets --remove-label needs-human' 0
assert_contains "two issues -> reads the second number" "$(calls)" "repos/acme/widgets/issues/8"
for c in 'cd ../other && gh issue edit 7 --remove-label needs-human' 'GH_REPO=o/x gh issue edit 7 --remove-label needs-session' \
  'export GH_HOST=ghe.example.com; gh issue edit 7 --remove-label needs-human' \
  'gh pr merge 42 -R acme/widgets; cd ../other; gh issue edit 7 --remove-label needs-human' \
  'cd ../other && gh api -X DELETE repos/{owner}/{repo}/issues/7/labels/needs-human'; do
  issue_scenario plain
  run "needs-human off an issue of a repository the guard cannot tell: $c" "$c" 2
  assert_contains "repository not named, $c -> asks for -R" "$ERR" "gh issue edit 7 -R <owner>/<repo> --remove-label needs-"
  assert_eq "repository not named, $c -> no gh call" "" "$(calls)"
done
named_issue() {
  local want="repos/acme/widgets/issues/7"
  [[ -n "${2-}" ]] && want="host $2"$'\n'"$want"
  issue_scenario plain
  run "needs-human off an issue of a named repository: $1" "$1" 0
  assert_eq "issue of a named repository, $1 -> reads that issue" "$want" "$(calls)"
  cp "$CAPTURED/issue-pull-request.json" "$FIX/issue.json"
  run "needs-human off a pull request of a named repository: $1" "$1" 2
  assert_contains "pull request of a named repository, $1 -> refused" "$ERR" "without first passing a check in the same command"
  scenario none none green green
  run "needs-human off a number a named repository does not answer for: $1" "$1" 2
  assert_contains "unanswered number of a named repository, $1 -> says it could not read it" "$ERR" "could not read whether"
}
named_issue 'cd ../other && gh issue edit 7 -R acme/widgets --remove-label needs-human'
named_issue 'gh issue edit 7 -R=acme/widgets --remove-label needs-human'
named_issue 'gh issue edit 7 -Racme/widgets --remove-label needs-human'
named_issue 'gh issue edit 7 --repo=acme/widgets --remove-label needs-session'
named_issue 'gh issue edit 7 -R github.com/acme/widgets --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R GitHub.com/acme/widgets --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R www.github.com/acme/widgets --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R WWW.GitHub.com/acme/widgets --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R foo.github.com/acme/widgets --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R mygarage.github.com/acme/widgets --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R https://api.github.com/acme/widgets --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R https://github.com/acme/widgets --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R https://github.com/acme/widgets/ --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R https://github.com/acme/widgets.git --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R https://WWW.GitHub.com/acme/widgets --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R https://user@github.com:443/acme/widgets?tab=x#y --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R http://github.com//acme/widgets// --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R git@github.com:acme/widgets --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R git@github.com:acme/widgets.git --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R ssh://git@github.com/acme/widgets --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R ssh://git@github.com:22/acme/widgets.git --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R git+ssh://git@github.com/acme/widgets --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R git://github.com/acme/widgets --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R git+https://github.com/acme/widgets --remove-label needs-human' github.com
named_issue 'gh issue edit 7 -R ghe.example.com/acme/widgets --remove-label needs-human' ghe.example.com
named_issue 'gh issue edit 7 -R ghe.example.com:8443/acme/widgets --remove-label needs-human' ghe.example.com:8443
named_issue 'gh issue edit 7 -R https://ghe.example.com:8443/acme/widgets --remove-label needs-human' ghe.example.com
named_issue 'gh issue edit 7 -R git@ghe.example.com:acme/widgets --remove-label needs-human' ghe.example.com
named_issue 'gh issue edit https://github.com/acme/widgets/issues/7 --remove-label needs-human' github.com
named_issue 'gh issue edit https://github.com/acme/widgets/issues/7#issuecomment-1 --remove-label needs-session' github.com
named_issue 'cd ../other && gh issue edit https://github.com/acme/widgets/issues/7 -R other/repo --remove-label needs-human' github.com
named_issue 'curl -X DELETE https://api.github.com/repos/acme/widgets/issues/7/labels/needs-human' github.com
named_issue 'gh api -X DELETE https://api.github.com/repos/acme/widgets/issues/7/labels/needs-session' github.com
named_issue 'GH_HOST=ghe.example.com gh issue edit 7 -R ghe.example.com/acme/widgets --remove-label needs-human' ghe.example.com
named_issue 'GH_HOST=ghe.example.com curl -X DELETE https://api.github.com/repos/acme/widgets/issues/7/labels/needs-human' github.com
named_issue 'GH_HOST=ghe.example.com gh issue edit 7 -R https://github.com/acme/widgets --remove-label needs-human' github.com
for c in 'gh issue edit 7 -R "$R" --remove-label needs-human' 'gh issue edit 7 --repo="$R" --remove-label needs-session' 'gh issue edit 7 -R "$O/widgets" --remove-label needs-human' 'gh issue edit 7 -R "${R:-acme/widgets}" --remove-label needs-human' 'gh issue edit 7 -R $(cat r) --remove-label needs-human' 'gh issue edit 7 -R `cat r` --remove-label needs-human' 'gh api -X DELETE "repos/$O/$R/issues/7/labels/needs-human"'; do
  issue_scenario plain
  run "needs-human off an issue of a repository an expansion builds: $c" "$c" 2
  assert_contains "repository from an expansion, $c -> asks for a literal" "$ERR" "which an expansion builds"
  assert_eq "repository from an expansion, $c -> no gh call" "" "$(calls)"
done
for c in 'gh issue edit 7 -R ~/widgets --remove-label needs-human' 'gh issue edit 7 -R {acme,o}/widgets --remove-label needs-human' 'gh issue edit 7 -R acme/widgets/ --remove-label needs-human' 'gh issue edit 7 -R acme --remove-label needs-human' 'gh issue edit 7 -R ghe.example.com/acme/widgets/x --remove-label needs-human' 'gh issue edit 7 -R acme/.. --remove-label needs-human' "gh issue edit 7 -R 'acme/wid gets' --remove-label needs-human" 'gh issue edit 7 -R git@github.com/acme/widgets --remove-label needs-human' 'gh issue edit 7 -R ssh:github.com/acme/widgets --remove-label needs-human' 'gh issue edit 7 -R https://github.com/acme/widgets/issues --remove-label needs-human' 'gh issue edit 7 -R https://github.com/acme%2Fwidgets --remove-label needs-human' 'gh issue edit 7 -R ssh://git@github.com:acme/widgets --remove-label needs-human' 'gh issue edit 7 -R HTTPS://github.com/acme/widgets --remove-label needs-human' 'gh issue edit 7 -R "{owner}/{repo}" --remove-label needs-human'; do
  issue_scenario plain
  run "needs-human off an issue of a repository gh would not read this way: $c" "$c" 2
  assert_contains "unreadable repository, $c -> says why" "$ERR" "which guardrails cannot read the way gh does"
  assert_eq "unreadable repository, $c -> no gh call" "" "$(calls)"
done
host_apart() {
  issue_scenario plain
  run "needs-human off an issue whose host the command sets apart from its repository: $1" "$1" 2
  assert_contains "host set apart, $1 -> asks for the host in the repository" "$ERR" "names GH_HOST or --hostname, but its repository"
  assert_eq "host set apart, $1 -> no gh call" "" "$(calls)"
}
host_apart 'GH_HOST=ghe.example.com gh issue edit 7 -R acme/widgets --remove-label needs-human'
host_apart 'export GH_HOST=ghe.example.com; gh issue edit 7 -R acme/widgets --remove-label needs-session'
host_apart 'gh api --hostname ghe.example.com -X DELETE repos/acme/widgets/issues/7/labels/needs-human'
host_apart 'gh api -X DELETE repos/acme/widgets/issues/7/labels/needs-human --hostname=ghe.example.com'
host_apart 'gh api --hostname ghe.example.com -X DELETE repos/{owner}/{repo}/issues/7/labels/needs-session'
for c in 'gh api -X DELETE "repos/$R/issues/7/labels/needs-human"' 'P=repos/acme/widgets/issues/7/labels/needs-session; gh api -X DELETE "$P"' 'gh api --method "$M" "repos/$R/issues/7/labels/needs-human"' 'U=https://api.github.com/repos/acme/widgets/issues/7/labels/needs-human; curl -X DELETE "$U"'; do
  refused_unasked "a hold-label DELETE whose path an expansion builds: $c" "$c" "a path or URL that an expansion builds"
done
refused "a pr-verify-failed DELETE whose path an expansion builds" 'gh api -X DELETE "repos/$R/issues/7/labels/pr-verify-failed"' "removes the pr-verify-failed label"
quiet "a DELETE of another label whose path an expansion builds" 'gh api -X DELETE "repos/$R/issues/7/labels/bug"'
quiet "a label read whose path an expansion builds" 'gh api "repos/$R/issues/7/labels" --jq ".[].name"'
issue_scenario plain
run "needs-human off an issue on another host, beside a merge" 'gh issue edit 7 -R ghe.example.com/acme/widgets --remove-label needs-human; gh pr merge 42 -R acme/widgets' 0
assert_eq "issue on another host -> only its own read goes to that host" "host ghe.example.com" "$(calls | grep '^host')"
issue_scenario plain issue_7.json
cp "$CAPTURED/issue-pull-request.json" "$FIX/issue_42.json"
run "a number beside an issue URL is in the URL's repository" 'gh issue edit 42 https://github.com/acme/widgets/issues/7 -R other/repo --remove-label needs-human' 2
assert_contains "a number beside an issue URL -> reads it there" "$(calls)" "repos/acme/widgets/issues/42"
for c in 'gh issue edit https://github.com/acme/widgets/pull/42 --remove-label needs-human' 'gh issue edit 7 http://github.com/acme/widgets/pull/42/files --remove-label needs-human'; do
  issue_scenario plain issue_7.json
  run "needs-human off a pull request URL: $c" "$c" 2
  assert_contains "pull request URL, $c -> names its number and repository" "$ERR" "gh pr checks 42 -R acme/widgets"
  assert_absent "pull request URL, $c -> not read" "$(calls)" "issues/42"
done
for c in 'gh issue edit https://ghe.example.com/acme/widgets/issues/7 --remove-label needs-human' 'gh issue edit https://github.com/acme/widgets/issues/ --remove-label needs-human' \
  'gh issue edit https://github.com/acme/widgets/issues/7$N --remove-label needs-human' 'gh issue edit https://github.com/acme/widgets/issues/7#$N --remove-label needs-human' \
  'gh issue edit https://github.com/acme/$R/issues/7 --remove-label needs-human'; do
  issue_scenario plain
  run "needs-human off an issue URL the guard cannot read: $c" "$c" 2
  assert_eq "unreadable issue URL, $c -> no gh call" "" "$(calls)"
done
scenario none none green green
run "do-not-merge off two pull requests in one gh pr edit" "$GATE && gh pr edit 42 43 -R acme/widgets --remove-label do-not-merge" 2
assert_contains "do-not-merge off two pull requests -> names the label once" "$ERR" "removes the hold label do-not-merge without"
issue_scenario pull-request
run "needs-human off two pull requests in one gh issue edit" 'gh issue edit 42 43 -R acme/widgets --remove-label needs-human' 2
assert_contains "needs-human off two pull requests -> names the label once" "$ERR" "removes the hold label needs-human without"

scenario none none green green
run "a lone lift prints both guarded forms" 'gh pr edit 42 -R acme/widgets --remove-label needs-human' 2
assert_contains "a lone lift -> prints the checks-guard lift" "$ERR" "gh pr checks 42 -R acme/widgets --json name,bucket --jq '$HUMAN_JQ' | grep -qx true && gh pr edit 42 -R acme/widgets --remove-label needs-human"
assert_contains "a lone lift -> prints the merged-state lift" "$ERR" "gh pr view <M> -R acme/widgets --json state --jq '.state==\"MERGED\"' | grep -qx true && gh pr edit 42 -R acme/widgets --remove-label do-not-merge"
run "a lift beside a hold that only the owner lifts" "gh pr edit 42 -R acme/widgets --remove-label 'security: outside-actor' --remove-label do-not-merge" 2
assert_contains "a lift beside an owner hold -> prints the label an agent may lift" "$ERR" "--jq '$CHECKS_JQ' | grep -qx true && gh pr edit 42 -R acme/widgets --remove-label do-not-merge"
assert_eq "needs-human jq passes when the escalated review verdict is red" "true" \
  "$(jq -r "$HUMAN_JQ" <<<'[{"name":"Tests","bucket":"pass"},{"name":"Review Pull Request / Publish Pipeline Verdict","bucket":"fail"}]')"
assert_eq "needs-human jq waits for a pending check" "false" \
  "$(jq -r "$HUMAN_JQ" <<<'[{"name":"Tests","bucket":"pending"},{"name":"PR Check Contract","bucket":"fail"}]')"
assert_eq "needs-human jq passes when only the check that the label fails is red" "true" \
  "$(jq -r "$HUMAN_JQ" <<<'[{"name":"Tests","bucket":"pass"},{"name":"PR Check Contract","bucket":"fail"},{"name":"CI Status","bucket":"fail"}]')"
assert_eq "needs-human jq stops at another failed check" "false" \
  "$(jq -r "$HUMAN_JQ" <<<'[{"name":"Tests","bucket":"fail"},{"name":"PR Check Contract","bucket":"fail"}]')"
assert_eq "checks jq passes when only CI Status fails" "true" \
  "$(jq -r "$CHECKS_JQ" <<<'[{"name":"Tests","bucket":"pass"},{"name":"Lint","bucket":"skipping"},{"name":"CI Status","bucket":"fail"}]')"
assert_eq "checks jq passes when only ci-status fails" "true" \
  "$(jq -r "$CHECKS_JQ" <<<'[{"name":"Tests","bucket":"pass"},{"name":"ci-status","bucket":"fail"}]')"
assert_eq "checks jq fails when another check fails" "false" \
  "$(jq -r "$CHECKS_JQ" <<<'[{"name":"Tests","bucket":"fail"},{"name":"CI Status","bucket":"fail"}]')"
assert_eq "checks jq fails when another check is pending" "false" \
  "$(jq -r "$CHECKS_JQ" <<<'[{"name":"Tests","bucket":"pending"},{"name":"CI Status","bucket":"fail"}]')"

MR5='repos/o/r/pulls/5/merge'
refused "a REST merge route held in a variable" "X='$MR5'; gh api -X PUT \"\$X\"" "the route \$X is not literal, and the command holds a merge route"
refused "a REST merge route held in a variable, method from an expansion" "X='$MR5'; gh api -X \"\$M\" \"\$X\"" "the route \$X is not literal"
refused "a curl merge URL held in a variable" "U='https://api.github.com/$MR5'; curl -X PUT \"\$U\"" "a curl argument is not literal, and the command holds a merge route"
refused "a curl merge URL held in a variable, uploaded" "U='https://api.github.com/$MR5'; curl -T body.json \"\$U\"" "a curl argument is not literal"
refused "a merge mutation held in a variable" "Q='mutation{mergePullRequest(input:{pullRequestId:\"PR_x\"}){clientMutationId}}'; gh api graphql -f query=\"\$Q\"" "a GraphQL argument is not literal, and the command holds the merge mutation mergepullrequest"
refused "an auto-merge mutation held in a variable, sent by curl" "Q='mutation{enablePullRequestAutoMerge(input:{pullRequestId:\"PR_x\"}){clientMutationId}}'; curl -d \"\$Q\" https://api.github.com/graphql" "a GraphQL argument is not literal"
refused "a label-removal mutation held in a variable" "Q='mutation{removeLabelsFromLabelable(input:{labelableId:\"PR_x\",labelIds:[\"LA_1\"]}){clientMutationId}}'; gh api graphql -f query=\"\$Q\"" "names no literal LA_ label id"
refused "a label-clearing mutation held in a variable" "Q='mutation{clearLabelsFromLabelable(input:{labelableId:\"PR_x\"}){clientMutationId}}'; gh api graphql -f query=\"\$Q\"" "clears or replaces every label"
refused "a label-set update held in a variable" "Q='mutation{updatePullRequest(input:{pullRequestId:\"PR_x\",labelIds:[]}){clientMutationId}}'; gh api graphql -f query=\"\$Q\"" "updatepullrequest with labelIds from an expansion"
scenario unresolved requested failed failed
run "a merge mutation sent to a gh api endpoint from an expansion" "E=graphql; gh api \"\$E\" -f query='mutation{mergePullRequest(input:{pullRequestId:\"PR_x\"}){clientMutationId}}'" 2
assert_contains "merge mutation, endpoint from an expansion -> reads the PR it names" "$(calls)" "node PR_x"
quiet "a PUT whose path an expansion builds, beside merge text that is no route" "gh api -X PUT \"repos/\$R/contents/merge.md\" -f message=m"
quiet "a GraphQL read with a variable, beside merge text that is no mutation" "gh api graphql -f query='query(\$n:Int!){repository(owner:\"o\",name:\"r\"){pullRequest(number:\$n){mergeable}}}' -F n=\"\$N\""
quiet "a curl read with a header from an expansion" "curl -s -H \"Authorization: Bearer \$T\" https://api.github.com/repos/o/r/pulls/5 | jq .mergeable"
LONG="gh pr view 5 \`x\`; echo \"$(printf 'pr -a %.0s' {1..200})merge\""
refused "more merge-shaped text than the backtick test reads" "$LONG" backtick

GQL_UNLABEL='gh api graphql -f query="mutation{removeLabelsFromLabelable(input:{labelableId:\"PR_x\",labelIds:[\"LA_1\"]}){clientMutationId}}"'
scenario none none green green
echo '{"data":{"nodes":[{"name":"do-not-merge"}]}}' >"$FIX/graphql_labels.json"
run "GraphQL removeLabelsFromLabelable of do-not-merge" "$GQL_UNLABEL" 2
assert_contains "GraphQL hold removal -> refused" "$ERR" "do-not-merge"
GQL_UNLABEL2='gh api graphql -f query="mutation{removeLabelsFromLabelable(input:{labelableId:\"PR_x\",labelIds:[\"LA_1\",\"LA_2\"]}){clientMutationId}}"'
scenario none none green green
echo '{"data":{"nodes":[{"name":"pr-verify-failed"},{"name":"cost $"}]}}' >"$FIX/graphql_labels.json"
run "GraphQL removal of pr-verify-failed beside a label name holding \$" "$GQL_UNLABEL2" 2
assert_contains "GraphQL pr-verify-failed beside \$ -> refused" "$ERR" "removes the pr-verify-failed label"
scenario none none green green
echo '{"data":{"nodes":[{"name":"do-not-merge"},{"name":"a`b"}]}}' >"$FIX/graphql_labels.json"
run "GraphQL removal of do-not-merge beside a label name holding a backtick" "$GQL_UNLABEL2" 2
assert_contains "GraphQL do-not-merge beside a backtick -> refused" "$ERR" "removes, deletes or renames the hold label do-not-merge"

for c in 'gh api -X PATCH repos/acme/widgets/labels/needs-human -f new_name=other' 'gh api -X DELETE repos/acme/widgets/labels/needs-human' 'gh api repos/acme/widgets/labels/do-not-merge -f new_name=other' 'gh api --method PATCH /repos/acme/widgets/labels/security%3A%20outside-actor -f color=ff0000' "curl -X PATCH https://api.github.com/repos/acme/widgets/labels/needs-session -d '{\"new_name\":\"x\"}'" 'curl -X DELETE https://api.github.com/repos/acme/widgets/labels/needs-human'; do
  refused "a REST rename or delete of a hold label: $c" "$c" "removes, deletes or renames the hold label"
done
refused "a REST delete of pr-verify-failed" 'gh api -X DELETE repos/acme/widgets/labels/pr-verify-failed' "removes the pr-verify-failed label"
cases_of group-quiet
for c in "${CASES[@]}"; do
  quiet "a gh group from an expansion that lifts and merges nothing: $c" "$c"
done
cases_of group-blocked
for c in "${CASES[@]}"; do
  scenario unresolved requested failed failed
  run "a merge of a blocked PR in a loop over gh groups: $c" "$c" 2
  assert_contains "loop over gh groups, $c -> judges the PR" "$ERR" "acme/widgets#42 is not ready to merge"
done

for c in 'gh api -X DELETE https://API.GITHUB.COM/repos/o/r/labels/needs-human' 'curl -X DELETE https://API.GITHUB.COM/repos/o/r/labels/needs-human' 'gh api -X PATCH repositories/123/labels/needs-human -f new_name=x' \
  'gh api -X DELETE repos/o/r//issues/42/labels/needs-human' 'gh api -X DELETE repos/o/r/issues/7/../42/labels/needs-human' 'gh api -X DELETE repos/o/r/issues/7/%2E%2e/42/labels/needs-human' 'gh api -X DELETE repositories/123/issues/42/labels/do-not-merge' \
  'gh api -X DELETE repos/o/r/issues/42/labels/do-not-merge#x' 'gh api -X DELETE "repos/o/r/labels/needs-human#x?y"' 'gh api -X DELETE https://api.github.com:443/repos/o/r/issues/42/labels/do-not-merge' 'gh api -X DELETE https://api.github.com:/repositories/123/labels/needs-human' 'curl -X DELETE https://API.github.com:443/repos/o/r/labels/needs-human#x'; do
  refused "another spelling of a hold-label route: $c" "$c" "the hold label"
done
for c in 'gh api -X DELETE repos/o/r//issues/42/labels' 'gh api -X DELETE repositories/123/issues/42/labels' 'gh api -X DELETE repos/o/r/issues/42/labels#x' "gh api -X PATCH https://api.github.com:443/repos/o/r/issues/42 -f 'labels[]=bug'" 'curl -X DELETE https://api.github.com:443/repos/o/r/issues/42/labels'; do
  refused "another spelling of a label-set route: $c" "$c" "clears or replaces every label"
done
for c in 'gh api -X PUT repos/acme/widgets//pulls/42/merge' 'gh api -X PUT repos/acme/widgets/pulls/42//merge' 'gh api -X PUT "repos/$R/pulls/42//merge"' 'curl -X PUT https://api.github.com/repos/acme/widgets/pulls/7/../42/merge' 'curl -X PUT https://api.github.com/repos/acme/widgets/./pulls/42/merge'; do
  refused "a merge route with an empty or dot segment: $c" "$c" "holds an empty, . or .. segment"
done
for c in 'gh api -X PUT repositories/123/pulls/42/merge' 'curl -X PUT https://Api.GitHub.com/repos/acme/widgets/pulls/42/merge' 'gh api -X PUT repos/acme/widgets/pulls/42/merge#x' 'gh api -X PUT repos/acme/widgets/pulls/42/merge#/pulls/7/merge' 'gh api -X PUT https://api.github.com:443/repos/acme/widgets/pulls/42/merge' \
  'curl -X PUT https://api.github.com:443/repos/acme/widgets/pulls/42/merge' 'curl -T body.json https://api.github.com/repos/acme/widgets/pulls/42/merge#x' 'curl -H "Referer: https://api.github.com:443/x" -X PUT https://api.github.com/repos/acme/widgets/pulls/42/merge' \
  'gh api https://api.github.com/graphql -f query="mutation{mergePullRequest(input:{pullRequestId:\"PR_x\"}){clientMutationId}}"' 'curl https://api.github.com:443/graphql -d "mutation{mergePullRequest(input:{pullRequestId:\"PR_x\"}){clientMutationId}}"'; do
  scenario unresolved requested failed failed
  run "another spelling of a blocked PR's merge route: $c" "$c" 2
  assert_contains "merge route spelling, $c -> judges the PR" "$ERR" "acme/widgets#42 is not ready to merge"
done
scenario none none green green
rm "$FIX/repository.json"
run "a merge in a repository id GitHub does not answer for" 'gh api -X PUT repositories/123/pulls/42/merge' 2
assert_contains "repository id unanswered -> says so" "$ERR" "HTTP 404 for repositories/123#42"
run "a needs-human removal in a repository id GitHub does not answer for" 'gh api -X DELETE repositories/123/issues/7/labels/needs-human' 2
assert_contains "repository id unanswered, removal -> says so" "$ERR" "could not read which repository has the id 123"
issue_scenario plain
run "needs-human off an issue of a repository named by its id" 'gh api -X DELETE repositories/123/issues/7/labels/needs-human' 0
assert_eq "repository id -> reads the issue in the repository it names" $'repositories/123\nrepos/acme/widgets/issues/7' "$(calls)"
for c in 'gh api repos/o/r//issues/42/labels' 'gh api -X DELETE repos/o/r//issues/42/labels/bug' 'gh api -X DELETE repositories/123/issues/42/labels/bug' 'gh api repositories/123/pulls/42/merge' 'gh api -X PUT repos/o/r/contents//merge.md -f message=m' 'gh api https://API.GITHUB.COM/repos/o/r/labels/needs-human'; do
  quiet "a route spelling that lifts and merges nothing: $c" "$c"
done
for m in deleteLabel updateLabel; do
  scenario none none green green
  echo '{"data":{"nodes":[{"name":"needs-human"}]}}' >"$FIX/graphql_labels.json"
  run "GraphQL $m of a hold label" "gh api graphql -f query='mutation{$m(input:{id:\"LA_1\"}){clientMutationId}}'" 2
  assert_contains "GraphQL $m of a hold label -> refused" "$ERR" "removes, deletes or renames the hold label needs-human"
  assert_contains "GraphQL $m of a hold label -> reads the label's name" "$(calls)" "graphql"
  scenario none none green green
  echo '{"data":{"nodes":[{"name":"bug"}]}}' >"$FIX/graphql_labels.json"
  run "GraphQL $m of another label" "gh api graphql -f query='mutation{$m(input:{id:\"LA_1\"}){clientMutationId}}'" 0
done
refused "a curl merge URL held in a variable, beside a URL with a port" "U='https://api.github.com/$MR5'; curl -X PUT \"\$U\" -H 'Referer: https://api.github.com:443/x'" "a curl argument is not literal"
MR42='repos/acme/widgets/pulls/42/merge' U43='https://api.github.com:443' U='https://api.github.com'
for r in "$U43/x" "$U/x"; do
  for u in "$U43" "$U"; do
    for w in "-H 'Referer: $r'" "-H 'Referer:$r'" "-e $r" "$r"; do
      for p in labels/needs-human issues/42/labels/do-not-merge; do
        refused "a curl hold-label route after a word that names the host: $w $u $p" "curl -X DELETE $w $u/repos/acme/widgets/$p" "the hold label"
        refused "a curl hold-label route before a word that names the host: $w $u $p" "curl -X DELETE $u/repos/acme/widgets/$p $w" "the hold label"
      done
    done
    w="-H 'Referer: $r'"
    for c in "curl -X DELETE $w $u/repos/acme/widgets/issues/42/labels" "curl -X DELETE $u/repos/acme/widgets/issues/42/labels $w" "curl $w $u/graphql -d 'mutation{clearLabelsFromLabelable(input:{labelableId:\"PR_x\"}){clientMutationId}}'" "curl $u/graphql $w -d 'mutation{clearLabelsFromLabelable(input:{labelableId:\"PR_x\"}){clientMutationId}}'"; do
      refused "a curl label-set route beside a word that names the host: $c" "$c" "clears or replaces every label"
    done
    for c in "curl -X PUT $w $u/$MR42" "curl -X PUT $u/$MR42 $w" "curl -T body.json $w $u/$MR42" "curl $w $u/graphql -d 'mutation{mergePullRequest(input:{pullRequestId:\"PR_x\"}){clientMutationId}}'" "curl $u/graphql $w -d 'mutation{mergePullRequest(input:{pullRequestId:\"PR_x\"}){clientMutationId}}'"; do
      scenario unresolved requested failed failed
      run "a curl merge beside a word that names the host: $c" "$c" 2
      assert_contains "curl merge beside the host, $c -> judges the PR" "$ERR" "acme/widgets#42 is not ready to merge"
      scenario none none green green
      run "a curl merge of a ready PR beside a word that names the host: $c" "$c" 0
    done
    quiet "a curl read with a Referer: $r $u" "curl $w $u/repos/acme/widgets/labels/needs-human"
    quiet "a curl comment whose header names the host: $r $u" "curl -X POST $w -d '{\"body\":\"needs-human stays\"}' $u/repos/acme/widgets/issues/42/comments"
    refused "a curl merge URL held in a variable, beside a word that names the host: $r $u" "U='$u/$MR5'; curl -X PUT $w \"\$U\"" "a curl argument is not literal"
    refused "a curl merge URL held in a variable, before a word that names the host: $r $u" "U='$u/$MR5'; curl -X PUT \"\$U\" -e $r" "a curl argument is not literal"
  done
done
refused "a curl hold-label route is kept past a later label route" "curl -X DELETE $U/repos/acme/widgets/labels/needs-human $U/repos/acme/widgets/labels/bug" "the hold label needs-human"
refused "a curl hold-label route is kept past a later merge route" "curl -X \"\$M\" $U/repos/acme/widgets/labels/needs-human $U/$MR42" "the hold label needs-human"
refused "a curl label-set route is kept past a later read route" "curl -X DELETE $U43/repos/acme/widgets/issues/42/labels $U/repos/acme/widgets/issues/42/reactions/1" "clears or replaces every label"
refused "a curl call with two merge routes" "curl -X PUT $U/$MR42 $U43/$MR5" "holds 2 merges"
refused "a curl call with a cloud auto-merge route before a merge route" "curl -X PUT $U/repos/acme/widgets/pulls/42/ccr/auto_merge $U/$MR42" "holds 2 merges"
refused "a curl call with a merge mutation and a merge route" "curl -X PUT -d 'mutation{mergePullRequest(input:{pullRequestId:\"PR_x\"}){clientMutationId}}' $U/graphql $U/$MR42" "holds 2 merges"
scenario none none green green
run "a curl merge whose Referer names the same route is one merge" "curl -X PUT -H 'Referer: $U/$MR42' $U43/$MR42" 0
run "a curl merge mutation whose Referer names the GraphQL endpoint is one merge" "curl -H 'Referer: $U/graphql?x=1' $U43/graphql -d 'mutation{mergePullRequest(input:{pullRequestId:\"PR_x\"}){clientMutationId}}'" 0
quiet "a curl label removal with a token from an expansion" "curl -X DELETE -H \"Authorization: Bearer \$T\" -H 'Referer: $U/x' $U/repos/acme/widgets/issues/42/labels/bug; echo needs-human stays"
scenario unresolved requested failed failed
run "a # in the repository of a merge route" 'gh api -X PUT repos/acme/widgets#/pulls/42/merge' 2
refused "GraphQL deleteLabel with an id from an expansion" "gh api graphql -f query='mutation(\$id:ID!){deleteLabel(input:{id:\$id}){clientMutationId}}' -f id=\"\$L\"" "names no literal LA_ label id"
refused "a REST rename of a hold label whose path an expansion builds" 'gh api -X PATCH "repos/$R/labels/needs-human" -f new_name=other' "a path or URL that an expansion builds"
refused "a REST rename of a hold label whose whole path is an expansion" 'P=repos/acme/widgets/labels/needs-human; gh api -X PATCH "$P" -f new_name=other' "a path or URL that an expansion builds"
refused "a label-set PATCH whose path an expansion builds" "gh api -X PATCH \"repos/\$R/issues/42\" -f 'labels[]=bug'" "clears or replaces every label"
refused "a label-set PUT whose path an expansion builds" "gh api -X PUT \"repos/\$R/issues/42/labels\" -f 'labels[]=bug'" "clears or replaces every label"
for c in 'gh api -X PATCH repos/acme/widgets/labels/bug -f new_name=defect' 'gh api repos/acme/widgets/labels/needs-human' "gh api -X POST \"repos/\$R/issues/42/labels\" -f 'labels[]=bug'" "gh api -X POST \"repos/\$R/issues\" -f title=x -f 'labels[]=bug'" "gh api -X POST \"repos/\$R/issues/42/comments\" -f body='needs-human stays'"; do
  quiet "a label read, a change to another label, or a label add: $c" "$c"
done

scenario none none green green
run_ps "PowerShell hold-label lift" 'gh pr edit 42 --remove-label do-not-merge' 2

scenario none none green green
run "hold-label lift, switched off" 'gh pr edit 42 --remove-label do-not-merge' 0 CLAUDE_PLUGIN_OPTION_MERGE_GUARD_ENABLED=false

for c in 'gh api -X DELETE repos/acme/widgets/issues/42/labels' "gh api -X PUT repos/acme/widgets/issues/42/labels -f 'labels[]=bug'" \
  "gh api --method PATCH repos/acme/widgets/issues/42 -f 'labels[]=bug'" 'curl -X DELETE https://api.github.com/repos/acme/widgets/issues/42/labels' \
  "gh api repos/acme/widgets/issues/42 -f 'labels[]=bug'" "gh api repos/acme/widgets/issues/42 --raw-field='labels[]=bug'" \
  "gh api -X PATCH repos/acme/widgets/issues/42 -f'labels[]=bug'" "gh api -X PATCH repos/acme/widgets/issues/42 -F'labels[]=bug'" \
  "gh api -X PATCH repos/acme/widgets/issues/42 -f='labels[]=bug'" "gh api -X PATCH repos/acme/widgets/issues/42 --field='labels[]=bug'" \
  "curl -d '{\"labels\":[]}' https://api.github.com/repos/acme/widgets/issues/42" \
  'gh api graphql -f query="mutation{clearLabelsFromLabelable(input:{labelableId:\"PR_x\"}){clientMutationId}}"' \
  'gh api https://api.github.com/graphql -f query="mutation{clearLabelsFromLabelable(input:{labelableId:\"PR_x\"}){clientMutationId}}"' \
  'gh api https://API.github.com:443/graphql#x -f query="mutation{clearLabelsFromLabelable(input:{labelableId:\"PR_x\"}){clientMutationId}}"' \
  'gh api graphql#x -f query="mutation{clearLabelsFromLabelable(input:{labelableId:\"PR_x\"}){clientMutationId}}"' 'gh api graphql?x=1 -f query="mutation{clearLabelsFromLabelable(input:{labelableId:\"PR_x\"}){clientMutationId}}"' \
  'curl https://api.github.com/graphql#x -d "mutation{clearLabelsFromLabelable(input:{labelableId:\"PR_x\"}){clientMutationId}}"' \
  'gh api graphql -f query="mutation{updatePullRequest(input:{pullRequestId:\"PR_x\",labelIds:[]}){clientMutationId}}"' \
  'gh api graphql -f query="mutation{updateIssue(input:{id:\"I_x\",labelIds:[\"LA_1\"]}){clientMutationId}}"'; do
  refused_unasked "clears or replaces the label set: $c" "$c" "clears or replaces every label"
done
for c in 'gh api repos/acme/widgets/issues/42/labels' 'gh api repos/acme/widgets/issues/42/labels#x' 'curl https://api.github.com:443/repos/acme/widgets/labels/needs-human' "gh api https://api.github.com/graphql -f query='{repository(owner:\"o\",name:\"r\"){label(name:\"needs-human\"){id}}}'" "gh api -X POST repos/acme/widgets/issues/42/labels -f 'labels[]=bug'" \
  "gh api -X PATCH repos/acme/widgets/issues/42 -f title=x" 'gh pr view 42 --json labels' \
  "gh api repos/acme/widgets/issues/42/labels -f 'labels[]=bug'" "gh api -X GET repos/acme/widgets/issues/42 -f 'labels[]=bug'" \
  "curl -G -d 'labels=bug' https://api.github.com/repos/acme/widgets/issues/42"; do
  quiet "reads or adds labels: $c" "$c"
done

scenario none none green green
run "needs-human off a number whose kind cannot be read, through REST" 'gh api -X DELETE repos/acme/widgets/issues/7/labels/needs-human' 2
assert_contains "kind unreadable, REST -> says it could not read" "$ERR" "could not read whether #7 is a pull request"
SEAM_STATE="$TEST_TMPDIR/seam-state/source-control"
mkdir -p "$SEAM_STATE"
for p in core graphql search code_search; do printf '%s test\n' "$(($(date -u +%s) + 600))" >"$SEAM_STATE/cooldown-$p"; done
issue_scenario plain
run "needs-human off a number whose kind a rate limit hides" 'gh issue edit 7 -R acme/widgets --remove-label needs-human' 2 \
  RUNNER_TEMP= XDG_STATE_HOME="${SEAM_STATE%/*}"
assert_contains "kind rate-limited -> says to retry" "$ERR" "rate-limit cool-down"
scenario none none green green
rm -f "$FIX/graphql_queue.json"
run "--admin whose merge-queue read a rate limit hides" 'gh pr merge 42 -R acme/widgets --admin' 2 \
  RUNNER_TEMP= XDG_STATE_HOME="${SEAM_STATE%/*}"
assert_contains "--admin, rate-limited -> names the merge-queue read" "$ERR" "could not check whether acme/widgets#42 merges into a branch that uses a merge queue"
assert_contains "--admin, rate-limited -> says to retry" "$ERR" "rate-limit cool-down"

rc=0
err=$(CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT=0.2 bash "$HOOK" 2>&1 >/dev/null < <(sleep 1)) || rc=$?
assert_exit "a stalled stdin with no bytes is denied" 2 "$rc"
assert_contains "a stalled stdin with no bytes is denied -> names the stall" "$err" "timed out before a complete JSON payload"
rc=0
bash "$HOOK" </dev/null >/dev/null 2>&1 || rc=$?
assert_exit "a closed empty stdin is still a skip" 0 "$rc"

echo
echo "merge-guard-d: $PASS passed, $FAIL failed"
((FAIL == 0))
