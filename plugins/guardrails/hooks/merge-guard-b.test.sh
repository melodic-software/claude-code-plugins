#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/fixtures/standards-ref-heads-main.json plugins/guardrails/hooks/fixtures/standards-trusted-actors.json plugins/guardrails/hooks/fixtures/pr-verify-index-sha-artifacts.json plugins/guardrails/hooks/fixtures/pr-verify-fail-run-artifacts.json plugins/guardrails/hooks/fixtures/pr-verify-fail-run.json lib/check-rollup.jq lib/fixtures/gh-reads-checks/rerun/check-runs-1.json lib/fixtures/gh-reads-checks/rerun/status-1.json lib/fixtures/gh-reads-checks/rerun/check-runs-1.edit-conclusion-null.json lib/fixtures/gh-reads-checks/rerun/status-1.edit-context-pr-verify-state-failure.json lib/fixtures/gh-reads-checks/startup-failure/check-runs-1.edit-app-gitguardian.json

# shellcheck disable=SC2016
set -uo pipefail

TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=merge-guard-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/merge-guard-fixtures.sh"

PV_DIGEST=79b4cc554b80dca6
pv_scenario() {
  scenario none none green green
  echo '{"state":"open","head":{"sha":"abc123","ref":"feat/x","repo":{"full_name":"acme/widgets"}},"base":{"ref":"main","repo":{"full_name":"acme/widgets","default_branch":"main"}},"user":{"id":9,"login":"kyle","type":"User"},"labels":[]}' >"$FIX/pr.json"
  local conf='merge:\n  agent-identity: lanes-app[bot]\n  verify-authors: lane-or-owner # who pr-verify judges\n'
  printf '{"data":{"repository":{"w":{"oid":"f00"},"c":{"text":"%s"},"t":{"text":"{\\"actors\\":[{\\"id\\":9}]}"}}}}\n' "$conf" >"$FIX/graphql_scope.json"
}
pv_artifact() {
  [[ -f "$FIX/artifacts.json" ]] || echo '{"artifacts":[]}' >"$FIX/artifacts.json"
  jq --arg n "$1" --argjson id "$2" --arg b "${3:-main}" '.artifacts += [{name: $n, expired: false, workflow_run: {id: $id, head_branch: $b}}]' \
    "$FIX/artifacts.json" >"$FIX/artifacts.next" && mv "$FIX/artifacts.next" "$FIX/artifacts.json"
}
pv_pass() {
  pv_artifact "pr-verify-42-abc123-$1" "$2"
  local o="${3-}"
  [[ -n "$o" ]] || o='{}'
  jq -n --argjson o "$o" '{status: "completed", conclusion: "success", path: ".github/workflows/pr-verify.yml",
    event: "workflow_run", head_branch: "main", repository: {full_name: "acme/widgets"},
    head_repository: {full_name: "acme/widgets"}} + $o' >"$FIX/run_$2.json"
}

pv_scenario
run "pr-verify: --auto before any verdict" 'gh pr merge 42 --auto --squash' 2
assert_contains "no verdict -> names the head" "$ERR" "at its head abc123"
assert_contains "no verdict -> says to wait, then retry" "$ERR" "Wait for pr-verify's verdict on abc123, then retry"
assert_contains "no verdict -> names the user's escape" "$ERR" "merge_guard_enabled"
assert_eq "no verdict -> five artifact reads, the FAIL index and one per pass name" 5 "$(grep -c actions/artifacts "$FIX/calls")"
for c in 'gh api graphql -f query="mutation{enqueuePullRequest(input:{pullRequestId:\"PR_x\"}){clientMutationId}}"' \
  'gh api -X PUT repos/acme/widgets/pulls/42/merge' \
  'gh pr merge 42 --squash'; do
  pv_scenario
  run "pr-verify: before any verdict: $c" "$c" 2
  assert_contains "no verdict, $c -> refused" "$ERR" "no pr-verify PASS or PASS-NOTES verdict"
done

pv_scenario
pv_pass "pass-notes-$PV_DIGEST" 7001
run "pr-verify: PASS-NOTES at the head" 'gh pr merge 42 --auto --squash' 0
assert_eq "PASS at head -> no stderr" "" "$ERR"
assert_contains "PASS at head -> the run behind the artifact is read" "$(calls)" "repos/acme/widgets/actions/runs/7001"
pv_scenario
pv_pass pass 7002
run "pr-verify: PASS at the head stops at the first pass" 'gh pr merge 42 --auto' 0
assert_absent "first-name PASS -> no further artifact read" "$(calls)" "pass-notes"

pv_scenario
pv_pass fail 7003
run "pr-verify: FAIL at the head, label already removed" 'gh pr merge 42 --auto' 2
assert_contains "FAIL at head -> refused" "$ERR" "no pr-verify PASS or PASS-NOTES verdict at its head abc123"
pv_scenario
CAP="$HOOK_DIR/fixtures"
real_sha="$(jq -r '.artifacts[0].name | ltrimstr("pr-verify-index-sha-")' "$CAP/pr-verify-index-sha-artifacts.json")"
fail_run="$(jq -r .id "$CAP/pr-verify-fail-run.json")"
jq --arg sha "$real_sha" '.head.sha = $sha' "$FIX/pr.json" >"$FIX/pr.next" && mv "$FIX/pr.next" "$FIX/pr.json"
cp "$CAP/pr-verify-index-sha-artifacts.json" "$FIX/artifacts.json"
cp "$CAP/pr-verify-fail-run-artifacts.json" "$FIX/run_artifacts_$fail_run.json"
jq '.repository.full_name = "acme/widgets" | .head_repository.full_name = "acme/widgets"' "$CAP/pr-verify-fail-run.json" >"$FIX/run_$fail_run.json"
run "pr-verify: #19599's captured FAIL at the head, label already removed" 'gh pr merge 42 --auto' 2
assert_contains "indexed FAIL at head -> refused as a FAIL, with no wait" "$ERR" "pr-verify FAIL at its head $real_sha"
pv_scenario
jq '.labels = [{name: "pr-verify-failed"}]' "$FIX/pr.json" >"$FIX/pr.next" && mv "$FIX/pr.next" "$FIX/pr.json"
run "pr-verify: FAIL label on the PR" 'gh pr merge 42 --auto' 2
assert_contains "FAIL label -> the hold label refuses" "$ERR" "Hold labels: pr-verify-failed"
assert_absent "FAIL label -> no verdict read" "$(calls)" "actions/artifacts"
run "gh stack merge with PR/stack selector refuses fail-closed" 'gh stack merge 42 --yes --squash' 2
assert_contains "gh stack merge -> refused with stack explanation" "$ERR" "gh stack merge merges an entire stack"
run "gh stack merge with stack id and -R refuses fail-closed" 'gh stack merge -R acme/widgets 7 --squash' 2
assert_contains "gh stack merge -R -> refused with stack explanation" "$ERR" "gh stack merge merges an entire stack"
run "gh stack merge with no selector refuses fail-closed" 'gh stack merge --squash' 2
run "gh stack merge --help is allowed" 'gh stack merge --help' 0
run "gh stack view is allowed" 'gh stack view --json' 0

pv_scenario
pv_artifact pr-verify-42-old999-pass 7004
pv_artifact "pr-verify-42-old999-pass-notes-$PV_DIGEST" 7004
pv_pass fail-old 7004
run "pr-verify: PASS only at an older head" 'gh pr merge 42 --auto' 2
assert_absent "older head's PASS -> its run is never read" "$(calls)" "actions/runs/7004"
pv_scenario
pv_pass pass 7005 '{"conclusion":"failure"}'
run "pr-verify: pass artifact from a run that failed" 'gh pr merge 42 --auto' 2
pv_scenario
pv_pass pass-unused 7006 '{"head_branch":"feat/x"}'
pv_artifact pr-verify-42-abc123-pass 7006 feat/x
run "pr-verify: pass artifact uploaded off the default branch" 'gh pr merge 42 --auto' 2
assert_absent "off-default artifact -> its run is never read" "$(calls)" "actions/runs/7006"

pv_scenario
touch "$FIX/artifacts_error"
run "pr-verify: a failed artifact read fails open" 'gh pr merge 42 --auto' 0
assert_contains "failed verdict read -> says it runs unchecked" "$OUT" "for its pr-verify verdict"
assert_contains "failed verdict read -> names the error" "$OUT" "HTTP 502"
pv_scenario
jq '.user = {id: 77, login: "dependabot[bot]", type: "Bot"}' "$FIX/pr.json" >"$FIX/pr.next" && mv "$FIX/pr.next" "$FIX/pr.json"
run "pr-verify: a dependency-manager PR is outside its scope" 'gh pr merge 42 --auto' 0
assert_eq "dependabot -> no scope read, only the threads read" 1 "$(grep -cx graphql "$FIX/calls")"
assert_absent "dependabot -> no verdict read" "$(calls)" "actions/artifacts"
pv_scenario
jq '.head.repo.full_name = "fork/widgets"' "$FIX/pr.json" >"$FIX/pr.next" && mv "$FIX/pr.next" "$FIX/pr.json"
run "pr-verify: a fork PR is outside its scope" 'gh pr merge 42 --auto' 0
assert_absent "fork -> no verdict read" "$(calls)" "actions/artifacts"
pv_scenario
echo '{"data":{"repository":{"w":null,"c":null,"t":null}}}' >"$FIX/graphql_scope.json"
run "pr-verify: a repository without pr-verify" 'gh pr merge 42 --auto' 0
assert_absent "no pr-verify -> no verdict read" "$(calls)" "actions/artifacts"
pv_scenario
jq '.user = {id: 5, login: "someone", type: "User"}' "$FIX/pr.json" >"$FIX/pr.next" && mv "$FIX/pr.next" "$FIX/pr.json"
run "pr-verify: an author lane-or-owner does not judge" 'gh pr merge 42 --auto' 0
assert_absent "untrusted author -> no verdict read" "$(calls)" "actions/artifacts"
pv_scenario
jq '.user = {id: 5, login: "lanes-app[bot]", type: "Bot"}' "$FIX/pr.json" >"$FIX/pr.next" && mv "$FIX/pr.next" "$FIX/pr.json"
run "pr-verify: the lanes App's PR is judged" 'gh pr merge 42 --auto' 2

for mode in '\"any\"' "'any'"; do
  pv_scenario
  jq '.user = {id: 5, login: "someone", type: "User"}' "$FIX/pr.json" >"$FIX/pr.next" && mv "$FIX/pr.next" "$FIX/pr.json"
  printf '{"data":{"repository":{"w":{"oid":"f00"},"c":{"text":"merge:\\n  verify-authors: %s\\n"},"t":null}}}\n' "$mode" >"$FIX/graphql_scope.json"
  run "pr-verify: quoted verify-authors $mode judges every author" 'gh pr merge 42 --auto' 2
done
pv_scenario
jq '.user = {id: 5, login: "Lanes-App[bot]", type: "Bot"}' "$FIX/pr.json" >"$FIX/pr.next" && mv "$FIX/pr.next" "$FIX/pr.json"
printf '{"data":{"repository":{"w":{"oid":"f00"},"c":{"text":"merge:\\n  agent-identity: lanes-app\\n"},"t":null}}}\n' >"$FIX/graphql_scope.json"
run "pr-verify: the lanes App matched without [bot] or case" 'gh pr merge 42 --auto' 2

pv_scenario
touch "$FIX/graphql_refused"
printf 'merge:\n  verify-authors: lane-or-owner\n' >"$FIX/contents_pr-pipeline.yaml"
echo '{"actors":[{"id":9}]}' >"$FIX/contents_trusted-actors.json"
echo '{"path":".github/workflows/pr-verify.yml"}' >"$FIX/contents_pr-verify.yml"
run "pr-verify: GraphQL refused, scope read over REST" 'gh pr merge 42 --auto' 2
assert_contains "REST scope -> the base branch's settings" "$(calls)" "contents/docs/conventions/pr-pipeline.yaml?ref=main"
rm -f "$FIX/contents_pr-verify.yml"
: >"$FIX/calls"
run "pr-verify: GraphQL refused, no workflow on the base" 'gh pr merge 42 --auto' 0
assert_absent "REST, no workflow -> no settings read" "$(calls)" "pr-pipeline.yaml"

pv_scenario
invoke "$(jq -n '{tool_name: "mcp__github__enable_pr_auto_merge", tool_input: {owner: "acme", repo: "widgets", pullNumber: 42}}')"
assert_exit "pr-verify: MCP enable_pr_auto_merge before any verdict" 2 "$RC"
assert_contains "MCP, no verdict -> refused" "$ERR" "no pr-verify PASS or PASS-NOTES verdict"
pv_scenario
assert_contains "pr-verify: the artifact read names the head" "$(
  invoke "$(command_json 'gh pr merge 42 --auto')"
  calls
)" "actions/artifacts?name=pr-verify-42-abc123-pass&"
pv_scenario
echo '{"errors":[{"message":"boom"}]}' >"$FIX/graphql_scope.json"
touch "$FIX/graphql_refused"
echo '{"path":".github/workflows/pr-verify.yml"}' >"$FIX/contents_pr-verify.yml"
touch "$FIX/contents_error"
run "pr-verify: a scope read that fails with an error other than 404 fails open" 'gh pr merge 42 --auto' 0
assert_contains "failed scope read -> runs unchecked" "$OUT" "for its pr-verify verdict"

STD_FIX="$(dirname "${BASH_SOURCE[0]}")/fixtures"
STD_SHA="$(jq -r .object.sha "$STD_FIX/standards-ref-heads-main.json")"
STD_HUMAN="$(jq -r '[.actors[] | select(.kind == "human")][0].id' "$STD_FIX/standards-trusted-actors.json")"
pv_std() {
  pv_scenario
  jq --argjson u "$STD_HUMAN" '.user.id = $u' "$FIX/pr.json" >"$FIX/pr.next" && mv "$FIX/pr.next" "$FIX/pr.json"
  jq --arg s "$1" --arg t "$(jq -c --argjson u "$STD_HUMAN" '.actors |= map(select(.id != $u))' "$STD_FIX/standards-trusted-actors.json")" \
    '.data.repository.s = {text: $s} | .data.repository.t.text = $t' \
    "$FIX/graphql_scope.json" >"$FIX/scope.next" && mv "$FIX/scope.next" "$FIX/graphql_scope.json"
  cp "$STD_FIX/standards-ref-heads-main.json" "$FIX/ref_heads_main.json"
  printf '{"sha":"%s"}' "$(printf 'f%.0s' {1..40})" >"$FIX/commits_main.json"
  cp "$STD_FIX/standards-trusted-actors.json" "$FIX/contents_trusted-actors.json"
}
pv_std $'pr_open_state: ready\ntrusted_actors_source: standards # opt in\nstandards_repository: acme/standards\n'
run "pr-verify: opted in, the standards list judges the author" 'gh pr merge 42 --auto' 2
assert_contains "opted in -> resolves standards main by its full ref" "$(calls)" "repos/acme/standards/git/ref/heads/main"
assert_absent "opted in -> never commits/main, which a tag named main answers" "$(calls)" "acme/standards/commits/"
assert_contains "opted in -> reads the list at that commit" "$(calls)" "repos/acme/standards/contents/components/trusted-actors/trusted-actors.json?ref=$STD_SHA"
pv_std $'trusted_actors_source: repository\n'
run "pr-verify: trusted_actors_source repository keeps the copy" 'gh pr merge 42 --auto' 0
assert_absent "repository source -> no standards read" "$(calls)" "acme/standards"
pv_std ''
run "pr-verify: no opt-in keeps the copy" 'gh pr merge 42 --auto' 0
assert_absent "no opt-in -> no standards read" "$(calls)" "acme/standards"
pv_std $'trusted_actors_source: elsewhere\n'
run "pr-verify: an unknown trusted_actors_source fails open" 'gh pr merge 42 --auto' 0
assert_contains "unknown source -> runs unchecked, naming it" "$OUT" "trusted_actors_source elsewhere is not repository or standards"
pv_std $'trusted_actors_source: standards\n'
run "pr-verify: opted in with no standards_repository fails open" 'gh pr merge 42 --auto' 0
assert_contains "no standards_repository -> runs unchecked, naming the key" "$OUT" "needs standards_repository as <owner>/<repo>"
assert_absent "no standards_repository -> no commits read" "$(calls)" "/git/ref/heads/main"
pv_std $'trusted_actors_source: standards\nstandards_repository: not a repo\n'
run "pr-verify: a malformed standards_repository fails open" 'gh pr merge 42 --auto' 0
assert_contains "malformed standards_repository -> runs unchecked" "$OUT" "needs standards_repository as <owner>/<repo>"
pv_std $'trusted_actors_source: elsewhere\n'
jq '.data.repository.w = null' "$FIX/graphql_scope.json" >"$FIX/scope.next" && mv "$FIX/scope.next" "$FIX/graphql_scope.json"
run "pr-verify: a base with no pr-verify never reads the trust source" 'gh pr merge 42 --auto' 0
assert_absent "no pr-verify -> no unchecked notice" "$OUT" "for its pr-verify verdict"
assert_absent "no pr-verify -> no standards read" "$(calls)" "/git/ref/heads/main"
pv_std $'trusted_actors_source: standards\nstandards_repository: acme/standards\n'
rm -f "$FIX/ref_heads_main.json"
run "pr-verify: standards main unreadable fails open" 'gh pr merge 42 --auto' 0
assert_contains "standards unreadable -> runs unchecked" "$OUT" "for its pr-verify verdict"
pv_std $'trusted_actors_source: standards\nstandards_repository: acme/standards\n'
touch "$FIX/graphql_refused"
printf 'merge:\n  verify-authors: lane-or-owner\n' >"$FIX/contents_pr-pipeline.yaml"
printf 'trusted_actors_source: "standards"\nstandards_repository: "acme/standards"\n' >"$FIX/contents_source-control.yaml"
echo '{"path":".github/workflows/pr-verify.yml"}' >"$FIX/contents_pr-verify.yml"
run "pr-verify: GraphQL refused, the opt-in read over REST" 'gh pr merge 42 --auto' 2
assert_contains "REST opt-in -> the base branch's source-control.yaml" "$(calls)" "contents/docs/conventions/source-control.yaml?ref=main"
assert_contains "REST opt-in -> the standards list at one commit" "$(calls)" "trusted-actors.json?ref=$STD_SHA"

pv_std $'trusted_actors_source: standards\nstandards_repository: acme/standards\n'
jq '.data.repository.c.text = "merge:\n  verify-authors: any\n"' "$FIX/graphql_scope.json" >"$FIX/scope.next" && mv "$FIX/scope.next" "$FIX/graphql_scope.json"
run "pr-verify: verify-authors any with standards and no verdict blocks without reading standards" 'gh pr merge 42 --auto' 2
assert_absent "verify-authors any + no verdict -> no standards read" "$(calls)" "/git/ref/heads/main"

pv_std $'trusted_actors_source: standards\nstandards_repository: acme/standards\n'
jq '.data.repository.c.text = "merge:\n  verify-authors: lane\n  agent-identity: lane-bot\n"' "$FIX/graphql_scope.json" >"$FIX/scope.next" && mv "$FIX/scope.next" "$FIX/graphql_scope.json"
jq '.user.login = "alice"' "$FIX/pr.json" >"$FIX/pr.next" && mv "$FIX/pr.next" "$FIX/pr.json"
run "pr-verify: lane mode with standards and a human author skips without reading standards or artifacts" 'gh pr merge 42 --auto' 0
assert_absent "lane mode + human -> no standards read" "$(calls)" "/git/ref/heads/main"
assert_absent "lane mode + human -> no verdict read" "$(calls)" "actions/artifacts"

STD_HUMAN_LOGIN="$(jq -r '[.actors[] | select(.kind == "human")][0].login' "$STD_FIX/standards-trusted-actors.json")"
pv_std $'trusted_actors_source: standards\nstandards_repository: acme/standards\n'
jq '.data.repository.c.text = "merge:\n  verify-authors: lane-or-owner\n  agent-identity: lane-bot\n"' "$FIX/graphql_scope.json" >"$FIX/scope.next" && mv "$FIX/scope.next" "$FIX/graphql_scope.json"
jq --arg sha "$real_sha" '.head.sha = $sha | .user = {id: 999, login: "lane-bot[bot]", type: "Bot"}' "$FIX/pr.json" >"$FIX/pr.next" && mv "$FIX/pr.next" "$FIX/pr.json"
cp "$CAP/pr-verify-index-sha-artifacts.json" "$FIX/artifacts.json"
cp "$CAP/pr-verify-fail-run-artifacts.json" "$FIX/run_artifacts_$fail_run.json"
jq '.repository.full_name = "acme/widgets" | .head_repository.full_name = "acme/widgets"' "$CAP/pr-verify-fail-run.json" >"$FIX/run_$fail_run.json"
jq -n --argjson id "$STD_HUMAN" --arg login "$STD_HUMAN_LOGIN" --arg c "$real_sha" \
  '[{user: {login: $login, id: $id, type: "User"}, state: "APPROVED", commit_id: $c, submitted_at: "2026-11-28T11:00:00Z"}]' >"$FIX/reviews.json"
run "pr-verify: lane author FAIL with standards, merge.verify-approval-lift absent, holds despite a human approval" 'gh pr merge 42 --auto' 2
assert_contains "lane author FAIL + standards -> reads trusted-actors at commit" "$(calls)" "trusted-actors.json?ref=$STD_SHA"
assert_contains "lane author FAIL + human approval, lift off -> says it lifts nothing" "$ERR" "$STD_HUMAN_LOGIN approved this head from the trusted-actor list, which lifts nothing while merge.verify-approval-lift is off."
jq '.data.repository.c.text = "merge:\n  verify-authors: lane-or-owner\n  agent-identity: lane-bot\n  verify-approval-lift: true\n"' "$FIX/graphql_scope.json" >"$FIX/scope.next" && mv "$FIX/scope.next" "$FIX/graphql_scope.json"
run "pr-verify: lane author FAIL with standards fetches trusted actors on demand and, with merge.verify-approval-lift true, lifts on human approval" 'gh pr merge 42 --auto' 0
assert_contains "lane author FAIL + standards, lift on -> reads trusted-actors at commit" "$(calls)" "trusted-actors.json?ref=$STD_SHA"
assert_contains "lane author FAIL + human approval, lift on -> notice names approver" "$OUT" "$STD_HUMAN_LOGIN approved this head from the trusted-actor list"

for c in 'gh pr edit 42 --remove-label pr-verify-failed' 'gh pr edit 42 --remove-label bug,PR-Verify-Failed' \
  'gh pr edit 42 --remove-label=pr-verify-failed' 'gh issue edit 42 -R acme/widgets --remove-label pr-verify-failed' \
  'gh pr edit 42 --remove-label pr-verify-failed && gh pr merge 42 --auto' \
  'gh api -X DELETE repos/acme/widgets/issues/42/labels/pr-verify-failed' \
  'curl -X DELETE -H "Authorization: token x" https://api.github.com/repos/acme/widgets/issues/42/labels/pr-verify-failed' \
  'L=pr-verify-failed; gh pr edit 42 --remove-label "$L"' \
  'gh api -X DELETE repos/acme/widgets/issues/42/labels/pr%2Dverify%2Dfailed' \
  'gh label delete pr-verify-failed --yes' \
  'gh label edit -R acme/widgets pr-verify-failed --name gone' \
  'gh label edit --name gone -c ff0000 pr-verify-failed'; do
  scenario none none green green
  run "label removal: $c" "$c" 2
  assert_contains "label removal, $c -> says why" "$ERR" "removes the pr-verify-failed label"
  assert_eq "label removal, $c -> no gh call" "" "$(calls)"
done
for c in 'gh pr edit 42 --remove-label bug' 'gh pr edit 42 --add-label pr-verify-failed' \
  'gh api repos/acme/widgets/issues/42/labels/pr-verify-failed' 'grep -n pr-verify-failed docs/a.md' \
  'gh label delete stale-label --yes' 'gh api -X DELETE repos/acme/widgets/issues/42/labels/bug%20fix'; do
  scenario unresolved requested failed failed
  run "not a pr-verify-failed removal: $c" "$c" 0
  assert_eq "not a removal, $c -> no gh call" "" "$(calls)"
done
GQL_UNLABEL='gh api graphql -f query="mutation{removeLabelsFromLabelable(input:{labelableId:\"PR_x\",labelIds:[\"LA_1\"]}){clientMutationId}}"'
scenario none none green green
echo '{"data":{"nodes":[{"name":"pr-verify-failed"}]}}' >"$FIX/graphql_labels.json"
run "GraphQL removeLabelsFromLabelable of pr-verify-failed" "$GQL_UNLABEL" 2
assert_contains "GraphQL label removal -> says why" "$ERR" "removes the pr-verify-failed label"
scenario none none green green
echo '{"data":{"nodes":[{"name":"bug"}]}}' >"$FIX/graphql_labels.json"
run "GraphQL removeLabelsFromLabelable of another label" "$GQL_UNLABEL" 0
scenario none none green green
run "GraphQL label removal whose label read fails" "$GQL_UNLABEL" 0
assert_contains "GraphQL label read fails -> runs unchecked" "$OUT" "runs unchecked"
scenario none none green green
run "GraphQL label removal with label ids from a variable" 'gh api graphql -f query="mutation(\$l:[ID!]!){removeLabelsFromLabelable(input:{labelableId:\"PR_x\",labelIds:\$l}){clientMutationId}}" -f "l[]=$LID"' 2
assert_contains "GraphQL label removal, non-literal ids -> refused" "$ERR" "names no literal LA_ label id"
GQL_INTROSPECT='gh api graphql -f query="query{__type(name:\"Mutation\"){fields{name}}}" --jq ".data.__type.fields[].name|select(test(\"removeLabelsFromLabelable|deleteLabel|updateLabel|clearLabelsFromLabelable\"))"'
scenario none none green green
run "read-only GraphQL query naming label mutations" "$GQL_INTROSPECT" 0
assert_eq "read-only GraphQL query -> no gh call" "" "$(calls)"
scenario none none green green
run "shorthand GraphQL query naming removeLabelsFromLabelable" 'gh api graphql -f query="{viewer{login}}" --jq ".data # removeLabelsFromLabelable"' 0
assert_eq "shorthand GraphQL query -> no gh call" "" "$(calls)"
scenario none none green green
run "GraphQL document read from a file naming removeLabelsFromLabelable" 'gh api graphql -F query=@q.graphql --jq ".data # removeLabelsFromLabelable"' 2
assert_contains "GraphQL document from a file -> refused" "$ERR" "names no literal LA_ label id"
scenario none none green green
run "GraphQL document read from stdin naming removeLabelsFromLabelable" 'gh api graphql --input - --jq ".data # removeLabelsFromLabelable"' 2
assert_contains "GraphQL document from stdin -> refused" "$ERR" "names no literal LA_ label id"
scenario none none green green
run "label removal, switched off" 'gh pr edit 42 --remove-label pr-verify-failed' 0 CLAUDE_PLUGIN_OPTION_MERGE_GUARD_ENABLED=false

_repo_root="$HOOK_DIR"
while [[ -n "$_repo_root" && ! -f "$_repo_root/.claude-plugin/marketplace.json" ]]; do _repo_root="${_repo_root%/*}"; done
[[ -n "$_repo_root" ]] || {
  echo 'cannot locate repo root (.claude-plugin/marketplace.json)' >&2
  exit 2
}
ROLLUP_FIX="$_repo_root/lib/fixtures/gh-reads-checks"
checks() { jq -c '{total_count: length, check_runs: .}' <<<"$1" >"$FIX/checks.json"; }
run_ga() { jq -c "map(. + {app: {id: 15368, slug: \"github-actions\"}, status: \"completed\"})" <<<"$1"; }

scenario none none green green
cp "$ROLLUP_FIX/rerun/check-runs-1.json" "$FIX/checks.json"
cp "$ROLLUP_FIX/rerun/status-1.json" "$FIX/status.json"
run "rollup: a recorded commit gh reports all pass or skipping" 'gh pr merge 42 --squash' 0
assert_eq "recorded all-pass commit -> no stderr" "" "$ERR"

scenario none none green green
cp "$ROLLUP_FIX/rerun/check-runs-1.edit-conclusion-null.json" "$FIX/checks.json"
run "rollup: a completed run with a null conclusion holds" 'gh pr merge 42 --squash' 2
assert_contains "completed, null conclusion -> pending" "$ERR" "Pending checks (use --auto to merge once they pass): CI Status"

scenario none none green green
cp "$ROLLUP_FIX/rerun/status-1.edit-context-pr-verify-state-failure.json" "$FIX/status.json"
run "rollup: a context's latest status failing holds" 'gh pr merge 42 --squash' 2
assert_contains "latest status failing -> names the context" "$ERR" "Failing checks: pr-verify"
scenario none none green green
jq '.statuses |= map(if .state == "failure" then .created_at = "2026-12-03T00:00:00Z" else . end)' \
  "$ROLLUP_FIX/rerun/status-1.edit-context-pr-verify-state-failure.json" >"$FIX/status.json"
run "rollup: an older failing status for a context still holds" 'gh pr merge 42 --squash' 2
assert_contains "older failing status -> names the context" "$ERR" "Failing checks: pr-verify"
scenario none none green green
echo '{"state":"pending","statuses":[{"context":"ci/legacy","state":"","created_at":"2026-12-03T00:00:00Z"}]}' >"$FIX/status.json"
run "rollup: a status with no state holds" 'gh pr merge 42 --squash' 2
assert_contains "status with no state -> pending" "$ERR" "Pending checks (use --auto to merge once they pass): ci/legacy"

scenario none none green green
cp "$ROLLUP_FIX/startup-failure/check-runs-1.edit-app-gitguardian.json" "$FIX/checks.json"
run "rollup: two apps posting one check name are two checks" 'gh pr merge 42 --squash' 2
assert_eq "two apps -> both CI Status checks hold" 2 "$(grep -E '^(Failing|Cancelled) checks' <<<"$ERR" | grep -o 'CI Status' | wc -l | tr -d ' ')"

scenario none none green green
checks "$(run_ga '[{"id":902,"name":"build","conclusion":"failure","started_at":"2026-10-14T10:00:00Z","completed_at":"2026-10-14T10:06:00Z"},
  {"id":901,"name":"build","conclusion":"success","started_at":"2026-10-14T10:05:00Z","completed_at":"2026-10-14T10:09:00Z"}]')"
run "rollup: the highest id stands, not the latest-started run" 'gh pr merge 42 --squash' 2
assert_contains "highest-id failure -> names it" "$ERR" "Failing checks: build"

scenario none none green green
checks "$(run_ga '[{"id":902,"name":"build","status":"queued","conclusion":null,"started_at":null,"completed_at":null},
  {"id":901,"name":"build","conclusion":"success","started_at":"2026-10-14T10:00:00Z","completed_at":"2026-10-14T10:05:00Z"}]' |
  jq -c '.[0].status = "queued"')"
run "rollup: a queued re-run holds over an older success" 'gh pr merge 42 --squash' 2
assert_contains "queued re-run -> pending" "$ERR" "Pending checks (use --auto to merge once they pass): build"
for order in '.' 'reverse'; do
  scenario none none green green
  checks "$(run_ga '[{"id":101,"name":"build","conclusion":"failure","started_at":"2026-10-14T10:00:00Z","completed_at":"2026-10-14T10:05:00Z"},
    {"id":100,"name":"build","conclusion":null,"started_at":null,"completed_at":null}]' | jq -c ".[1].status = \"queued\" | $order")"
  run "rollup: --auto still refuses a failure beside a lower-id queued run ($order)" 'gh pr merge 42 --auto --squash' 2
  assert_contains "lower-id queued run, --auto ($order) -> the failure stands" "$ERR" "Failing checks: build"
done
scenario none none green green
checks "$(run_ga '[{"id":902,"name":"build","conclusion":"failure","started_at":"2026-10-14T10:00:00Z"},
  {"id":901,"name":"build","conclusion":"success","started_at":"2026-10-14T10:00:00Z"}]')"
run "rollup: of two runs started together, the higher id stands" 'gh pr merge 42 --squash' 2
assert_contains "start-time tie -> the higher id's failure" "$ERR" "Failing checks: build"

scenario none none green green
checks "$(run_ga '[{"id":902,"name":"test","conclusion":"failure","started_at":"2026-10-14T10:00:00Z","completed_at":"2026-10-14T10:06:00Z"},
  {"id":901,"name":"test","conclusion":"success","started_at":"2026-10-14T10:05:00Z","completed_at":"2026-10-14T10:09:00Z"},
  {"id":903,"name":"test","conclusion":"skipped","started_at":"2026-10-14T10:20:00Z","completed_at":"2026-10-14T10:20:00Z"}]')"
run "rollup: past a skip, the highest-id non-skipped run stands" 'gh pr merge 42 --squash' 2
assert_contains "skip fallback by id -> names the failure" "$ERR" "Failing checks: test"

scenario none none green green
checks "$(run_ga '[{"id":905,"name":"test","check_suite":{"id":1},"conclusion":"cancelled","started_at":"2026-10-14T10:00:00Z","completed_at":"2026-10-14T10:01:00Z"},
  {"id":903,"name":"test (0)","check_suite":{"id":2},"conclusion":"success","started_at":"2026-10-14T10:10:00Z","completed_at":"2026-10-14T10:15:00Z"}]')"
run "rollup: a leg with a lower id than the cancelled run does not clear it, whatever its start" 'gh pr merge 42 --squash' 2
assert_contains "lower-id leg -> names the cancelled run" "$ERR" "a cancelled check holds until a run of it passes): test"
scenario none none green green
checks "$(run_ga '[{"id":901,"name":"test","check_suite":{"id":1},"conclusion":"cancelled","started_at":"2026-10-14T10:10:00Z","completed_at":"2026-10-14T10:11:00Z"},
  {"id":903,"name":"test (0)","check_suite":{"id":2},"conclusion":"success","started_at":"2026-10-14T10:00:00Z","completed_at":"2026-10-14T10:05:00Z"}]')"
run "rollup: a leg with a higher id supersedes the cancelled run, whatever its start" 'gh pr merge 42 --squash' 0

superseded_cancel() {
  scenario none none green green
  checks "$(run_ga '[{"id":910,"name":"CI Status","check_suite":{"id":1},"conclusion":"cancelled","started_at":"2026-12-13T08:44:00Z","completed_at":"2026-12-13T08:45:35Z","details_url":"https://github.com/acme/widgets/actions/runs/7001/job/1"},
    {"id":911,"name":"lint","check_suite":{"id":1},"conclusion":"cancelled","started_at":"2026-12-13T08:44:00Z","completed_at":"2026-12-13T08:45:35Z","details_url":"https://github.com/acme/widgets/actions/runs/7001/job/2"}]')"
  jq -n --arg s "$1" '{workflow_runs: [{id: 7001, workflow_id: 55, status: "completed", conclusion: "cancelled", run_started_at: "2026-12-13T08:44:00Z"},
    {id: 7002, workflow_id: 55, status: $s, conclusion: null, run_started_at: "2026-12-13T08:45:30Z"}]}' >"$FIX/runs_list.json"
}
superseded_cancel in_progress
run "rollup: --auto arms over a run cancelled by a newer in-flight run of its workflow (medley#2586)" 'gh pr merge 2586 -R acme/widgets --auto --squash --match-head-commit abc123' 0
superseded_cancel queued
run "rollup: a run cancelled by a newer queued run is pending without --auto" 'gh pr merge 42 --squash' 2
assert_contains "superseded cancel -> pending, not failing" "$ERR" "Pending checks (use --auto to merge once they pass): CI Status, lint"
assert_eq "superseded cancel -> not failing" "" "$(grep "Failing checks" <<<"$ERR")"
superseded_cancel action_required
run "rollup: --auto refuses a cancelled run whose newer run waits on an approval" 'gh pr merge 42 --auto --squash' 2
superseded_cancel completed
run "rollup: --auto still refuses a cancelled run once the newer run has finished" 'gh pr merge 42 --auto --squash' 2
assert_contains "finished newer run -> cancelled checks named" "$ERR" "Cancelled checks (no newer run of their workflow is in flight on this head, so re-run each one; a cancelled check holds until a run of it passes): CI Status, lint"
superseded_cancel in_progress
jq '.workflow_runs[1].workflow_id = 56' "$FIX/runs_list.json" >"$FIX/runs_list.tmp" && mv "$FIX/runs_list.tmp" "$FIX/runs_list.json"
run "rollup: --auto refuses a cancelled run when only another workflow is in flight" 'gh pr merge 42 --auto --squash' 2
superseded_cancel in_progress
jq '.workflow_runs[1].id = 6999' "$FIX/runs_list.json" >"$FIX/runs_list.tmp" && mv "$FIX/runs_list.tmp" "$FIX/runs_list.json"
run "rollup: --auto refuses a cancelled run when only an older run of its workflow is in flight" 'gh pr merge 42 --auto --squash' 2
superseded_cancel in_progress
jq '.workflow_runs = [.workflow_runs[0] | .status = "in_progress" | .run_started_at = "2026-12-13T08:44:00Z"]' "$FIX/runs_list.json" >"$FIX/runs_list.tmp" && mv "$FIX/runs_list.tmp" "$FIX/runs_list.json"
run "rollup: --auto refuses a cancelled job inside a run attempt still in flight" 'gh pr merge 42 --auto --squash' 2
jq '.workflow_runs[0].run_started_at = "2026-12-13T08:46:00Z"' "$FIX/runs_list.json" >"$FIX/runs_list.tmp" && mv "$FIX/runs_list.tmp" "$FIX/runs_list.json"
run "rollup: --auto arms over a cancelled run whose re-run attempt started after it" 'gh pr merge 42 --auto --squash' 0
superseded_cancel in_progress
rm -f "$FIX/runs_list.json"
run "rollup: --auto refuses a cancelled run when the run list cannot be read" 'gh pr merge 42 --auto --squash' 2
assert_contains "unread run list -> says it could not tell" "$ERR" "Cancelled checks (this guard could not tell whether a newer run of each is in flight on this head, because the workflow-run list could not be read or another app posted the check; re-run each one unless a newer run is already in flight, as a cancelled check holds until a run of it passes): CI Status, lint"
assert_eq "unread run list -> no claim that no newer run is in flight" "" "$(grep "no newer run of their workflow" <<<"$ERR")"
superseded_cancel in_progress
checks "$(jq -c '.check_runs + [{"id":912,"name":"test","app":{"id":15368,"slug":"github-actions"},"check_suite":{"id":1},"status":"completed","conclusion":"failure","details_url":"https://github.com/acme/widgets/actions/runs/7001/job/3"}]' "$FIX/checks.json")"
run "rollup: --auto still refuses a failure in a run a newer run superseded" 'gh pr merge 42 --auto --squash' 2
assert_contains "superseded run's failure -> still failing" "$ERR" "Failing checks: test"
superseded_cancel in_progress
checks "$(jq -c '.check_runs | map(.app = {id: 4242, slug: "ext-ci"})' "$FIX/checks.json")"
run "rollup: --auto refuses a cancelled check another app posted, though its link names a run in flight" 'gh pr merge 42 --auto --squash' 2
assert_contains "non-Actions cancelled check -> says it could not tell" "$ERR" "Cancelled checks (this guard could not tell whether a newer run of each is in flight on this head, because the workflow-run list could not be read or another app posted the check; re-run each one unless a newer run is already in flight, as a cancelled check holds until a run of it passes): CI Status, lint"
assert_eq "non-Actions cancelled check -> no workflow-run claim" "" "$(grep "no newer run of their workflow" <<<"$ERR")"
assert_eq "non-Actions cancelled check -> not pending" "" "$(grep "Pending checks" <<<"$ERR")"
scenario none none green green
checks "$(jq -nc '[{id: 930, name: "build", app: {id: 15368, slug: "github-actions"}, check_suite: {id: 1}, status: "completed", conclusion: "cancelled",
  started_at: "2026-12-13T08:44:00Z", completed_at: "2026-12-13T08:45:00Z", details_url: "https://github.com/acme/widgets/actions/runs/7101/job/1"},
  {id: 931, name: "build", app: {id: 4242, slug: "ext-ci"}, check_suite: {id: 2}, status: "completed", conclusion: "failure",
  started_at: "2026-12-13T08:44:00Z", completed_at: "2026-12-13T08:45:00Z"}]')"
run "rollup: one name with a failed and a cancelled check" 'gh pr merge 42 --squash' 2
assert_contains "failed and cancelled under one name -> the failure is listed" "$ERR" "Failing checks: build"
assert_contains "failed and cancelled under one name -> the cancel is listed" "$ERR" "a cancelled check holds until a run of it passes): build"

scenario none none ci-superseded-full-success green
checks "$(jq -c '.check_runs |= (map(if .id == 902 then .started_at = "2026-10-14T10:00:00Z" | .conclusion = "failure" else .started_at = "2026-10-14T10:20:00Z" end)
  + [.[] | select(.id == 902) | .id = 900 | .started_at = "2026-10-14T10:10:00Z"]) | .check_runs' "$FIX/checks.json")"
run "rollup: the CI Status replacement takes the full run's highest-id check" 'gh pr merge 42 --squash' 2
assert_contains "replacement by id -> the full run's failure" "$ERR" "Failing checks: ci-status"

scenario none none green green
checks "$(run_ga '[{"id":905,"name":"Merge","conclusion":"failure","started_at":"2026-10-14T10:30:00Z"},
  {"id":901,"name":"build","conclusion":"failure","started_at":"2026-10-14T10:00:00Z"},
  {"id":902,"name":"lint","conclusion":"success","started_at":"2026-10-14T10:00:00Z"}]')"
run "rollup: an ignored check never reaches the rule" 'gh pr merge 42 --squash' 2
assert_eq "ignored check -> only build fails" "Failing checks: build" "$(grep 'Failing checks:' <<<"$ERR")"

NO_RULE="$TEST_TMPDIR/no-rule"
mkdir -p "$NO_RULE"
ln -sf "$HOOK_DIR/abort-boundary.sh" "$HOOK_DIR"/hook-*.sh "$HOOK_DIR/merge-hold-labels.json" "$HOOK_DIR/yaml-subset.awk" \
  "$HOOK_DIR/pr-verify-run.jq" "$HOOK_DIR/merge-readiness-checks.jq" "$HOOK_DIR/merge-readiness.sh" "$HOOK_DIR/merge-readiness-target.sh" "$HOOK_DIR/merge-readiness-threads.sh" "$HOOK_DIR/merge-readiness-binding.sh" "$HOOK_DIR/merge-guard-holds.sh" "$HOOK_DIR/gh.sh" \
  "$HOOK_DIR/gh-reads.sh" "$HOOK_DIR/resolve-convention-home.sh" "$HOOK" "$NO_RULE/"
scenario none none green green
OUT=$(env PATH="$BIN:$PATH" FAKE_GH_DIR="$FIX" bash "$NO_RULE/merge-readiness.sh" acme/widgets 42 2>&1)
RC=$?
assert_exit "rollup: a missing rule file is unchecked, never READY" 3 "$RC"
assert_contains "missing rule -> names the file" "$OUT" "check-rollup.jq"
HOOK_SAVED="$HOOK"
HOOK="$NO_RULE/merge-guard.sh"
run "rollup: the hook without its rule file runs unchecked" 'gh pr merge 42 --squash' 0
assert_contains "missing rule, hook -> says it runs unchecked" "$OUT" "will run unchecked"
assert_contains "missing rule, hook -> names the file" "$OUT" "check-rollup.jq"
HOOK="$HOOK_SAVED"
NO_POLICY="$TEST_TMPDIR/no-policy"
mkdir -p "$NO_POLICY"
ln -sf "$NO_RULE"/* "$HOOK_DIR/check-rollup.jq" "$NO_POLICY/"
rm -f "$NO_POLICY/merge-readiness-checks.jq"
scenario none none green green
OUT=$(env PATH="$BIN:$PATH" FAKE_GH_DIR="$FIX" bash "$NO_POLICY/merge-readiness.sh" acme/widgets 42 2>&1)
assert_exit "rollup: a missing check-run policy file is unchecked, never READY" 3 "$?"
assert_contains "missing policy -> names the file" "$OUT" "merge-readiness-checks.jq"

echo
echo "merge-guard-b: $PASS passed, $FAIL failed"
((FAIL == 0))
