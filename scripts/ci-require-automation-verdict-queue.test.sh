#!/usr/bin/env bash
# test-scope: .github/workflows/pr-require-checks.yml automation.json scripts/ci-require-automation-verdict.sh .github/scripts/pr-pipeline/lib-verdict.sh .github/scripts/pr-pipeline/dependabot-policy.mjs .github/scripts/pr-pipeline/fixtures/pr-21065.json .github/scripts/pr-pipeline/fixtures/telemetry-49929971609.jsonl scripts/fixtures/ci-automation-verdict/merge-queue-entries.json scripts/fixtures/ci-automation-verdict/workflow-runs-rerun-empty-prs.json scripts/fixtures/ci-automation-verdict/workflow-runs-on-pull-request-review.json scripts/fixtures/ci-automation-verdict/check-runs-review-publish-verdict.json
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/ci-require-automation-verdict-test-lib.sh
. "$ROOT/scripts/lib/ci-require-automation-verdict-test-lib.sh"

QUEUE_FIXTURE="$FIXTURES/merge-queue-entries.json"
PR1=22824
PR2=22825
PR3=22826
SHA1="1111111111111111111111111111111111111111"
SHA2="2222222222222222222222222222222222222222"
SHA3="3333333333333333333333333333333333333333"
REF_POS2="refs/heads/gh-readonly-queue/main/pr-${PR2}-${BASE}"

QUEUE_THREE="$(<"$QUEUE_FIXTURE")"
QUEUE_UNORDERED="$(jq -c '.data.repository.mergeQueue.entries.nodes |= [.[1], .[2], .[0]]' "$QUEUE_FIXTURE")"
QUEUE_TRUNCATED="$(jq -c '.data.repository.mergeQueue.entries.totalCount = 4' "$QUEUE_FIXTURE")"
QUEUE_MISSING_OWN="$(jq -c --argjson own "$PR2" '.data.repository.mergeQueue.entries.nodes |= map(select(.pullRequest.number != $own)) | .data.repository.mergeQueue.entries.totalCount = (.data.repository.mergeQueue.entries.nodes | length)' "$QUEUE_FIXTURE")"
QUEUE_DUP_OWN="$(jq -c '.data.repository.mergeQueue.entries.nodes += [.data.repository.mergeQueue.entries.nodes[1] | .position = 4] | .data.repository.mergeQueue.entries.totalCount = (.data.repository.mergeQueue.entries.nodes | length)' "$QUEUE_FIXTURE")"
QUEUE_NON_INT_POS="$(jq -c '.data.repository.mergeQueue.entries.nodes[0].position = 1.5' "$QUEUE_FIXTURE")"
QUEUE_NULL='{"data":{"repository":{"mergeQueue":null}}}'
QUEUE_ERRORS="$(jq -c '. + {errors: [{message: "partial failure"}]}' "$QUEUE_FIXTURE")"

make_pull_meta() {
  jq -nc --arg sha "$1" --arg repo "$2" --arg author "$3" --argjson changed "$4" \
    '{head: {sha: $sha, repo: {full_name: $repo}}, user: {login: $author}, changed_files: $changed, base: {ref: "main"}}'
}

make_review_run() {
  jq -nc --argjson id "$1" --argjson suite "$2" --arg sha "$3" --argjson pr "$4" --arg conclusion "$5" --argjson ref_wf "$REF_WF" \
    '{workflow_runs: [{id: $id, check_suite_id: $suite, run_attempt: 1, path: ".github/workflows/on-pull-request-review.yml", head_sha: $sha, head_repository: {full_name: "o/r"}, event: "pull_request", pull_requests: [{number: $pr}], referenced_workflows: $ref_wf, status: "completed", conclusion: $conclusion, html_url: "https://github.com/o/r/actions/runs/\($id)"}]}'
}

PULLS_THREE="$(jq -nc \
  --arg p1 "$PR1" --argjson m1 "$(make_pull_meta "$SHA1" "o/r" "kyle-sexton" 1)" \
  --arg p2 "$PR2" --argjson m2 "$(make_pull_meta "$SHA2" "o/r" "kyle-sexton" 1)" \
  --arg p3 "$PR3" --argjson m3 "$(make_pull_meta "$SHA3" "o/r" "kyle-sexton" 1)" \
  '{($p1): $m1, ($p2): $m2, ($p3): $m3}')"

RUN1_PASS="$(make_review_run 101 5101 "$SHA1" "$PR1" "success")"
RUN1_FAIL="$(make_review_run 101 5101 "$SHA1" "$PR1" "failure")"
RUN2_PASS="$(make_review_run 102 5102 "$SHA2" "$PR2" "success")"
EMPTY_RUNS='{"workflow_runs":[]}'
RUN_PR_MAP="$(jq -nc --arg p1 "$PR1" --arg p2 "$PR2" '{"101": $p1, "102": $p2}')"

CASE_REF="$REF_POS2" CASE_QUEUE="$QUEUE_THREE" CASE_PULLS_BY_PR="$PULLS_THREE" \
  CASE_RUNS_BY_SHA="$(jq -nc --arg s1 "$SHA1" --argjson r1 "$EMPTY_RUNS" --arg s2 "$SHA2" --argjson r2 "$RUN2_PASS" '{($s1): $r1, ($s2): $r2}')" \
  CASE_RUN_PR_MAP="$RUN_PR_MAP" CASE_CHECKS_BY_SUITE='{"5102":'"$GOOD_CHECKS"'}' \
  run_case "HEADGREEN: clean pos 2 fails closed when pos 1 is missing AI review verdict" 1 merge_group "$EMPTY_RUNS" \
  "merge-queue position 1 (upstream PR #${PR1}, ahead of #${PR2} at position 2)"

CASE_REF="$REF_POS2" CASE_QUEUE="$QUEUE_THREE" CASE_PULLS_BY_PR="$PULLS_THREE" \
  CASE_RUNS_BY_SHA="$(jq -nc --arg s1 "$SHA1" --argjson r1 "$RUN1_FAIL" --arg s2 "$SHA2" --argjson r2 "$RUN2_PASS" '{($s1): $r1, ($s2): $r2}')" \
  CASE_RUN_PR_MAP="$RUN_PR_MAP" CASE_CHECKS_BY_SUITE='{"5101":'"$FAILED_CHECKS"',"5102":'"$GOOD_CHECKS"'}' \
  run_case "HEADGREEN: clean pos 2 fails closed when pos 1 has failed AI review verdict" 1 merge_group "$EMPTY_RUNS" \
  "merge-queue position 1 (upstream PR #${PR1}, ahead of #${PR2} at position 2)"

CASE_REF="$REF_POS2" CASE_QUEUE="$QUEUE_THREE" CASE_PULLS_BY_PR="$PULLS_THREE" \
  CASE_RUNS_BY_SHA="$(jq -nc --arg s1 "$SHA1" --argjson r1 "$RUN1_PASS" --arg s2 "$SHA2" --argjson r2 "$RUN2_PASS" '{($s1): $r1, ($s2): $r2}')" \
  CASE_RUN_PR_MAP="$RUN_PR_MAP" CASE_CHECKS_BY_SUITE='{"5101":'"$GOOD_CHECKS"',"5102":'"$GOOD_CHECKS"'}' \
  CASE_BASE_BY_RUN='{"101":"release/old","102":"main"}' \
  run_case "HEADGREEN: clean pos 2 fails closed when pos 1 was reviewed against wrong base branch" 1 merge_group "$EMPTY_RUNS" \
  "merge-queue position 1 (upstream PR #${PR1}, ahead of #${PR2} at position 2)"

PULLS_POS1_FORK="$(jq -c --arg p1 "$PR1" '.[$p1].head.repo.full_name = "evil/r"' <<<"$PULLS_THREE")"
CASE_REF="$REF_POS2" CASE_QUEUE="$QUEUE_THREE" CASE_PULLS_BY_PR="$PULLS_POS1_FORK" \
  CASE_RUNS_BY_SHA="$(jq -nc --arg s2 "$SHA2" --argjson r2 "$RUN2_PASS" '{($s2): $r2}')" \
  CASE_RUN_PR_MAP="$RUN_PR_MAP" CASE_CHECKS_BY_SUITE='{"5102":'"$GOOD_CHECKS"'}' \
  run_case "HEADGREEN: clean pos 2 fails closed when pos 1 is a fork PR" 1 merge_group "$EMPTY_RUNS" \
  "merge-queue position 1 (upstream PR #${PR1}, ahead of #${PR2} at position 2)"

CASE_REF="$REF_POS2" CASE_QUEUE="$QUEUE_THREE" CASE_PULLS_BY_PR="$PULLS_THREE" \
  CASE_RUNS_BY_SHA="$(jq -nc --arg s1 "$SHA1" --argjson r1 "$RUN1_PASS" --arg s2 "$SHA2" --argjson r2 "$EMPTY_RUNS" '{($s1): $r1, ($s2): $r2}')" \
  CASE_RUN_PR_MAP="$RUN_PR_MAP" CASE_CHECKS_BY_SUITE='{"5101":'"$GOOD_CHECKS"'}' \
  run_case "pos 1 passing does not short-circuit when pos 2 lacks AI review verdict" 1 merge_group "$EMPTY_RUNS" \
  "$SHA2: .github/workflows/on-pull-request-review.yml did not complete with success"

CASE_REF="$REF_POS2" CASE_QUEUE="$QUEUE_UNORDERED" CASE_PULLS_BY_PR="$PULLS_THREE" \
  CASE_RUNS_BY_SHA="$(jq -nc --arg s1 "$SHA1" --argjson r1 "$EMPTY_RUNS" --arg s2 "$SHA2" --argjson r2 "$RUN2_PASS" '{($s1): $r1, ($s2): $r2}')" \
  CASE_RUN_PR_MAP="$RUN_PR_MAP" CASE_CHECKS_BY_SUITE='{"5102":'"$GOOD_CHECKS"'}' \
  run_case "unordered queue nodes are evaluated in ascending (position, number) order" 1 merge_group "$EMPTY_RUNS" \
  "merge-queue position 1 (upstream PR #${PR1}, ahead of #${PR2} at position 2)"

CASE_REF="$REF_POS2" CASE_QUEUE="$QUEUE_THREE" CASE_PULLS_BY_PR="$PULLS_THREE" \
  CASE_RUNS_BY_SHA="$(jq -nc --arg s1 "$SHA1" --argjson r1 "$RUN1_PASS" --arg s2 "$SHA2" --argjson r2 "$RUN2_PASS" --arg s3 "$SHA3" --argjson r3 "$EMPTY_RUNS" '{($s1): $r1, ($s2): $r2, ($s3): $r3}')" \
  CASE_RUN_PR_MAP="$RUN_PR_MAP" CASE_CHECKS_BY_SUITE='{"5101":'"$GOOD_CHECKS"',"5102":'"$GOOD_CHECKS"'}' \
  run_case "happy path: pos 1 and pos 2 passing with pos 3 unreviewed passes" 0 merge_group "$EMPTY_RUNS" \
  "Publish Pipeline Verdict passed"
if grep -q "pulls/${PR3}" "$TMP_ROOT/log"; then
  fail "pos 3 (position > own) should not be queried, got: $(cat "$TMP_ROOT/log")"
else
  ok "pos 3 (position > own) is strictly ignored"
fi

PULLS_POS1_DEP="$(jq -c --arg p1 "$PR1" '.[$p1].user.login = "dependabot[bot]"' <<<"$PULLS_THREE")"
DEP_COMMITS_POS1="$(jq -c --arg sha "$SHA1" '.[0].sha = $sha' <<<"$DEP_COMMITS_AUTO")"
CASE_REF="$REF_POS2" CASE_QUEUE="$QUEUE_THREE" CASE_PULLS_BY_PR="$PULLS_POS1_DEP" \
  CASE_PR_DETAIL="$DEP_PR_AUTO" CASE_COMMITS="$DEP_COMMITS_POS1" CASE_FILES='[{"filename":"package-lock.json"}]' \
  CASE_RUNS_BY_SHA="$(jq -nc --arg s1 "$SHA1" --argjson r1 "$EMPTY_RUNS" --arg s2 "$SHA2" --argjson r2 "$RUN2_PASS" '{($s1): $r1, ($s2): $r2}')" \
  CASE_RUN_PR_MAP="$RUN_PR_MAP" CASE_CHECKS_BY_SUITE='{"5102":'"$GOOD_CHECKS"'}' \
  run_case "happy path: pos 1 verified Dependabot auto-tier and pos 2 passing passes" 0 merge_group "$EMPTY_RUNS" \
  "Publish Pipeline Verdict passed"

CASE_REF="$REF_POS2" CASE_QUEUE="$QUEUE_TRUNCATED" run_case "truncated mergeQueue (totalCount != nodes.length) fails closed" 1 merge_group "$EMPTY_RUNS" \
  "could not validate the merge queue"
CASE_REF="$REF_POS2" CASE_QUEUE="$QUEUE_MISSING_OWN" run_case "mergeQueue missing own PR fails closed" 1 merge_group "$EMPTY_RUNS" \
  "could not validate the merge queue"
CASE_REF="$REF_POS2" CASE_QUEUE="$QUEUE_DUP_OWN" run_case "mergeQueue with duplicate own PR fails closed" 1 merge_group "$EMPTY_RUNS" \
  "could not validate the merge queue"
CASE_REF="$REF_POS2" CASE_QUEUE="$QUEUE_NON_INT_POS" run_case "mergeQueue with non-integer position fails closed" 1 merge_group "$EMPTY_RUNS" \
  "could not validate the merge queue"
CASE_REF="$REF_POS2" CASE_QUEUE="$QUEUE_NULL" run_case "null mergeQueue fails closed" 1 merge_group "$EMPTY_RUNS" \
  "could not validate the merge queue"
CASE_REF="$REF_POS2" CASE_QUEUE="$QUEUE_ERRORS" run_case "mergeQueue GraphQL errors fail closed" 1 merge_group "$EMPTY_RUNS" \
  "could not validate the merge queue"
CASE_REF="$REF_POS2" CASE_FAIL=queue run_case "unreadable mergeQueue fails closed" 1 merge_group "$EMPTY_RUNS" \
  "could not read the merge queue"

test_harness::report
