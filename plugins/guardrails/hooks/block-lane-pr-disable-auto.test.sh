#!/usr/bin/env bash

# shellcheck disable=SC2016  # command strings are literal test input, never expanded here
# test-scope: plugins/guardrails/hooks/hooks.json plugins/guardrails/.claude-plugin/plugin.json
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GUARD_UNDER_TEST="$HOOK_DIR/block-lane-pr-disable-auto.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
unset CLAUDE_PLUGIN_OPTION_BLOCK_LANE_PR_DISABLE_AUTO_ENABLED GH_REPO GH_HOST

BIN="$TEST_TMPDIR/bin"
CALLS="$TEST_TMPDIR/calls"
mkdir -p "$BIN"

cat >"$BIN/gh" <<'FAKE'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FAKE_GH_CALLS"
[[ "${2-}" == -i ]] && set -- "$1" "${@:3}"
if [[ -n "${FAKE_GH_FAIL:-}" ]]; then
  echo "gh: Could not resolve to a PullRequest (HTTP 404)" >&2
  exit 1
fi
case "$1 $2" in
"pr view") printf '%s\n' "$FAKE_GH_AUTHOR" ;;
"api graphql")
  t=User
  [[ "$FAKE_GH_AUTHOR" == app/* ]] && t=Bot
  printf 'acme/widgets#42 %s %s\n' "${FAKE_GH_AUTHOR#app/}" "$t"
  ;;
*) exit 3 ;;
esac
FAKE
chmod +x "$BIN/gh"

LANE='app/acme-lanes'
OTHER='octocat'
REASON_LANE='was opened by the lanes App (acme-lanes[bot])'

export CLAUDE_PLUGIN_OPTION_BLOCK_LANE_PR_DISABLE_AUTO_APP='acme-lanes[bot]'
REASON_HOLD='hold it with the do-not-merge label instead'
REASON_UNREAD='could not tell which pull request this auto-merge disable targets'

check() {
  local label="$1" expected="$2" author="$3" command="$4" needle="${5-}" via
  shift 4
  (($#)) && shift
  for via in direct dispatched; do
    : >"$CALLS"
    guard_invoke --via "$via" --command "$command" -- \
      PATH="$BIN:$PATH" FAKE_GH_CALLS="$CALLS" FAKE_GH_AUTHOR="$author" "$@"
    assert_exit "$label ($via)" "$expected" "$GUARD_RC"
    [[ -z "$needle" ]] || assert_contains "$label ($via): reason" "$GUARD_ERR" "$needle"
  done
}
calls() { cat "$CALLS" 2>/dev/null; }

check "--disable-auto on a lanes App PR" 2 "$LANE" 'gh pr merge 42 -R acme/widgets --disable-auto' "$REASON_LANE"
assert_contains "lanes PR: names the do-not-merge hold" "$GUARD_ERR" "$REASON_HOLD"
assert_contains "lanes PR: gives the label command" "$GUARD_ERR" "gh pr edit 42 -R acme/widgets --add-label do-not-merge"
assert_contains "lanes PR: says the lane re-arms it" "$GUARD_ERR" "re-arms the pull request by itself when the label comes off"
assert_contains "lanes PR: names the user's escape" "$GUARD_ERR" "block_lane_pr_disable_auto_enabled"
assert_eq "lanes PR: one author read" "pr view 42 -R acme/widgets --json author --jq .author.login" "$(calls)"
check "a [bot] login from REST is read the same" 2 'acme-lanes[bot]' 'gh pr merge 42 -R acme/widgets --disable-auto' "$REASON_LANE"
check "a timeout-wrapped disable on a lanes App PR" 2 "$LANE" 'timeout 60 gh pr merge 42 -R acme/widgets --disable-auto' "$REASON_LANE"
check "a timeout-wrapped disable on another author's PR" 0 "$OTHER" 'timeout 60 gh pr merge 42 -R acme/widgets --disable-auto'
check "-R before merge" 2 "$LANE" 'gh pr -R acme/widgets merge 42 --disable-auto' "$REASON_LANE"
check "a PR URL" 2 "$LANE" 'gh pr merge https://github.com/acme/widgets/pull/42 --disable-auto' "$REASON_LANE"
check "after an env prefix and in a chain" 2 "$LANE" 'git fetch && GH_PROMPT_DISABLED=1 gh pr merge 42 -R acme/widgets --disable-auto' "$REASON_LANE"
check "--disable-auto=true" 2 "$LANE" 'gh pr merge 42 -R acme/widgets --disable-auto=true' "$REASON_LANE"
check "a dangling -R before the disable does not hang the guard" 2 "$LANE" 'gh pr -R; gh pr merge 42 -R acme/widgets --disable-auto' "$REASON_LANE"
check "GraphQL with -X POST before the endpoint" 2 "$LANE" \
  'gh api -X POST graphql -f query='"'"'mutation($id:ID!){disablePullRequestAutoMerge(input:{pullRequestId:$id}){clientMutationId}}'"'"' -f id=PR_kwDOabc' "$REASON_LANE"
check "no -R, no directory change" 2 "$LANE" 'gh pr merge 42 --disable-auto' "$REASON_LANE"
check "GraphQL disablePullRequestAutoMerge" 2 "$LANE" \
  'gh api graphql -f query='"'"'mutation($id:ID!){disablePullRequestAutoMerge(input:{pullRequestId:$id}){clientMutationId}}'"'"' -f id=PR_kwDOabc' "$REASON_LANE"
assert_contains "GraphQL: the node is read" "$(calls)" "id=PR_kwDOabc"
check "GraphQL inline id" 2 "$LANE" \
  'gh api graphql -f query='"'"'mutation{disablePullRequestAutoMerge(input:{pullRequestId:"PR_kwDOabc"}){clientMutationId}}'"'"'' "$REASON_LANE"

check "--disable-auto on another author's PR" 0 "$OTHER" 'gh pr merge 42 -R acme/widgets --disable-auto'
assert_eq "other author: no stderr" "" "$GUARD_ERR"
check "GraphQL on another author's PR" 0 "$OTHER" \
  'gh api graphql -f query='"'"'mutation($id:ID!){disablePullRequestAutoMerge(input:{pullRequestId:$id}){clientMutationId}}'"'"' -f id=PR_kwDOabc'

check "a PR number from a variable" 2 "$OTHER" 'gh pr merge "$N" -R acme/widgets --disable-auto' "$REASON_UNREAD"
assert_eq "variable target: gh is never asked" "" "$(calls)"
check "a repo from a variable" 2 "$OTHER" 'gh pr merge 42 -R "$REPO" --disable-auto' "$REASON_UNREAD"
check "a PR number from \$(...)" 2 "$OTHER" 'gh pr merge "$(gh pr list --json number -q .[0].number)" -R acme/widgets --disable-auto' "$REASON_UNREAD"
check "a backtick" 2 "$OTHER" 'gh pr merge `echo 42` -R acme/widgets --disable-auto' "$REASON_UNREAD"
check "no PR number" 2 "$OTHER" 'gh pr merge --disable-auto' "$REASON_UNREAD"

LOOP='for n in 21813 21814 21815 21816 21818; do gh pr merge $n -R acme/widgets --disable-auto; done'
check "a literal for-list on other authors' PRs" 0 "$OTHER" "$LOOP"
assert_eq "for-list: each PR's author read" 5 "$(grep -c '^pr view 2181[3-8] -R acme/widgets' <<<"$(calls)")"
check "a literal for-list holding a lanes App PR" 2 "$LANE" "$LOOP" "$REASON_LANE"
check "a for-list over repositories" 2 "$LANE" 'for r in acme/a acme/b; do gh pr merge 42 -R "$r" --disable-auto; done' "$REASON_LANE"
check "a for-list rebound by printf with an escaped -v" 2 "$OTHER" 'for n in 1; do printf \-v n %s 4242; gh pr merge $n -R acme/widgets --disable-auto; done' "$REASON_UNREAD"
check "a for-list whose variable the body reads in" 2 "$OTHER" 'for n in 1 2; do read -r n; gh pr merge $n -R acme/widgets --disable-auto; done' "$REASON_UNREAD"
check "a for-list whose variable is set again" 2 "$OTHER" 'for n in 1 2; do n=3; gh pr merge $n -R acme/widgets --disable-auto; done' "$REASON_UNREAD"
check "a for-list of quoted words" 2 "$OTHER" "for n in '42'; do gh pr merge \$n -R acme/widgets --disable-auto; done" "$REASON_UNREAD"
check "a for-list of globs" 2 "$OTHER" 'for n in *; do gh pr merge $n -R acme/widgets --disable-auto; done' "$REASON_UNREAD"
check "a for-list piped, used after the loop" 2 "$OTHER" 'for n in 1; do :; done | cat; gh pr merge $n -R acme/widgets --disable-auto' "$REASON_UNREAD"
check "a for-list only one branch runs" 2 "$OTHER" 'if x; then for n in 1; do :; done; fi; gh pr merge $n -R acme/widgets --disable-auto' "$REASON_UNREAD"
check "a variable used before its for-list" 2 "$OTHER" 'gh pr merge $n -R acme/widgets --disable-auto; for n in 1; do :; done' "$REASON_UNREAD"
check "a for-list beside eval" 2 "$OTHER" 'eval "$X"; for n in 1; do gh pr merge $n -R acme/widgets --disable-auto; done' "$REASON_UNREAD"

check "a single-quoted backtick in a disable's subject" 0 "$OTHER" "gh pr merge 42 -R acme/widgets --disable-auto --subject 'see \`notes\`'"
check "an escaped backtick in a disable's body" 0 "$OTHER" 'gh pr merge 42 -R acme/widgets --disable-auto --body "see \`notes\`"'
check "a backtick in a bash -c disable" 2 "$OTHER" "bash -c 'gh pr merge \`echo 42\` -R acme/widgets --disable-auto'" "$REASON_UNREAD"
check "a backtick in a perl -e disable" 2 "$OTHER" "perl -e 'print \`gh pr merge 42 -R acme/widgets --disable-auto\`'" "$REASON_UNREAD"
check "a backtick in a ruby -e disable" 2 "$OTHER" "ruby -e 'puts \`gh pr merge 42 -R acme/widgets --disable-auto\`'" "$REASON_UNREAD"
check "a backtick in a timeout-wrapped bash -c disable" 2 "$OTHER" "timeout 5 bash -c 'gh pr merge \`echo 42\` -R acme/widgets --disable-auto'" "$REASON_UNREAD"
check "a backtick in a nice-wrapped bash -c disable" 2 "$OTHER" "nice -n 5 bash -c 'gh pr merge \`echo 42\` -R acme/widgets --disable-auto'" "$REASON_UNREAD"
check "a backtick behind stacked wrappers" 2 "$OTHER" "nohup stdbuf -o L timeout -s KILL 5 sh -c 'gh pr merge \`echo 42\` -R acme/widgets --disable-auto'" "$REASON_UNREAD"
check "a backtick in a php -r disable" 2 "$OTHER" "php -r 'echo \`gh pr merge 42 -R acme/widgets --disable-auto\`;'" "$REASON_UNREAD"
check "a backtick inside double quotes near a disable" 2 "$OTHER" 'gh pr merge 42 -R acme/widgets --disable-auto --body "`cat notes`"' "$REASON_UNREAD"
check "a gh pr subcommand from a variable" 2 "$OTHER" 'gh pr $VERB 42 -R acme/widgets --disable-auto' "$REASON_UNREAD"
check "no -R after a cd" 2 "$OTHER" 'cd ../other && gh pr merge 42 --disable-auto' "could not tell which repository"
check "no -R with GH_REPO" 2 "$OTHER" 'GH_REPO=acme/other gh pr merge 42 --disable-auto' "could not tell which repository"
check "GraphQL id from a variable" 2 "$OTHER" \
  'gh api graphql -f query='"'"'mutation($id:ID!){disablePullRequestAutoMerge(input:{pullRequestId:$id}){clientMutationId}}'"'"' -f id="$ID"' "$REASON_UNREAD"
check "GraphQL with two ids" 2 "$OTHER" \
  'gh api graphql -f query='"'"'mutation($id:ID!){disablePullRequestAutoMerge(input:{pullRequestId:$id}){clientMutationId}}'"'"' -f id=PR_a -f other=PR_b' "$REASON_UNREAD"
check "an author read that fails" 2 "$OTHER" 'gh pr merge 42 -R acme/widgets --disable-auto' "could not read the author" FAKE_GH_FAIL=1

check "--disable-auto=false" 0 "$LANE" 'gh pr merge 42 -R acme/widgets --disable-auto=false'
assert_eq "--disable-auto=false: gh is never asked" "" "$(calls)"
check "a merge without --disable-auto" 0 "$LANE" 'gh pr merge 42 -R acme/widgets --auto --squash'
assert_eq "no disable: gh is never asked" "" "$(calls)"
check "the flag named in prose" 0 "$LANE" 'echo "never run gh pr merge --disable-auto on a lanes PR"'
assert_eq "prose: gh is never asked" "" "$(calls)"
check "the kill switch" 0 "$LANE" 'gh pr merge 42 -R acme/widgets --disable-auto' "" CLAUDE_PLUGIN_OPTION_BLOCK_LANE_PR_DISABLE_AUTO_ENABLED=false
for via in direct dispatched; do
  guard_invoke --via "$via" --tool PowerShell --command 'gh pr merge 42 -R acme/widgets --disable-auto' -- \
    PATH="$BIN:$PATH" FAKE_GH_CALLS="$CALLS" FAKE_GH_AUTHOR="$LANE"
  assert_exit "the PowerShell tool is not matched ($via)" 0 "$GUARD_RC"
done

check "an app/ slug in any case names the same App" 2 "$LANE" 'gh pr merge 42 -R acme/widgets --disable-auto' "$REASON_LANE" CLAUDE_PLUGIN_OPTION_BLOCK_LANE_PR_DISABLE_AUTO_APP=app/ACME-Lanes
UNSET=CLAUDE_PLUGIN_OPTION_BLOCK_LANE_PR_DISABLE_AUTO_APP=
REASON_UNSET='opened by a GitHub App, and block_lane_pr_disable_auto_app is unset'
check "unset: an App author is blocked" 2 'app/dependabot' 'gh pr merge 42 -R acme/widgets --disable-auto' "$REASON_UNSET" "$UNSET"
check "unset: a [bot] login is blocked" 2 'dependabot[bot]' 'gh pr merge 42 -R acme/widgets --disable-auto' "$REASON_UNSET" "$UNSET"
check "unset: a GraphQL Bot author is blocked" 2 'app/dependabot' \
  'gh api graphql -f query='"'"'mutation{disablePullRequestAutoMerge(input:{pullRequestId:"PR_kw1"}){clientMutationId}}'"'"'' "$REASON_UNSET" "$UNSET"
check "unset: a person's PR passes" 0 "$OTHER" 'gh pr merge 42 -R acme/widgets --disable-auto' "" "$UNSET"
check "unset: a person's PR through GraphQL passes" 0 "$OTHER" \
  'gh api graphql -f query='"'"'mutation{disablePullRequestAutoMerge(input:{pullRequestId:"PR_kw1"}){clientMutationId}}'"'"'' "" "$UNSET"
check "unset: an author read that fails is blocked" 2 "$OTHER" 'gh pr merge 42 -R acme/widgets --disable-auto' "could not read the author" "$UNSET" FAKE_GH_FAIL=1
check "unset: an unreadable target is blocked" 2 "$OTHER" 'gh pr merge "$N" -R acme/widgets --disable-auto' "$REASON_UNREAD" "$UNSET"
check "set: the matching App login is blocked" 2 "$LANE" 'gh pr merge 42 -R acme/widgets --disable-auto' "$REASON_LANE"
check "set: another App passes" 0 'app/dependabot' 'gh pr merge 42 -R acme/widgets --disable-auto'

SEAM_STATE="$TEST_TMPDIR/seam-state"
GQL='gh api graphql -f query='"'"'mutation($id:ID!){disablePullRequestAutoMerge(input:{pullRequestId:$id}){clientMutationId}}'"'"' -f id=PR_kwDOabc'
check "outside CI, the author read goes through gh-reads" 0 "$OTHER" "$GQL" "" RUNNER_TEMP= XDG_STATE_HOME="$SEAM_STATE"
assert_contains "outside CI: gh-reads adds -i to the read" "$(calls)" "api -i graphql"
assert_contains "outside CI: the call log names the hook" "$(cut -f2 "$SEAM_STATE/source-control/gh-calls.v1.log")" block-lane-pr-disable-auto
for p in core graphql search code_search; do printf '%s test\n' "$(($(date -u +%s) + 600))" >"$SEAM_STATE/source-control/cooldown-$p"; done
check "a live GitHub cool-down still blocks, as a rate limit to retry later" 2 "$OTHER" "$GQL" \
  "GitHub rate limit, retry after the cool-down" RUNNER_TEMP= XDG_STATE_HOME="$SEAM_STATE"
assert_eq "a live cool-down: gh is never asked" "" "$(calls)"

report
