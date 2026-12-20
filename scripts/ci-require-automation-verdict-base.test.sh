#!/usr/bin/env bash
# test-scope: .github/workflows/pr-require-checks.yml automation.json scripts/ci-require-automation-verdict.sh .github/scripts/pr-pipeline/lib-verdict.sh .github/scripts/pr-pipeline/dependabot-policy.mjs .github/scripts/pr-pipeline/fixtures/pr-21065.json .github/scripts/pr-pipeline/fixtures/telemetry-49929971609.jsonl scripts/fixtures/ci-automation-verdict/workflow-runs-rerun-empty-prs.json scripts/fixtures/ci-automation-verdict/workflow-runs-on-pull-request-review.json scripts/fixtures/ci-automation-verdict/check-runs-review-publish-verdict.json
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/ci-require-automation-verdict-test-lib.sh
. "$ROOT/scripts/lib/ci-require-automation-verdict-test-lib.sh"

if [[ "$step" == *"EVENT_BASE_REF: \${{ github.event.pull_request.base.ref || github.event.merge_group.base_ref }}"* ]] &&
  grep -qxF '            /.github/scripts/pr-pipeline/lib-verdict.sh' "$WORKFLOW"; then
  ok "the step passes the event's base and checks out lib-verdict.sh"
else
  fail "the step does not pass the base branch or check out lib-verdict.sh"
fi
CLEAR="If #42 has no 'do-not-merge' hold, start a review of the current base on this head by closing and reopening #42 or by adding and then removing that label; a held pull request is reviewed once its hold is lifted under the hold rules. Then re-run CI Status."
for event in pull_request merge_group; do
  run_case "a review of the current base passes on $event" 0 "$event" "$GOOD_RUN" \
    "passed (https://github.com/o/r/actions/runs/10) for base branch 'main'"
  CASE_RECORDED_BASE="release/next" run_case "a review of an earlier base fails closed on $event and says how to clear it" 1 "$event" "$GOOD_RUN" \
    "reviewed #42 against 'release/next', and its base branch is now 'main'; refusing merge. $CLEAR"
  CASE_RECORDED_BASE="~none" run_case "a review that records no base fails closed on $event" 1 "$event" "$GOOD_RUN" \
    "does not record the base branch it reviewed; refusing merge. $CLEAR"
  CASE_RECORDED_BASE="main release/next" run_case "a review that records two bases fails closed on $event" 1 "$event" "$GOOD_RUN" \
    "records more than one base branch"
  CASE_FAIL=telemetry run_case "a review with no readable telemetry fails closed on $event" 1 "$event" "$GOOD_RUN" \
    "has no readable telemetry naming the base branch it reviewed; refusing merge. Re-run CI Status. If the telemetry stays unreadable: If #42 has no 'do-not-merge' hold"
  CASE_BASE_REF="" run_case "an unreadable base branch fails closed on $event" 1 "$event" "$GOOD_RUN" \
    "could not be checked against #42's base branch, which this run could not read; refusing merge. Re-run CI Status."
done
CASE_LIVE_BASE="release/next" run_case "a re-run whose event carries an earlier base fails closed" 1 pull_request "$GOOD_RUN" \
  "this CI Status run is for base branch 'main', and #42's base branch is now 'release/next'; refusing merge. Re-run the newest CI Status run of #42."
CASE_BASE_REF="refs/heads/release/next" CASE_LIVE_BASE="main" CASE_RECORDED_BASE="main" run_case "a run whose event carries a newer base than the API reports fails closed" 1 pull_request "$GOOD_RUN" \
  "this CI Status run is for base branch 'release/next', and #42's base branch is now 'main'"
CASE_FAIL=pull run_case "a pull request run that cannot read the current base fails closed" 1 pull_request "$GOOD_RUN" \
  "could not be checked against #42's base branch, which this run could not read; refusing merge. Re-run CI Status."
CASE_LIVE_BASE="release/next" run_case "a merge group checks the merge group's base" 0 merge_group "$GOOD_RUN" \
  "for base branch 'main'"
CASE_BASE_REF="refs/heads/release/next" CASE_RECORDED_BASE="release/next" run_case "a merge group on another base passes for a review of that base" 0 merge_group "$GOOD_RUN" \
  "for base branch 'release/next'"
TWIN_RUNS="$(captured_review_variants 15:505:pull_request:completed:success 25:525:pull_request_target:completed:success | jq -c --arg sha "$HEAD" '.workflow_runs[] |= (.head_sha = $sha | .head_repository.full_name = "o/r" | .pull_requests = [{"number": 42}] | .referenced_workflows = [{"path":"melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main","ref":"refs/heads/main"}])')"
CASE_BASE_BY_RUN='{"15":"release/next","25":"main"}' CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"525":{"check_runs":[]}}' run_case "a twin review of an earlier base fails closed when the latest run reviewed the current one" 1 merge_group "$TWIN_RUNS" \
  "runs/15) reviewed #42 against 'release/next'"
CASE_BASE_BY_RUN='{"15":"main","25":"release/next"}' CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"525":{"check_runs":[]}}' run_case "a twin review of the current base passes when the latest run reviewed an earlier one" 0 merge_group "$TWIN_RUNS" \
  "Publish Pipeline Verdict passed"
NO_LIB_BASE="$TMP_ROOT/no-lib-base"
mkdir -p "$NO_LIB_BASE/scripts"
cp "$ROOT/scripts/ci-require-automation-verdict.sh" "$NO_LIB_BASE/scripts/ci-require-automation-verdict.sh"
CASE_BASE="$NO_LIB_BASE" run_case "a checkout without lib-verdict.sh fails closed and asks for a new run" 1 pull_request "$GOOD_RUN" \
  "is not in this run's checkout, which predates CI Status's base check; start a new CI Status run"

newer_run() {
  jq -c --arg status "$2" --argjson conclusion "$3" '.workflow_runs += [.workflow_runs[0] | .id = 99999999999999 | .status = $status | .conclusion = $conclusion]' <<<"$1"
}
exempt_case() {
  case "$1" in
    dependabot)
      CASE_AUTHOR="dependabot[bot]" CASE_PULL_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' run_case "$1: $2" "${@:3}"
      ;;
    *)
      CASE_AUTHOR="melodic-release[bot]" CASE_PULL_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_FILES="$RELEASE_FILES_VALID" CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" run_case "$1: $2" "${@:3}"
      ;;
  esac
}
for author in dependabot release; do
  for event in pull_request merge_group; do
    for status in queued in_progress; do
      CASE_CHECKS="$FAILED_CHECKS" exempt_case "$author" "a failed review still counts on $event while a newer run is $status" 1 "$event" "$(newer_run "$FAILED_RUN" "$status" null)" \
        "conclusion='failure'"
      exempt_case "$author" "a cancelled review still counts on $event while a newer run is $status" 1 "$event" "$(newer_run "$CANCELLED_RUN" "$status" null)" \
        "completed with conclusion 'cancelled'"
      exempt_case "$author" "a passing review still counts on $event while a newer run is $status" 0 "$event" "$(newer_run "$GOOD_RUN" "$status" null)" \
        "Publish Pipeline Verdict passed"
      CASE_RECORDED_BASE="release/next" exempt_case "$author" "a passing review of an earlier base fails closed on $event while a newer run is $status" 1 "$event" "$(newer_run "$GOOD_RUN" "$status" null)" \
        "reviewed #42 against 'release/next'"
      exempt_case "$author" "a first review that is $status does not block on $event" 0 "$event" "$(jq -c --arg status "$status" '.workflow_runs[].status = $status' <<<"$PENDING_RUN")" \
        "not blocking on in-progress"
    done
  done
done

test_harness::report
