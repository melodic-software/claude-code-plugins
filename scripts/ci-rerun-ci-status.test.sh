#!/usr/bin/env bash
# test-scope: .github/workflows/pr-dispatch-feedback.yml .github/scripts/pr-dispatch-feedback/rerun-ci-status.sh .github/scripts/pr-merge/merge-holds.mjs .github/scripts/pr-verify/fixtures/status-api.json plugins/guardrails/hooks/fixtures/pr-require-checks-jobs.json plugins/guardrails/hooks/fixtures/pr-require-checks-runs.json .github/actions/check-trusted-trigger/fixtures/api-pull-42.json
# test-scope: .github/actions/check-kill-switch/* .github/actions/check-trusted-trigger/* .github/actions/log-api-budget/*
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/pr-dispatch-feedback.yml"
FIND_SCRIPT=.github/scripts/pr-dispatch-feedback/rerun-ci-status.sh

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

step_of() {
  awk -v name="      - name: $1" '$0 == name { on = 1; print; next }
    on && /^      - / { exit }
    on && /^  [a-z]/ { exit }
    on { print }' "$WORKFLOW"
}
body_of() {
  awk '/^        run: \|$/ { on = 1; next }
    on && /^          / { print substr($0, 11); next }
    on && /^[[:blank:]]*$/ { print ""; next }
    on { exit }' <<<"$1" >"$2"
}
NAME='Find the ci-status to re-run'
step="$(step_of "$NAME")"
record_step="$(step_of 'Record the re-run')"
rerun_step="$(step_of 'Re-run ci-status')"
body_of "$rerun_step" "$TMP_ROOT/rerun.sh"

if [[ ! -s "$ROOT/$FIND_SCRIPT" || ! -s "$TMP_ROOT/rerun.sh" ]]; then
  fail "no $FIND_SCRIPT, or no 'Re-run ci-status' step with a run: | body in $WORKFLOW"
  test_harness::report
  exit 1
fi
if [[ "$step"$'\n' == *$'\n'"        run: bash .base/$FIND_SCRIPT"$'\n'* ]]; then
  ok "the find step runs the default branch's find script"
else
  fail "the find step does not run .base/$FIND_SCRIPT"
fi
# shellcheck disable=SC2016 # the ${{ }} text is workflow source, not shell
for env in 'HEAD_SHA: ${{ needs.post-verify-notes.outputs.verdict-head || github.event.workflow_run.head_sha }}' \
  'PR_NUMBER: ${{ needs.post-verify-notes.outputs.verdict-pr || github.event.workflow_run.pull_requests[0].number }}' \
  'LANE_PATH: ${{ github.event.workflow_run.path }}' 'LANE_DONE_AT: ${{ github.event.workflow_run.updated_at }}' "POLL_LIMIT_SECONDS: '600'" "RATE_WAIT_SECONDS: '720'" \
  'REVIEW_ATTEMPT: ${{ github.event.workflow_run.run_attempt }}' 'REVIEW_RERUNNER_ID: ${{ github.event.workflow_run.triggering_actor.id }}' \
  'TRUSTED_ACTORS: ${{ steps.standards.outputs.path }}/components/trusted-actors/trusted-actors.json' \
  'REVIEW_RUN_ID: ${{ github.event.workflow_run.id }}' 'DEFAULT_BRANCH: ${{ github.event.repository.default_branch }}' \
  'RECONCILER_WORKFLOW: .github/workflows/maintenance-reconcile-lost-runs.yml' \
  'RECONCILER_RECORD: .base/.github/actions/check-trusted-trigger/reconciler-record.mjs' \
  'LANES_PROCEED: ${{ steps.kill.outputs.proceed }}' 'APP_SENDER_ID: ${{ vars.AUTOMATION_LANES_APP_SENDER_ID }}'; do
  if [[ "$step" == *"$env"* ]]; then ok "step env carries $env"; else fail "step env lacks $env"; fi
done
job="$(awk '/^  rerun-ci-status:$/ { on = 1; next } on && /^  [a-z]/ { exit } on { print }' "$WORKFLOW")"
if [[ "$job" == *$'    permissions:\n      contents: read\n      actions: write\n      pull-requests: read\n'*$'\n    steps:'* ]]; then
  ok "the job holds contents: read, actions: write and pull-requests: read only"
else
  fail "the job's permissions changed"
fi
raw_if="$(awk '/^    if: >-$/ { on = 1; next } on && /^    [a-z]/ { exit } on { sub(/^ +/, ""); printf "%s ", $0 }' <<<"$job")"
# shellcheck disable=SC2016 # the ${{ }} text is workflow source, not shell
opened=${raw_if#'${{ !cancelled()'}
admit_if=${opened%'}} '}
if [[ "$opened" == "$raw_if" || "$admit_if" == "$opened" ]] ||
  grep -qvE '^([[:space:]]|github\.[a-z_.]+|needs\.post-verify-notes\.outputs\.verdict-head|==|!=|&&|\|\||[()]|'"'"'[^'"'"']*'"'"')*$' <<<"$admit_if"; then
  fail "the job's if: does not open with \${{ !cancelled() and close with }}, or uses more than contexts, ==, !=, && and ||: '$admit_if'"
else
  admits() {
    local got
    got="$(ADMIT_IF="${admit_if//needs.post-verify-notes.outputs.verdict-head/verdictHead}" RUN="$3" REF="${4:-refs/heads/main}" VERDICT_HEAD="${5:-}" node -e '
      const run = JSON.parse(process.env.RUN);
      const github = { ref: process.env.REF, repository: "o/r", event: { workflow_run: run } };
      process.stdout.write(new Function("github", "verdictHead", "return (true " + process.env.ADMIT_IF + ")")(github, process.env.VERDICT_HEAD) ? "1" : "0");')"
    if [[ "$got" == "$1" ]]; then ok "if: $2"; else fail "if: $2 (got $got, want $1)"; fi
  }
  review_run() {
    jq -cn --arg path ".github/workflows/$1" --arg c "${2:-success}" --argjson n "${3:-1}" --arg by "${4:-kyle}" --arg hr "${5:-o/r}" \
      --arg ev "${6:-pull_request}" --arg r "${7:-o/r}" --arg hb "${8:-feat/x}" \
      '{path: $path, event: $ev, conclusion: $c, run_attempt: $n, triggering_actor: {login: $by}, head_branch: $hb,
        repository: {full_name: $r}, head_repository: {full_name: $hr}}'
  }
  admits 1 "a code-lane review completion, or one the kill switch stopped (completes as success), is admitted" \
    "$(review_run pr-review-hosted.yml)"
  admits 1 "a security-lane review completion is admitted" "$(review_run pr-review-security-hosted.yml)"
  admits 1 "an approval review completion (pull_request_review) is admitted" \
    "$(review_run pr-review-approved.yml success 1 kyle o/r pull_request_review)"
  admits 0 "an approval review on pull_request is not admitted" "$(review_run pr-review-approved.yml)"
  admits 0 "a hosted review on pull_request_review is not admitted" \
    "$(review_run pr-review-hosted.yml success 1 kyle o/r pull_request_review)"
  admits 0 "a hosted review on any other event is not admitted" \
    "$(review_run pr-review-hosted.yml success 1 kyle o/r workflow_dispatch)"
  admits 0 "a run on a non-main ref is not admitted" "$(review_run pr-review-hosted.yml)" refs/heads/feature
  admits 0 "a run from another repository is not admitted" \
    "$(review_run pr-review-hosted.yml success 1 kyle o/r pull_request other/r)"
  admits 1 "a failed review completion is admitted" "$(review_run pr-review-security-hosted.yml failure)"
  admits 1 "the reconciler's re-run of a review (attempt 2, pull_request) is admitted" \
    "$(review_run pr-review-hosted.yml success 2 'github-actions[bot]')"
  admits 1 "the reconciler's re-run of a security review is admitted" \
    "$(review_run pr-review-security-hosted.yml success 2 'github-actions[bot]')"
  admits 0 "a skipped review (a draft) is not admitted" "$(review_run pr-review-hosted.yml skipped)"
  admits 0 "a review on a fork head is not admitted" "$(review_run pr-review-hosted.yml success 1 kyle fork/r)"
  admits 0 "a pr-verify completion on pull_request is not admitted" "$(review_run pr-verify.yml)" refs/heads/main 0123456789abcdef0123456789abcdef01234567
  verify_run() { review_run pr-verify.yml "${1:-success}" 1 'github-actions[bot]' o/r workflow_run o/r "${2:-main}"; }
  admits 1 "a PR Verify run that uploaded a verdict is admitted" "$(verify_run)" refs/heads/main 0123456789abcdef0123456789abcdef01234567
  admits 1 "a PR Verify run that failed after uploading a verdict is admitted" "$(verify_run failure)" refs/heads/main 0123456789abcdef0123456789abcdef01234567
  admits 0 "a PR Verify run that uploaded no verdict is not admitted" "$(verify_run)"
  admits 0 "a PR Verify run off main is not admitted" "$(verify_run success feat/x)" refs/heads/main 0123456789abcdef0123456789abcdef01234567
  admits 0 "a skipped PR Verify run is not admitted" "$(verify_run skipped)" refs/heads/main 0123456789abcdef0123456789abcdef01234567
fi
kill_step="$(awk '$0 == "      - name: Check the kill switch" { on = 1; print; next } on && /^      - / { exit } on { print }' <<<"$job")"
# shellcheck disable=SC2016 # the ${{ }} text is workflow source, not shell
for want in 'id: kill' 'continue-on-error: true' 'uses: ./.base/.github/actions/check-kill-switch' \
  'value: ${{ vars.CLAUDE_LANES_DISABLED }}' 'repo-value: ${{ vars.CLAUDE_LANES_REPO_DISABLED }}'; do
  if [[ "$kill_step" == *"$want"* ]]; then ok "the kill-switch step carries $want"; else fail "the kill-switch step lacks $want"; fi
done
if [[ "$job" == *"- name: Check the kill switch"*"- name: Find the ci-status to re-run"* ]]; then ok "the switch is read before the find step"; else fail "the kill-switch step is not before the find step"; fi
scripts_step="$(step_of 'Check out the re-run scripts')"
tip_step="$(awk -v name="      - name: Resolve main's tip" '$0 == name { on = 1; print; next } on && /^      - / { exit } on { print }' <<<"$job")"
for want in 'id: tip' 'continue-on-error: true' 'branch: main' 'actions/resolve-branch-tip@'; do
  if [[ "$tip_step" == *"$want"* ]]; then ok "the tip step carries '$want'"; else fail "the tip step lacks '$want'"; fi
done
# shellcheck disable=SC2016 # the ${{ }} text is workflow source, not shell
for want in 'continue-on-error: true' 'uses: actions/checkout@' "if: steps.tip.outputs.sha != ''" 'ref: ${{ steps.tip.outputs.sha }}' 'path: .base' 'persist-credentials: false' \
  '/.github/actions/log-api-budget/' '/.github/actions/check-trusted-trigger/' \
  '/.github/actions/check-kill-switch/' "/${FIND_SCRIPT%/*}/" '/lib/publish-gate.mjs' \
  '/.node-version' 'sparse-checkout-cone-mode: false'; do
  if [[ "$scripts_step" == *"$want"* ]]; then ok "the scripts checkout carries '$want'"; else fail "the scripts checkout lacks '$want'"; fi
done
SPARSE="$TMP_ROOT/sparse"
sparse_paths="$(awk '/^ *sparse-checkout: \|$/ { on = 1; next } on && /sparse-checkout-cone-mode/ { exit } on { print $1 }' <<<"$scripts_step")"
[[ -n "$sparse_paths" ]] || fail "the scripts checkout lists no sparse paths"
while read -r path; do
  path="${path#/}" path="${path%/}"
  mkdir -p "$(dirname "$SPARSE/$path")"
  cp -R "$ROOT/$path" "$SPARSE/$path" || fail "the sparse path /$path is not in the tree"
done <<<"$sparse_paths"
order="$(grep -nE '^      - name: ' <<<"$job" | cut -d: -f3- | paste -sd'|')"
if [[ "$order" == " Resolve main's tip| Check out the re-run scripts| Download standards| Set up Node| Check the kill switch| Find the ci-status to re-run| Scan the upload for credentials| Record the re-run| Re-run ci-status| Log the API budget at the end" ]]; then
  ok "the job reads the switch, finds, scans, records, re-runs, then logs the API budget"
else
  fail "step order: '$order'"
fi
# shellcheck disable=SC2016 # the ${{ }} text is workflow source, not shell
for want in "        id: find" "RECORD_FILE: \${{ runner.temp }}/rerun-ci-status-record.json"; do
  if [[ "$step" == *"$want"* ]]; then ok "the find step carries '$want'"; else fail "the find step lacks '$want'"; fi
done
# shellcheck disable=SC2016 # the ${{ }} text is workflow source, not shell
scan_step="$(awk '$0 == "      - name: Scan the upload for credentials" { on = 1; print; next }
  on && /^      - / { exit }
  on { print }' <<<"$job")"
# shellcheck disable=SC2016 # the ${{ }} text is workflow source, not shell
for want in $'if: >-\n          steps.find.outputs.record != \'\'\n' 'continue-on-error: true' 'uses: melodic-software/ci-workflows/.github/actions/scan-upload@' \
  'gate-path: .base/lib/publish-gate.mjs' \
  'path: ${{ runner.temp }}/rerun-ci-status-record.json'; do
  if [[ "$scan_step" == *"$want"* ]]; then ok "the scan step carries '$want'"; else fail "the scan step lacks '$want'"; fi
done
# shellcheck disable=SC2016 # the ${{ }} text is workflow source, not shell
for want in $'if: >-\n          (steps.find.outputs.record != \'\') && steps.scan-upload.outputs.clean == \'true\'\n' \
  'uses: actions/upload-artifact@' 'name: ${{ steps.find.outputs.record }}' \
  'path: ${{ runner.temp }}/rerun-ci-status-record.json' 'if-no-files-found: error' 'overwrite: true'; do
  if [[ "$record_step" == *"$want"* ]]; then ok "the record step carries '$want'"; else fail "the record step lacks '$want'"; fi
done
# shellcheck disable=SC2016 # the ${{ }} text is workflow source, not shell
for want in "if: steps.find.outputs.job-id != ''" 'JOB_ID: ${{ steps.find.outputs.job-id }}'; do
  if [[ "$rerun_step" == *"$want"* ]]; then ok "the re-run step carries '$want'"; else fail "the re-run step lacks '$want'"; fi
done
budget_step="$(step_of 'Log the API budget at the end')"
for want in 'if: always()' 'continue-on-error: true' 'uses: ./.base/.github/actions/log-api-budget' 'tokens: github-token'; do
  if [[ "$budget_step" == *"$want"* ]]; then ok "the budget step carries '$want'"; else fail "the budget step lacks '$want'"; fi
done

mkdir -p "$TMP_ROOT/bin"
cat >"$TMP_ROOT/bin/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$STUB_LOG"
# A GET read with -i prints a status line and a blank line before the body.
ok200() { printf 'HTTP/2.0 200 OK\r\nX-Ratelimit-Remaining: 9\r\n\r\n%s\n' "$1"; }
limited='/actions/runs?head_sha='
[[ -z "${STUB_LIMIT_FILE_ROUTE:-}" ]] || limited='/runs?head_sha='
if [[ -n "${STUB_LIMIT_FILE:-}" && "$*" == *"$limited"* && ( -z "${STUB_LIMIT_FILE_ROUTE:-}" || "$*" == */actions/workflows/* ) ]] &&
  [[ "$(cat "$STUB_LIMIT_FILE")" -gt 0 ]]; then
  echo $(($(cat "$STUB_LIMIT_FILE") - 1)) >"$STUB_LIMIT_FILE"
  if [[ -n "${STUB_RETRY_AFTER:-}" ]]; then
    printf 'HTTP/2.0 429 Too Many Requests\r\nRetry-After: %s\r\n\r\n{"message":"You have exceeded a secondary rate limit"}\n' "$STUB_RETRY_AFTER"
  else
    printf 'HTTP/2.0 403 Forbidden\r\nX-Ratelimit-Remaining: 0\r\nX-Ratelimit-Reset: %s\r\n\r\n{"message":"API rate limit exceeded for installation"}\n' "$STUB_RESET"
  fi
  exit 1
fi
# With STUB_ETAG set, a read of one run carries that ETag; a read sent with
# If-None-Match on it is answered 304 (headers only, exit 1, as gh does)
# while STUB_NOT_MODIFIED_FILE holds a count above 0, which drops by one, and
# otherwise with the last line of STUB_RUN_SEQ.
if [[ -n "${STUB_ETAG:-}" && "$*" =~ ^api\ -i\ repos/o/r/actions/runs/[0-9]+($|\ -H) ]]; then
  if [[ "$*" == *" -H If-None-Match: $STUB_ETAG" && "$(cat "$STUB_NOT_MODIFIED_FILE")" -gt 0 ]]; then
    echo $(($(cat "$STUB_NOT_MODIFIED_FILE") - 1)) >"$STUB_NOT_MODIFIED_FILE"
    printf 'HTTP/2.0 304 Not Modified\r\nEtag: %s\r\nX-Ratelimit-Remaining: 9\r\n\r\n' "$STUB_ETAG"
    echo "gh: HTTP 304" >&2
    exit 1
  fi
  # The first read gets the first line; any later one, the last.
  if [[ "$(grep -cE '^api -i repos/o/r/actions/runs/[0-9]+($| -H)' "$STUB_LOG")" -gt 1 ]]; then body=$(tail -n 1 <<<"$STUB_RUN_SEQ"); else body=$(head -n 1 <<<"$STUB_RUN_SEQ"); fi
  printf 'HTTP/2.0 200 OK\r\nEtag: %s\r\nX-Ratelimit-Remaining: 9\r\n\r\n%s\n' "$STUB_ETAG" "$body"
  exit 0
fi
# Answers a read of a resource whose current ETag is $1 and body $2 from gh's
# captured output (fixtures/gh-api-conditional): when If-None-Match names that
# ETag, the 304 headers (strong ETag), no body, gh's stderr line and exit 1;
# else the 200 headers and the body.
tagged() {
  if [[ "$ARGS" == *" -H If-None-Match: $1" ]]; then
    sed "s|^Etag: .*|Etag: ${1#W/}"$'\r'"|" "$STUB_FIXTURES/run-304.out"
    cat "$STUB_FIXTURES/run-304.err" >&2
    exit 1
  fi
  sed "s|^Etag: .*|Etag: $1"$'\r'"|" "$STUB_FIXTURES/run-200.headers"
  printf '%s\n' "$2"
  exit 0
}
ARGS="$*"
# With STUB_RUN_ETAGS set, the nth read of a run gets the nth line of
# STUB_RUN_SEQ under the nth line of STUB_RUN_ETAGS (the last once they run out).
if [[ -n "${STUB_RUN_ETAGS:-}" && "$*" =~ ^api\ -i\ repos/o/r/actions/runs/[0-9]+($|\ -H) ]]; then
  n=$(grep -cE '^api -i repos/o/r/actions/runs/[0-9]+($| -H)' "$STUB_LOG")
  total=$(wc -l <<<"$STUB_RUN_SEQ")
  n=$((n < total ? n : total))
  tagged "$(sed -n "${n}p" <<<"$STUB_RUN_ETAGS")" "$(sed -n "${n}p" <<<"$STUB_RUN_SEQ")"
fi
case "$*" in
*'/actions/runs?head_sha='*)
  [[ -z "${STUB_HEAD_FAIL:-}" ]] || exit 1
  ok200 "$(jq -cs --arg cut "${STUB_HEAD_CUT:-}" --arg shape "${STUB_HEAD_SHAPE:-}" '{total_count: (map(.workflow_runs | length) | add),
    workflow_runs: (if $cut == "" then map(.workflow_runs) | add else .[0].workflow_runs end)}
    | if $shape == "no-total" then del(.total_count) elif $shape == "text-total" then .total_count |= tostring
      elif $shape == "null-runs" then {total_count: 0, workflow_runs: null} else . end' \
    <<<"$STUB_LANE_RUNS"$'\n'"$STUB_RUNS")"
  ;;
*/pulls/*)
  # STUB_PR_SEQ, when set, answers the nth read with its nth line.
  if [[ -n "${STUB_PR_SEQ:-}" ]]; then
    n=$(grep -c '/pulls/' "$STUB_LOG")
    ok200 "$(sed -n "${n}p" <<<"$STUB_PR_SEQ")"
  else
    ok200 "$STUB_PR"
  fi
  ;;
*/actions/workflows/pr-review-hosted.yml/runs* | */actions/workflows/pr-review-security-hosted.yml/runs*)
  [[ -z "${STUB_LANE_FAIL:-}" ]] || exit 1
  ok200 "$STUB_LANE_RUNS"
  ;;
*/actions/workflows/pr-require-checks.yml/runs*)
  [[ -z "${STUB_RUNS_FAIL:-}" ]] || exit 1
  ok200 "$STUB_RUNS"
  ;;
*/actions/runs/*/jobs*)
  # STUB_JOBS_LATER answers once a poll has read the run by id; STUB_JOBS_ETAG
  # (or STUB_JOBS_LATER_ETAG) tags the answer.
  if [[ -n "${STUB_JOBS_LATER:-}" ]] && grep -qE '^api -i repos/o/r/actions/runs/[0-9]+($| -H)' "$STUB_LOG"; then
    [[ -z "${STUB_JOBS_LATER_ETAG:-}" ]] || tagged "$STUB_JOBS_LATER_ETAG" "$STUB_JOBS_LATER"
    ok200 "$STUB_JOBS_LATER"
  else
    [[ -z "${STUB_JOBS_ETAG:-}" ]] || tagged "$STUB_JOBS_ETAG" "$STUB_JOBS"
    ok200 "$STUB_JOBS"
  fi
  ;;
"api -i repos/o/r/actions/runs/"[0-9]*)
  n=$(grep -c '^api -i repos/o/r/actions/runs/[0-9]*$' "$STUB_LOG")
  total=$(wc -l <<<"$STUB_RUN_SEQ")
  # With no sequence, the run read last before the re-run finds it as listed.
  [[ -n "$STUB_RUN_SEQ" ]] || { ok200 '{"status":"completed","run_attempt":1}'; exit 0; }
  ok200 "$(sed -n "$((n < total ? n : total))p" <<<"$STUB_RUN_SEQ")"
  ;;
*/commits/*/status*)
  [[ -z "${STUB_STATUS_FAIL:-}" ]] || exit 1
  ok200 "$STUB_STATUS"
  ;;
"api -X POST "*/rerun)
  [[ -z "${STUB_RERUN_FAIL:-}" ]] || exit 1
  echo '{}'
  ;;
*) exit 1 ;;
esac
EOF
# shellcheck disable=SC2016 # the stub expands $* and $STUB_LOG when it runs
printf '#!/usr/bin/env bash\necho "sleep $*" >>"$STUB_LOG"\n' >"$TMP_ROOT/bin/sleep"
REAL_DATE="$(command -v date)"
# shellcheck disable=SC2016 # the stub expands its arguments when it runs
printf '#!/usr/bin/env bash\nif [ "$*" = +%%s ]; then awk '"'"'$1 == "sleep" { s += $2 } END { print 1000 + s }'"'"' "$STUB_LOG"; else exec %q "$@"; fi\n' "$REAL_DATE" >"$TMP_ROOT/bin/date"
chmod +x "$TMP_ROOT/bin/gh" "$TMP_ROOT/bin/sleep" "$TMP_ROOT/bin/date"

HEAD=0123456789abcdef0123456789abcdef01234567
RCF=.github/workflows/pr-require-checks.yml
CODE=.github/workflows/pr-review-hosted.yml
SEC=.github/workflows/pr-review-security-hosted.yml
EARLY=2026-10-23T09:50:00Z DONE=2026-10-23T10:00:00Z LATER=2026-10-23T10:05:00Z AFTER=2026-10-23T10:06:01Z
pr() { jq -cn --arg st "${1:-open}" --arg sha "${2:-$HEAD}" --argjson by "$KYLE" '{state: $st, head: {sha: $sha}, user: {id: $by, type: "User"}}'; }
run() {
  jq -cn --argjson id "$1" --arg st "${2:-completed}" --arg sha "${3:-$HEAD}" --arg p "${4:-$RCF}" --arg ev "${5:-pull_request}" --arg at "${6:-$DONE}" \
    --argjson n "${7:-1}" --arg repo "${8:-o/r}" \
    '{id: $id, status: $st, head_sha: $sha, path: $p, event: $ev, updated_at: $at, run_attempt: $n, head_repository: {full_name: $repo}}'
}
runs() {
  local IFS=,
  printf '{"workflow_runs":[%s]}' "$*"
}
cijob() {
  jq -cn --arg st "$1" --arg at "${2:-$EARLY}" --arg c "${3:-}" --arg step "${4:-}" --arg judged "${5:-}" '{jobs: [{id: 7, name: "lint-repo", status: "completed"},
    {id: 77, name: "ci-status", status: $st, started_at: $at}
    + (if $c == "" then {} else {conclusion: $c} end)
    + (if $step == "" then {} else {steps: [{name: "Aggregate lane results", started_at: $at}, {name: "Require both review lanes on this head", started_at: $step}
      + (if $judged == "" then {} else {completed_at: $judged} end)]} end)]}'
}

cat >"$TMP_ROOT/record-stub.mjs" <<'STUB'
import { appendFileSync } from "node:fs";
appendFileSync(process.env.STUB_LOG, `record-check ${process.env.REVIEW_RUN_ID}\n`);
process.exit(Number(process.env.STUB_RECORD_RC));
STUB
KYLE=153232337 LANES_APP=337595936 STRANGER=9999001
jq -n --argjson h "$KYLE" --argjson b "$LANES_APP" '{version: 1, actors: [{id: $h, login: "kyle-sexton", kind: "human"},
  {id: $b, login: "melodic-automation-lanes[bot]", kind: "bot"}]}' >"$TMP_ROOT/trusted-actors.json"
export STUB_PR STUB_LANE_RUNS STUB_RUNS STUB_JOBS STUB_RUN_SEQ STUB_JOBS_LATER
expect() {
  local label="$1" want_rc="$2" out rc
  : >"$TMP_ROOT/log"
  : >"$TMP_ROOT/out"
  rm -f "$TMP_ROOT/record.json"
  rm -rf "$TMP_ROOT/rt"
  mkdir -p "$TMP_ROOT/rt"
  out="$(PATH="$TMP_ROOT/bin:$PATH" STUB_LOG="$TMP_ROOT/log" STUB_FIXTURES="$ROOT/scripts/fixtures/gh-api-conditional" GITHUB_REPOSITORY=o/r HEAD_SHA="${HEAD_SHA-$HEAD}" \
    PR_NUMBER="${PR_NUMBER-42}" LANE_PATH="${LANE_PATH-$CODE}" LANE_DONE_AT="${LANE_DONE_AT-$LATER}" \
    GITHUB_OUTPUT="$TMP_ROOT/out" RECORD_FILE="$TMP_ROOT/record.json" GITHUB_RUN_ID=555 \
    REVIEW_ATTEMPT="${REVIEW_ATTEMPT-1}" REVIEW_RERUNNER_ID="${REVIEW_RERUNNER_ID-$KYLE}" \
    REVIEW_RUN_ID="${REVIEW_RUN_ID-3}" RECONCILER_RECORD="${RECONCILER_RECORD-$TMP_ROOT/record-stub.mjs}" STUB_RECORD_RC="${STUB_RECORD_RC-3}" \
    TRUSTED_ACTORS="${TRUSTED_ACTORS-$TMP_ROOT/trusted-actors.json}" RUNNER_TEMP="$TMP_ROOT/rt" \
    POLL_SECONDS=60 POLL_LIMIT_SECONDS=600 RATE_WAIT_SECONDS=720 bash "${SCRIPT_COPY-$SPARSE/$FIND_SCRIPT}" 2>&1)" && rc=0 || rc=$?
  if [[ "$rc" -ne "$want_rc" ]]; then
    fail "$label: expected rc=$want_rc got rc=$rc out='$out'"
  elif [[ -n "${3:-}" && "$out" != *"$3"* ]]; then
    fail "$label: output lacks '$3': '$out'"
  else
    ok "$label"
  fi
}
check_reran() {
  local want=''
  if [[ "$1" == 1 ]]; then
    want="job-id=77
record=${3:-rerun-ci-status-9-2-$HEAD}"
  fi
  if [[ "$(cat "$TMP_ROOT/out")" == "$want" ]] && ! grep -q '^api -X POST' "$TMP_ROOT/log" &&
    { [[ "$1" == 1 ]] || [[ ! -e "$TMP_ROOT/record.json" ]]; }; then
    ok "$2"
  else
    fail "$2: outputs: $(paste -sd'|' "$TMP_ROOT/out"), posts: $(grep -c '^api -X POST' "$TMP_ROOT/log")"
  fi
}
check_calls() {
  local n r
  n=$(grep -c '^api ' "$TMP_ROOT/log")
  r=$(grep -c . "$TMP_ROOT/rt/api-budget/github-token" 2>/dev/null)
  if [[ "$n" == "$1" && "$r" == "$1" ]]; then ok "$2 ($1 API calls, $1 readings)"; else fail "$2: $n API calls and $r readings, want $1: $(paste -sd'|' "$TMP_ROOT/log")"; fi
}

STUB_PR="$(pr)" STUB_LANE_RUNS="$(runs "$(run 3 completed "$HEAD" "$SEC")")"
STUB_RUNS="$(runs "$(run 5)" "$(run 9)" "$(run 8)")" STUB_JOBS="$(cijob completed)" STUB_RUN_SEQ=''
expect "both lanes finished: a finished run's ci-status is re-run" 0 "Re-running ci-status (job 77) of run 9 on $HEAD as attempt 2."
check_reran 1 "only the ci-status job of the newest run is re-run"
check_calls 4 "the last lane reads the head's runs, the jobs, the PR and the run again"
listings() {
  case $1 in
    head) grep -c '/actions/runs?head_sha=' "$TMP_ROOT/log" ;;
    file) grep -c '/actions/workflows/[^/]*/runs?' "$TMP_ROOT/log" ;;
    *) return 2 ;;
  esac
}
if grep -qxF "api -i repos/o/r/actions/runs?head_sha=$HEAD&event=pull_request&per_page=100" "$TMP_ROOT/log" &&
  grep -qxF "api -i repos/o/r/actions/runs/9/jobs?filter=latest&per_page=100" "$TMP_ROOT/log" &&
  [[ "$(listings head) $(listings file)" == "1 0" ]]; then
  ok "one listing of the head's pull_request runs answers the other lane and pr-require-checks, then the newest run's latest jobs are read"
else
  fail "unexpected reads: '$(sort -u "$TMP_ROOT/log")'"
fi
STUB_JOBS="$(jq -c '.jobs |= ([{id: 99, name: "ci-status", status: "completed", started_at: "2026-10-23T09:51:00Z"}] + map(if .name == "ci-status" then .name = "CI Status" else . end))' <<<"$(cijob completed)")"
expect "a run with CI Status and its ci-status alias re-runs CI Status" 0 "Re-running ci-status (job 77) of run 9 on $HEAD as attempt 2."
check_reran 1 "CI Status's job, not the alias's, is handed to the re-run step"
STUB_JOBS="$(cijob completed)"
STUB_LANE_RUNS="$(runs "$(run 4 completed "$HEAD" "$CODE")")"
LANE_PATH=$SEC expect "the security lane finishing last reads the code lane" 0 "Re-running ci-status (job 77)"
if [[ "$(listings head) $(listings file)" == "1 0" ]]; then ok "the security lane's run reads the code lane's runs from the head's listing"; else fail "reads: $(paste -sd'|' "$TMP_ROOT/log")"; fi
STUB_HEAD_CUT=1 expect "a cut-short listing falls back to each file's own runs" 0 "Re-running ci-status (job 77) of run 9 on $HEAD as attempt 2."
check_reran 1 "a cut-short listing still re-runs ci-status"
if [[ "$(listings head) $(listings file)" == "1 2" ]] &&
  grep -qxF "api -i repos/o/r/actions/workflows/pr-require-checks.yml/runs?head_sha=$HEAD&event=pull_request&per_page=100" "$TMP_ROOT/log"; then
  ok "a cut-short listing reads the other lane's and pr-require-checks' own runs"
else
  fail "a cut-short listing read: $(paste -sd'|' "$TMP_ROOT/log")"
fi
STUB_HEAD_FAIL=1 expect "an unreadable listing falls back to each file's own runs" 0 "Re-running ci-status (job 77) of run 9 on $HEAD as attempt 2."
check_reran 1 "an unreadable listing still re-runs ci-status"
if [[ "$(listings head) $(listings file)" == "3 2" ]]; then ok "an unreadable listing is sent 3 times, then each file's own runs are read"; else fail "an unreadable listing read: $(paste -sd'|' "$TMP_ROOT/log")"; fi
for shape in no-total text-total null-runs; do
  STUB_HEAD_SHAPE=$shape expect "a $shape listing falls back to each file's own runs" 0 "Re-running ci-status (job 77) of run 9 on $HEAD as attempt 2."
  check_reran 1 "a $shape listing still re-runs ci-status"
  if [[ "$(listings head) $(listings file)" == "1 2" ]]; then ok "a $shape listing reads the other lane's and pr-require-checks' own runs"; else fail "a $shape listing read: $(paste -sd'|' "$TMP_ROOT/log")"; fi
done
STUB_RUNS="$(runs "$(run 5)" "$(run 9 completed "${HEAD//0/f}")" "$(run 10 completed "$HEAD" .github/workflows/other.yml)" "$(run 11 completed "$HEAD" "$RCF" merge_group)")"
expect "runs on another head, of another file or event are not the newest" 0 "of run 5 on $HEAD"
STUB_RUNS="$(runs "$(run 9)" "$(run 12 completed "$HEAD" "$RCF" pull_request "$LATER" 1 someone/fork)")"
expect "a fork's run at the same head is not the newest" 0 "of run 9 on $HEAD"
STUB_LANE_RUNS="$(runs "$(run 3 completed "$HEAD" "$SEC")" "$(run 6 in_progress "$HEAD" "$SEC" pull_request "$LATER" 1 someone/fork)")"
expect "a fork's other-lane run still going does not hold the re-run" 0 "Re-running ci-status (job 77) of run 9"
STUB_LANE_RUNS="$(runs "$(run 3 completed "$HEAD" "$SEC")")"
STUB_RUNS="$(runs "$(run 9)")"

for st in in_progress queued waiting; do
  STUB_LANE_RUNS="$(runs "$(run 2 completed "$HEAD" "$SEC")" "$(run 3 "$st" "$HEAD" "$SEC")")"
  expect "the other lane's newest run $st: left for its completion" 0 "pr-review-security-hosted.yml has not finished on $HEAD; its completion re-runs ci-status."
  check_reran 0 "nothing is re-run while the other lane is $st"
  check_calls 1 "the first lane to finish stops after one read"
done
STUB_LANE_RUNS="$(runs "$(run 3 in_progress "${HEAD//0/f}" "$SEC")" "$(run 4 in_progress "$HEAD" "$SEC" merge_group)" "$(run 5 in_progress "$HEAD" "$CODE")")"
expect "other heads, events or files are not the other lane's newest run" 0 "Re-running ci-status (job 77)"
check_reran 1 "a head with no other-lane run of its own is re-run"
STUB_LANE_RUNS="$(runs "$(run 3 in_progress "$HEAD" "$SEC")" "$(run 4 completed "$HEAD" "$SEC")")"
expect "an older other-lane run still going does not hold the newest, finished one" 0 "Re-running ci-status (job 77)"
check_reran 1 "only the other lane's newest run decides"

STUB_LANE_RUNS="$(runs)"
expect "no run of the other lane: re-run on this lane alone" 0 "Re-running ci-status (job 77) of run 9"
check_reran 1 "a single-lane head is re-run"
check_calls 4 "a single-lane head costs the same as the last lane"
for c in skipped cancelled failure; do
  STUB_LANE_RUNS="$(runs "$(jq -c --arg c "$c" '. + {conclusion: $c}' <<<"$(run 3 completed "$HEAD" "$SEC")")")"
  expect "the other lane completed $c counts as finished" 0 "Re-running ci-status (job 77)"
  check_reran 1 "the other lane $c: re-run"
done
STUB_LANE_RUNS="$(runs "$(run 3 completed "$HEAD" "$SEC")")"

reran() { grep -c '^job-id=' "$TMP_ROOT/out"; }
CODE_RUN="$(run 4 completed "$HEAD" "$CODE" pull_request "$DONE")" SEC_RUN="$(run 3 completed "$HEAD" "$SEC" pull_request "$LATER")"
STUB_LANE_RUNS="$(runs "$SEC_RUN")"
LANE_DONE_AT=$DONE REVIEW_RUN_ID=4 expect "both finished, this lane first: left for the later lane" 0 "pr-review-security-hosted.yml finished on $HEAD after this lane; its completion re-runs ci-status."
check_reran 0 "the earlier lane re-runs nothing"
check_calls 1 "the earlier lane stops after one read"
pair=$(reran)
STUB_LANE_RUNS="$(runs "$CODE_RUN")"
LANE_PATH=$SEC LANE_DONE_AT=$LATER REVIEW_RUN_ID=3 expect "both finished, this lane last: re-run" 0 "Re-running ci-status (job 77) of run 9"
pair=$((pair + $(reran)))
if [[ $pair == 1 ]]; then ok "both lanes' completions re-run ci-status exactly once"; else fail "re-runs over both completions: $pair"; fi
STUB_LANE_RUNS="$(runs "$SEC_RUN")" STUB_RUNS="$(runs "$(run 9 completed "$HEAD" "$RCF" pull_request "$LATER" 2)")"
STUB_JOBS="$(cijob completed 2026-10-23T10:05:30Z)" STUB_RUN_SEQ="$(run 9 completed "$HEAD" "$RCF" pull_request "$LATER" 2)"
LANE_DONE_AT=$DONE REVIEW_RUN_ID=4 expect "a late run of the earlier lane after the re-run" 0 "after this lane; its completion re-runs ci-status."
check_reran 0 "no third attempt"
check_calls 1 "the late run stops after one read"
STUB_RUNS="$(runs "$(run 9)")" STUB_JOBS="$(cijob completed)" STUB_RUN_SEQ=''
STUB_LANE_RUNS="$(runs "$(run 4 completed "$HEAD" "$SEC" pull_request "$LATER")")"
REVIEW_RUN_ID=3 expect "a tie, this run id lower: left for the other lane" 0 "after this lane"
pair=$(reran)
REVIEW_RUN_ID=5 expect "a tie, this run id higher: re-run" 0 "Re-running ci-status (job 77)"
pair=$((pair + $(reran)))
if [[ $pair == 1 ]]; then ok "a tie re-runs ci-status exactly once"; else fail "re-runs over a tie: $pair"; fi
STUB_LANE_RUNS="$(runs "$(jq -c '. + {conclusion: "skipped"}' <<<"$SEC_RUN")")"
LANE_DONE_AT=$DONE REVIEW_RUN_ID=4 expect "the later lane skipped: this lane re-runs" 0 "Re-running ci-status (job 77)"
check_reran 1 "the later lane skipped: re-run on this lane"
STUB_LANE_RUNS="$(runs "$(run 3 completed "$HEAD" "$SEC" pull_request "$LATER" 2)")"
LANE_DONE_AT=$DONE REVIEW_RUN_ID=4 expect "the later lane at attempt 2: this lane re-runs" 0 "Re-running ci-status (job 77)"
for c in cancelled failure; do
  STUB_LANE_RUNS="$(runs "$(jq -c --arg c "$c" '. + {conclusion: $c}' <<<"$SEC_RUN")")"
  LANE_DONE_AT=$DONE REVIEW_RUN_ID=4 expect "the later lane $c: left for its completion" 0 "after this lane"
  check_calls 1 "the later lane $c: one read"
done
STUB_LANE_RUNS="$(runs "$(run 3 completed "$HEAD" "$SEC")")"

STUB_JOBS="$(cijob completed "$AFTER")"
expect "a ci-status that started after both lanes finished is left alone" 0 "began reading the reviews at $AFTER, after both lanes finished ($LATER)"
check_reran 0 "a fresh ci-status is not re-run"
check_calls 2 "a fresh ci-status costs no PR read and no re-run"
STUB_JOBS="$(cijob completed 2026-10-23T10:03:00Z)"
expect "a ci-status that started between the lanes is re-run" 0 "Re-running ci-status (job 77)"
STUB_LANE_RUNS="$(runs "$(run 3 completed "$HEAD" "$SEC" pull_request 2026-10-23T09:40:00Z)")" STUB_JOBS="$(cijob completed 2026-10-23T09:55:00Z)"
expect "a ci-status that started before this lane finished is re-run" 0 "Re-running ci-status (job 77)"
STUB_LANE_RUNS="$(runs "$(run 3 completed "$HEAD" "$SEC")")" STUB_JOBS="$(cijob completed "$LATER")"
expect "a ci-status that started the second the last lane finished is re-run" 0 "Re-running ci-status (job 77)"
STUB_JOBS="$(cijob completed 2026-10-23T10:06:00Z)"
expect "a ci-status that started within 60 s of the last lane is re-run" 0 "Re-running ci-status (job 77)"
STUB_JOBS="$(cijob completed "$EARLY" failure "$AFTER")"
expect "a ci-status whose review-lanes step began after the margin is left alone" 0 "began reading the reviews at $AFTER, after both lanes finished ($LATER)"
check_reran 0 "a late review read is not re-run"
check_calls 2 "a late review read costs no PR read"
STUB_JOBS="$(cijob completed "$EARLY" failure 2026-10-23T10:05:30Z)"
expect "a failed ci-status whose review-lanes step began inside the margin is re-run" 0 "Re-running ci-status (job 77)"
for c in "$LATER" 2026-10-23T10:05:30Z; do
  STUB_JOBS="$(cijob completed "$EARLY" success "$c")"
  expect "a pass read at $c, after both lanes finished, is left alone" 0 "ci-status of run 9 passed, reading the reviews from $c, after both lanes finished ($LATER); a re-run can only pass again."
  check_reran 0 "a pass read at $c is not re-run"
  check_calls 2 "a pass read at $c costs no PR read"
done
STUB_JOBS="$(cijob completed "$LATER" success)"
expect "a pass with no steps listed reads from the job's start" 0 "passed, reading the reviews from $LATER"
STUB_JOBS="$(cijob completed "$EARLY" success 2026-10-23T10:04:59Z)"
expect "a pass read before the last lane finished is re-run" 0 "Re-running ci-status (job 77)"
check_reran 1 "a pass that could not count the last lane is re-run"
STUB_JOBS="$(cijob completed "$EARLY" success)"
expect "a pass with no steps listed and a job started before the lanes finished is re-run" 0 "Re-running ci-status (job 77)"
for c in failure cancelled; do
  STUB_JOBS="$(cijob completed "$EARLY" "$c" "$LATER")"
  expect "a $c ci-status read when both lanes finished is re-run" 0 "Re-running ci-status (job 77)"
done
STUB_JOBS="$(cijob completed "$AFTER")" STUB_LANE_RUNS="$(runs "$(run 3 completed "$HEAD" "$SEC" pull_request 2026-10-23T10:05)")"
LANE_DONE_AT=$DONE expect "an unreadable finish time of the other lane means a re-run" 0 "Re-running ci-status (job 77)"
STUB_LANE_RUNS="$(runs "$(run 3 completed "$HEAD" "$SEC")")"
STUB_RUNS="$(runs "$(run 9 queued)")" STUB_JOBS="$(cijob queued "")"
expect "a ci-status re-run already queued is left alone" 0 "ci-status of run 9 has not started"
check_reran 0 "the second of two racing lanes adds no re-run"
check_calls 2 "a queued ci-status costs no PR read"
STUB_JOBS="$(cijob in_progress "$AFTER")" STUB_RUNS="$(runs "$(run 9 in_progress)")"
expect "a ci-status in progress that started after both lanes is left alone" 0 "after both lanes finished"
if grep -q '^sleep' "$TMP_ROOT/log"; then fail "a fresh ci-status was polled"; else ok "a fresh ci-status in progress is not polled"; fi

STUB_RUNS="$(runs "$(run 9 in_progress)")" STUB_JOBS="$(cijob in_progress)"
STUB_RUN_SEQ="$(run 9 in_progress)
$(run 9)"
expect "a ci-status in progress is polled, then re-run once its run finishes" 0 "Re-running ci-status (job 77) of run 9"
check_reran 1 "the polled run's ci-status is re-run once"
if [[ "$(grep -c '^sleep 60$' "$TMP_ROOT/log")" == 2 ]]; then ok "it polled every 60 s"; else fail "polls: $(grep '^sleep' "$TMP_ROOT/log" | paste -sd'|')"; fi
check_calls 7 "each poll reads the run only, and the job list once more after the polls"
if [[ "$(grep -c '/jobs?' "$TMP_ROOT/log")" == 2 ]]; then ok "the job list is read before and after the polls"; else fail "job list reads: $(grep -c '/jobs?' "$TMP_ROOT/log")"; fi
STUB_JOBS_LATER="$(cijob completed "$EARLY" success "$EARLY" "$AFTER")"
expect "a polled ci-status that waited for the reviews and passed is left alone" 0 "a re-run can only pass again" "Re-running"
check_reran 0 "a waited pass is not re-run"
STUB_JOBS_LATER="$(cijob completed "$EARLY" success "$EARLY" "$EARLY")"
expect "a polled pass that judged before the lanes finished is re-run" 0 "Re-running ci-status (job 77) of run 9"
STUB_JOBS_LATER=''
SAVED_RUNS=$STUB_RUNS SAVED_JOBS=$STUB_JOBS SAVED_SEQ=$STUB_RUN_SEQ
STUB_RUNS="$(runs "$(run 9)")" STUB_JOBS="$(cijob completed "$EARLY" success "$EARLY" "$AFTER")" STUB_RUN_SEQ=''
expect "a completed ci-status that waited for the reviews and passed is left alone, unpolled" 0 "a re-run can only pass again" "Re-running"
check_reran 0 "a completed waited pass is not re-run"
if grep -q '^sleep' "$TMP_ROOT/log"; then fail "a completed waited pass was polled"; else ok "a completed waited pass is not polled"; fi
STUB_RUNS=$SAVED_RUNS STUB_JOBS=$SAVED_JOBS STUB_RUN_SEQ=$SAVED_SEQ
echo 2 >"$TMP_ROOT/not-modified"
STUB_ETAG='W/"e1"' STUB_NOT_MODIFIED_FILE="$TMP_ROOT/not-modified" \
  expect "a poll answered 304 reads the run as last read, then re-runs once it finishes" 0 "Re-running ci-status (job 77) of run 9 on $HEAD as attempt 2."
check_reran 1 "the conditionally polled run's ci-status is re-run once"
if [[ "$(grep -c '^sleep 60$' "$TMP_ROOT/log")" == 4 && "$(grep -c '^sleep' "$TMP_ROOT/log")" == 4 ]]; then ok "two 304s cost two 60 s polls and no retry"; else fail "sleeps: $(grep '^sleep' "$TMP_ROOT/log" | paste -sd'|')"; fi
check_calls 9 "each poll still sends one read"
if [[ "$(grep -c "If-None-Match: W/\"e1\"" "$TMP_ROOT/log")" == 4 && "$(grep -c '^304 ' "$TMP_ROOT/rt/api-budget/github-token")" == 2 ]]; then
  ok "every repeat read of the run, each poll and the recheck before the re-run, is conditional, and each 304 keeps its reading"
else
  fail "conditional reads: $(grep -c 'If-None-Match' "$TMP_ROOT/log"), 304 readings: $(grep -c '^304 ' "$TMP_ROOT/rt/api-budget/github-token")"
fi
reads() { awk '$1 == "api" && $2 == "-i" { p = $3; sub(/^repos\/o\/r\//, "", p); sub(/\?.*/, "", p); print p }' "$TMP_ROOT/log" | paste -sd' '; }
EXPECTED_READS='actions/runs actions/runs/9/jobs actions/runs/9 actions/runs/9 actions/runs/9/jobs pulls/42 actions/runs/9'
STUB_RUN_SEQ="$(run 9 in_progress)
$(run 9)
$(run 9)"
expect "a polled run read again unconditionally re-runs as attempt 2" 0 "Re-running ci-status (job 77) of run 9 on $HEAD as attempt 2."
plain_out="$(cat "$TMP_ROOT/out")" plain_record="$(cat "$TMP_ROOT/record.json")"
STUB_RUN_ETAGS='W/"r1"
W/"r2"
W/"r2"' STUB_JOBS_ETAG='W/"j1"' \
  expect "after a poll, the unchanged jobs and run answer 304 and the re-run goes on as attempt 2" 0 "Re-running ci-status (job 77) of run 9 on $HEAD as attempt 2."
if [[ "$(cat "$TMP_ROOT/out")" == "$plain_out" && "$(cat "$TMP_ROOT/record.json")" == "$plain_record" ]]; then
  ok "two 304s hand on the same job id and record as 200s of the same bodies"
else
  fail "304 outputs: $(paste -sd'|' "$TMP_ROOT/out") record: $(cat "$TMP_ROOT/record.json"), want $plain_out $plain_record"
fi
if [[ "$(reads)" == "$EXPECTED_READS" ]]; then ok "the conditional reads are the same reads in the same order"; else fail "reads: $(reads)"; fi
check_calls 7 "a 304 is still one read with one reading"
if [[ "$(grep -c '^304 ' "$TMP_ROOT/rt/api-budget/github-token")" == 2 ]] &&
  grep -qxF 'api -i repos/o/r/actions/runs/9 -H If-None-Match: W/"r1"' "$TMP_ROOT/log" &&
  [[ "$(grep -cxF 'api -i repos/o/r/actions/runs/9 -H If-None-Match: W/"r2"' "$TMP_ROOT/log")" == 1 ]] &&
  [[ "$(tail -n 1 "$TMP_ROOT/log")" == 'api -i repos/o/r/actions/runs/9 -H If-None-Match: W/"r2"' ]] &&
  grep -qxF "api -i repos/o/r/actions/runs/9/jobs?filter=latest&per_page=100 -H If-None-Match: W/\"j1\"" "$TMP_ROOT/log"; then
  ok "each path is re-read with its own last ETag, across the reads of other paths between"
else
  fail "conditional reads: $(grep 'If-None-Match' "$TMP_ROOT/log" | paste -sd'|'), 304 readings: $(grep -c '^304 ' "$TMP_ROOT/rt/api-budget/github-token")"
fi
for moved in "$(run 9 completed "$HEAD" "$RCF" pull_request "$LATER" 2)" "$(run 9 in_progress "$HEAD" "$RCF" pull_request "$LATER" 2)"; do
  STUB_RUN_SEQ="$(run 9 in_progress)
$(run 9)
$moved" STUB_RUN_ETAGS='W/"r1"
W/"r2"
W/"r3"' STUB_JOBS_ETAG='W/"j1"' \
    expect "a conditional recheck answered 200 with $(jq -r '"\(.status) attempt \(.run_attempt)"' <<<"$moved") is left to that re-run" 0 "moved past attempt 1 or is running again"
  check_reran 0 "a changed run at the recheck hands on no job id or record"
  if [[ "$(tail -n 1 "$TMP_ROOT/log")" == 'api -i repos/o/r/actions/runs/9 -H If-None-Match: W/"r2"' ]]; then ok "the recheck asked whether the run changed"; else fail "last read: $(tail -n 1 "$TMP_ROOT/log")"; fi
done
STUB_RUN_SEQ="$(run 9 in_progress)"
expect "a run still going after the limit fails" 1 "::error::run 9 on $HEAD has not finished after 600s"
check_reran 0 "nothing is re-run past the poll limit"
if [[ "$(grep -c '^sleep 60$' "$TMP_ROOT/log")" == 10 ]]; then ok "it stops after 10 minutes of polls"; else fail "polls: $(grep -c '^sleep 60$' "$TMP_ROOT/log")"; fi
check_calls 12 "a 10-minute wait reads the run 10 times"
for st in queued waiting pending; do
  STUB_JOBS="$(cijob "$st" "")"
  expect "a ci-status $st is left to read the reviews when it starts" 0 "ci-status of run 9 has not started"
  check_reran 0 "a $st ci-status is not re-run"
done
STUB_JOBS='{"jobs":[]}'
expect "a run with no ci-status job listed yet is left alone" 0 "has not started"
STUB_RUNS="$(runs "$(run 9)")"
expect "a finished run with no ci-status job fails" 1 "::error::run 9 on $HEAD has no ci-status job to re-run."

STUB_RUNS="$(runs)" STUB_JOBS="$(cijob completed)"
expect "no run on the head yet is left alone" 0 "No pr-require-checks run on $HEAD yet"
check_reran 0 "nothing is re-run with no run"
STUB_RUNS="$(runs "$(run 9)")"

STUB_PR="$(pr closed)"
expect "a closed PR is left alone" 0 "#42 is closed or no longer at $HEAD"
check_reran 0 "a closed PR's ci-status is not re-run"
STUB_PR="$(pr open "${HEAD//0/f}")"
expect "a head the PR moved past is left alone" 0 "no longer at $HEAD"
check_reran 0 "a moved head's ci-status is not re-run"
STUB_PR="$(pr)"
PR_NUMBER='' expect "a review run with no pull request is left alone" 0 "names no pull request"
if [[ -s "$TMP_ROOT/log" ]]; then fail "a run with no pull request read the API"; else ok "a run with no pull request reads nothing"; fi
PR_NUMBER='1;id' expect "a pull request number that is not a number is left alone" 0 "names no pull request"
HEAD_SHA=main expect "a head that is not a commit SHA fails" 1 "::error::the review run's head 'main' is not a commit SHA."
LANE_PATH=.github/workflows/pr-merge.yml expect "a run of another file fails" 1 "::error::'.github/workflows/pr-merge.yml' is not a review lane, an approval relay or PR Verify."
LANE_PATH=.github/workflows/pr-unblock.yml expect "a pr-unblock run is no upstream" 1 "::error::'.github/workflows/pr-unblock.yml' is not a review lane, an approval relay or PR Verify."
LANE_DONE_AT='2026-10-23 10:00' expect "a finish time that is not a UTC timestamp fails" 1 "is not a UTC timestamp."
if [[ -s "$TMP_ROOT/log" ]]; then fail "a bad finish time read the API"; else ok "a bad finish time reads nothing"; fi

export STUB_LIMIT_FILE="$TMP_ROOT/limit" STUB_RESET=1119
STUB_PR="$(pr)" STUB_LANE_RUNS="$(runs "$(run 3 completed "$HEAD" "$SEC")")" STUB_RUNS="$(runs "$(run 9)")" STUB_JOBS="$(cijob completed)" STUB_RUN_SEQ=''
echo 1 >"$STUB_LIMIT_FILE"
expect "a rate-limited read waits for the reset, then re-runs" 0 "Rate limited reading the pull_request runs on $HEAD; waiting 120s for the reset."
check_reran 1 "the read after the reset goes on to the re-run"
if [[ "$(grep -c '^sleep 120$' "$TMP_ROOT/log")" == 1 ]]; then ok "it slept until one second past the reset"; else fail "sleeps: $(grep '^sleep' "$TMP_ROOT/log" | paste -sd'|')"; fi
check_calls 5 "the refused read is counted and its reading kept"
if grep -qx '403 na 0 na 1119 na repos/{repo}/actions/runs' "$TMP_ROOT/rt/api-budget/github-token"; then ok "the refusal's reading names its status and reset"; else fail "readings: $(paste -sd'|' "$TMP_ROOT/rt/api-budget/github-token")"; fi
echo 1 >"$STUB_LIMIT_FILE"
STUB_RETRY_AFTER=30 expect "a retry-after refusal waits that many seconds" 0 "waiting 30s for the reset."
check_reran 1 "the read after retry-after goes on to the re-run"
echo 1 >"$STUB_LIMIT_FILE"
STUB_RESET=1700 expect "a reset past the poll's cap but inside the rate wait waits, then re-runs" 0 "waiting 701s for the reset."
check_reran 1 "the read after a 701 s wait goes on to the re-run"
echo 1 >"$STUB_LIMIT_FILE"
STUB_RESET=1800 expect "a reset past the cap fails, naming the reset" 1 "::error::the token's rate limit blocks reading the pull_request runs on $HEAD until"
check_reran 0 "nothing is re-run when the reset is past the cap"
if grep -q '^sleep' "$TMP_ROOT/log"; then fail "it waited for a reset past the cap"; else ok "a reset past the cap is not waited for"; fi
echo 1 >"$STUB_LIMIT_FILE"
STUB_RUNS="$(runs "$(run 9 in_progress)")" STUB_JOBS="$(cijob in_progress)" STUB_RUN_SEQ="$(run 9 in_progress)"
expect "the reset wait counts toward the poll cap" 1 "has not finished after 600s"
if [[ "$(grep -c '^sleep 60$' "$TMP_ROOT/log")" == 8 ]]; then ok "a 120 s reset wait leaves 8 polls"; else fail "polls: $(grep -c '^sleep 60$' "$TMP_ROOT/log")"; fi
STUB_RUNS="$(runs "$(run 9)")" STUB_JOBS="$(cijob completed)" STUB_RUN_SEQ=''
echo 1 >"$STUB_LIMIT_FILE"
STUB_HEAD_CUT=1 STUB_LIMIT_FILE_ROUTE=1 expect "a rate-limited per-file read after a cut-short listing waits for the reset, then re-runs" 0 \
  "Rate limited reading the pr-review-security-hosted.yml runs on $HEAD; waiting 120s for the reset."
check_reran 1 "the per-file read after the reset goes on to the re-run"
if [[ "$(grep -c '^sleep 120$' "$TMP_ROOT/log")" == 1 && "$(listings head) $(listings file)" == "1 3" ]]; then ok "the refused per-file read is sent again after one wait"; else fail "reads: $(paste -sd'|' "$TMP_ROOT/log")"; fi
echo 1 >"$STUB_LIMIT_FILE"
STUB_HEAD_CUT=1 STUB_LIMIT_FILE_ROUTE=1 STUB_RESET=1800 expect "a rate-limited per-file read with its reset past the cap fails" 1 \
  "::error::the token's rate limit blocks reading the pr-review-security-hosted.yml runs on $HEAD until"
check_reran 0 "nothing is re-run when a per-file read's reset is past the cap"
unset STUB_LIMIT_FILE STUB_RESET
STUB_RUNS="$(runs "$(run 9)")" STUB_JOBS="$(cijob completed)"

export STUB_HEAD_FAIL=1 STUB_LANE_FAIL=1
expect "an unreadable other-lane run list fails" 1 "::error::could not read the pr-review-security-hosted.yml runs on $HEAD; re-run this run."
unset STUB_LANE_FAIL
export STUB_RUNS_FAIL=1
expect "an unreadable run list fails" 1 "::error::could not read the pr-require-checks.yml runs on $HEAD; re-run this run."
unset STUB_RUNS_FAIL STUB_HEAD_FAIL
STUB_RUNS="$(runs "$(run 9 completed "$HEAD" "$RCF" pull_request "$LATER" 2)")" STUB_RUN_SEQ="$(run 9 completed "$HEAD" "$RCF" pull_request "$LATER" 2)"
expect "a run at attempt 2 is re-run as attempt 3" 0 "Re-running ci-status (job 77) of run 9 on $HEAD as attempt 3."
check_reran 1 "the record names attempt 3" "rerun-ci-status-9-3-$HEAD"
want_record="$(jq -cn --arg h "$HEAD" --arg l "$CODE" '{recorder_run_id: 555, run_id: 9, attempt: 3, head_sha: $h, pr_number: 42,
  job_id: 77, lane_path: $l, reason: "the review lanes finished after ci-status read them"}')"
if [[ "$(jq -c . "$TMP_ROOT/record.json")" == "$want_record" ]]; then ok "the record file binds run, attempt, head and reason"; else fail "record: $(cat "$TMP_ROOT/record.json")"; fi
STUB_RUNS="$(runs "$(run 9 in_progress)")" STUB_JOBS="$(cijob in_progress)"
STUB_RUN_SEQ="$(run 9 completed "$HEAD" "$RCF" pull_request "$LATER" 4)"
expect "a polled run names the attempt read after its poll" 0 "as attempt 5."
check_reran 1 "the polled run's record names its attempt then" "rerun-ci-status-9-5-$HEAD"
STUB_RUNS="$(runs "$(jq -c 'del(.run_attempt)' <<<"$(run 9)")")" STUB_JOBS="$(cijob completed)" STUB_RUN_SEQ=''
expect "a run with no attempt number fails" 1 "::error::run 9 on $HEAD reports no attempt number."
check_reran 0 "nothing is handed on without an attempt number"
STUB_RUNS="$(runs "$(run 9)")"

check_unrecorded() {
  if [[ "$(cat "$TMP_ROOT/out")" == "job-id=77" && ! -e "$TMP_ROOT/record.json" ]]; then
    ok "$1"
  else
    fail "$1: outputs: $(paste -sd'|' "$TMP_ROOT/out"), record file: $([[ -e "$TMP_ROOT/record.json" ]] && echo yes || echo no)"
  fi
}
REVIEW_ATTEMPT=2 REVIEW_RERUNNER_ID=$KYLE expect "a review run a listed human re-ran is recorded" 0 "Re-running ci-status (job 77) of run 9 on $HEAD as attempt 2."
check_reran 1 "a listed human's review re-run hands on the record"
REVIEW_ATTEMPT=2 REVIEW_RERUNNER_ID=$STRANGER expect "a review run an unlisted user re-ran is not recorded" 0 "::notice::upstream attempt 2 was started by $STRANGER"
check_unrecorded "an unlisted re-runner's review re-run hands on the job and no record"
REVIEW_ATTEMPT=3 REVIEW_RERUNNER_ID=$LANES_APP expect "a review run a listed bot re-ran is not recorded" 0 "is not a listed human"
check_unrecorded "a bot re-runner's review re-run hands on no record"
REVIEW_ATTEMPT=2 REVIEW_RERUNNER_ID=$KYLE TRUSTED_ACTORS="$TMP_ROOT/absent.json" expect "an unreadable list records nothing" 0 "is not a listed human"
check_unrecorded "an unreadable list hands on no record"
printf '{"actors": [' >"$TMP_ROOT/broken.json"
REVIEW_ATTEMPT=2 REVIEW_RERUNNER_ID=$KYLE TRUSTED_ACTORS="$TMP_ROOT/broken.json" expect "a list that does not parse records nothing" 0 "is not a listed human"
check_unrecorded "a broken list hands on no record"
REVIEW_ATTEMPT=2 REVIEW_RERUNNER_ID='' expect "a re-run with no re-runner id records nothing" 0 "is not a listed human"
check_unrecorded "a missing re-runner id hands on no record"
REVIEW_ATTEMPT='' REVIEW_RERUNNER_ID=$KYLE expect "a review run with no attempt number records nothing" 0 "is not a listed human"
check_unrecorded "a missing review attempt hands on no record"
REVIEW_ATTEMPT=1 REVIEW_RERUNNER_ID=$STRANGER TRUSTED_ACTORS="$TMP_ROOT/absent.json" expect "a first review attempt is recorded without the list" 0 "as attempt 2."
check_reran 1 "a first attempt hands on the record"

ACTIONS_BOT=41898282
record_checks() { grep -c '^record-check ' "$TMP_ROOT/log"; }
REVIEW_ATTEMPT=2 REVIEW_RERUNNER_ID=$ACTIONS_BOT STUB_RECORD_RC=0 expect "a reconciler review re-run with an accepted record is recorded" 0 "as attempt 2."
check_reran 1 "a reconciler re-run hands on the record"
if grep -qx 'record-check 3' "$TMP_ROOT/log"; then ok "the record check is asked about the review run"; else fail "record check calls: $(grep '^record-check' "$TMP_ROOT/log")"; fi
REVIEW_ATTEMPT=2 REVIEW_RERUNNER_ID=$ACTIONS_BOT STUB_RECORD_RC=3 expect "a reconciler review re-run with no accepted record is not recorded" 0 "no reconciler record vouches"
check_unrecorded "a missing or unaccepted reconciler record hands on no record"
REVIEW_ATTEMPT=2 REVIEW_RERUNNER_ID=$ACTIONS_BOT RECONCILER_RECORD="$TMP_ROOT/absent.mjs" expect "an unrunnable record check records nothing" 0 "no reconciler record vouches"
check_unrecorded "an unrunnable record check hands on no record"
REVIEW_ATTEMPT=3 REVIEW_RERUNNER_ID=$ACTIONS_BOT STUB_RECORD_RC=0 expect "a bot review re-run at attempt 3 is not recorded" 0 "no reconciler record vouches"
check_unrecorded "attempt 3 hands on no record"
if [[ "$(record_checks)" == 0 ]]; then ok "attempt 3 never asks the record check"; else fail "attempt 3 asked the record check"; fi
REVIEW_ATTEMPT=2 REVIEW_RERUNNER_ID=$STRANGER STUB_RECORD_RC=0 expect "an unlisted person's attempt 2 is not recorded on a reconciler record" 0 "no reconciler record vouches"
check_unrecorded "a non-bot re-runner hands on no record"
if [[ "$(record_checks)" == 0 ]]; then ok "a non-bot re-runner never asks the record check"; else fail "a non-bot re-runner asked the record check"; fi
REVIEW_ATTEMPT=2 REVIEW_RERUNNER_ID=$ACTIONS_BOT REVIEW_RUN_ID='' STUB_RECORD_RC=0 expect "a reconciler re-run with no review run id is not recorded" 0 "no reconciler record vouches"
check_unrecorded "a missing review run id hands on no record"

APPROVED=.github/workflows/pr-review-approved.yml
BOTH_LANES="$(runs "$(run 3 completed "$HEAD" "$CODE" pull_request "$DONE")" "$(run 4 completed "$HEAD" "$SEC" pull_request "$DONE")")"
STUB_PR="$(pr)" STUB_LANE_RUNS="$BOTH_LANES" STUB_RUNS="$(runs "$(run 9)")" STUB_JOBS="$(cijob completed)" STUB_RUN_SEQ=''

approval_case() { LANE_PATH=$APPROVED REVIEW_RERUNNER_ID="${RERUNNER-$KYLE}" expect "$@"; }
approval_case "a listed person's approval re-runs ci-status" 0 "Re-running ci-status (job 77) of run 9 on $HEAD as attempt 2."
check_reran 1 "the approval's re-run is recorded"
check_calls 4 "an approval reads the head's runs, the jobs, the PR and the run again"
if [[ "$(listings head) $(listings file)" == "1 0" ]]; then ok "both review lanes and pr-require-checks are read from one listing"; else fail "reads: $(paste -sd'|' "$TMP_ROOT/log")"; fi
STUB_HEAD_CUT=1 approval_case "an approval with a cut-short listing re-runs ci-status" 0 "Re-running ci-status (job 77) of run 9 on $HEAD as attempt 2."
if [[ "$(listings head) $(listings file)" == "1 3" ]]; then ok "a cut-short listing reads both lanes' and pr-require-checks' own runs"; else fail "reads: $(paste -sd'|' "$TMP_ROOT/log")"; fi
REVIEW_ATTEMPT=2 approval_case "a re-run of the relay re-runs nothing" 0 "Relay attempt 2 names its re-runner, not the reviewer; nothing to re-run."
check_reran 0 "nothing is re-run for a relay re-run"
if grep -q "^api " "$TMP_ROOT/log"; then fail "a relay re-run reached the API"; else ok "a relay re-run reaches no API"; fi
RERUNNER=$STRANGER approval_case "an unlisted reviewer's approval does nothing" 0 "not a person on the trusted-actor list"
check_reran 0 "nothing is re-run for an unlisted reviewer"
if grep -q "^api " "$TMP_ROOT/log"; then fail "an unlisted reviewer reaches no API: $(paste -sd"|" "$TMP_ROOT/log")"; else ok "an unlisted reviewer reaches no API"; fi
RERUNNER=$LANES_APP approval_case "a listed bot's approval does nothing" 0 "not a person on the trusted-actor list"
if grep -q "^api " "$TMP_ROOT/log"; then fail "a bot reviewer reaches no API: $(paste -sd"|" "$TMP_ROOT/log")"; else ok "a bot reviewer reaches no API"; fi
STUB_LANE_RUNS="$(runs "$(run 3 completed "$HEAD" "$CODE")" "$(run 4 in_progress "$HEAD" "$SEC")")"
approval_case "an approval while a lane runs waits for that lane" 0 "pr-review-security-hosted.yml has not finished on $HEAD"
check_reran 0 "the lane's own completion re-runs ci-status"

STUB_PR="$(pr)" STUB_LANE_RUNS="$(runs "$(run 3 completed "$HEAD" "$SEC")")" STUB_RUNS="$(runs "$(run 9)")" STUB_JOBS="$(cijob completed)"
for seq in "$(run 9 completed "$HEAD" "$RCF" pull_request "$LATER" 2)" "$(run 9 in_progress "$HEAD" "$RCF" pull_request "$LATER" 2)" "$(run 9 in_progress)"; do
  STUB_RUN_SEQ=$seq expect "a run that moved to $(jq -r '"\(.status) attempt \(.run_attempt)"' <<<"$seq") is left to that re-run" 0 "moved past attempt 1 or is running again"
  check_reran 0 "nothing is recorded or re-run over another re-run"
done
STUB_RUN_SEQ=''

lanes_pr() { jq -cn --arg sha "$HEAD" --argjson id "${1:-$LANES_APP}" --arg type "${2:-Bot}" '{state: "open", head: {sha: $sha}, user: {id: $id, type: $type}}'; }
STUB_LANE_RUNS="$BOTH_LANES" STUB_RUNS="$(runs "$(run 9)")" STUB_JOBS="$(cijob completed)"
for proceed in false ''; do
  STUB_PR="$(lanes_pr)"
  LANES_PROCEED=$proceed APP_SENDER_ID=$LANES_APP expect "proceed '${proceed:-unread}': a lanes App PR after a review lane is not re-run" 0 "::notice::the lanes kill switch is on or unread, so ci-status on lanes App #42 is not re-run"
  check_reran 0 "proceed '${proceed:-unread}': no job id or record after a review lane"
  LANES_PROCEED=$proceed APP_SENDER_ID=$LANES_APP approval_case "proceed '${proceed:-unread}': a lanes App PR after an approval is not re-run" 0 "is not re-run; the lost-run reconciler"
  check_reran 0 "proceed '${proceed:-unread}': no job id or record after an approval"
done
STUB_PR="$(pr)"
LANES_PROCEED=false APP_SENDER_ID=$LANES_APP expect "switch on: a person's PR is still re-run" 0 "Re-running ci-status (job 77) of run 9 on $HEAD as attempt 2."
check_reran 1 "switch on: a person's PR gets its job id and record"
for author in "$KYLE Bot" "$LANES_APP User"; do
  STUB_PR="$(lanes_pr "${author% *}" "${author#* }")"
  LANES_PROCEED=false APP_SENDER_ID=$LANES_APP expect "switch on: an author '$author' that is not the lanes App is re-run" 0 "Re-running ci-status (job 77)"
  check_reran 1 "switch on: author '$author' is re-run"
done
STUB_PR="$(lanes_pr)"
LANES_PROCEED=true APP_SENDER_ID=$LANES_APP expect "switch off: a lanes App PR is re-run" 0 "Re-running ci-status (job 77)"
check_reran 1 "switch off: a lanes App PR gets its job id and record"
LANES_PROCEED=false APP_SENDER_ID='' expect "no App id: a readable author is not held, as in ci-status" 0 "Re-running ci-status (job 77)"
check_reran 1 "no App id: re-run"
STUB_PR='{"state":"open","head":{"sha":"'$HEAD'"}}'
LANES_PROCEED=false APP_SENDER_ID=$LANES_APP expect "proceed 'false': an unreadable author is held as the App's" 0 "is not re-run; the lost-run reconciler"
check_reran 0 "an unreadable author: no job id or record"
STUB_PR="$(lanes_pr | jq -c '.user.type = null')"
LANES_PROCEED=false APP_SENDER_ID=$LANES_APP expect "proceed 'false': an unreadable author type is held as the App's" 0 "is not re-run; the lost-run reconciler"
check_reran 0 "an unreadable author type: no job id or record"
STUB_PR="$(lanes_pr)" STUB_RUNS="$(runs "$(run 9 completed "$HEAD" "$RCF" pull_request "$LATER" 2)")" STUB_RUN_SEQ="$(run 9 completed "$HEAD" "$RCF" pull_request "$LATER" 2)"
LANES_PROCEED=false APP_SENDER_ID=$LANES_APP expect "proceed 'false': a lanes App PR's ci-status at attempt 2 is re-run" 0 "Re-running ci-status (job 77) of run 9 on $HEAD as attempt 3."
check_reran 1 "attempt 2: job id and the attempt-3 record" "rerun-ci-status-9-3-$HEAD"
STUB_RUN_SEQ='' STUB_RUNS="$(runs "$(run 9)")"
STUB_PR="$(pr)" STUB_LANE_RUNS="$(runs "$(run 3 completed "$HEAD" "$SEC")")"

STUB_PR="$(pr)" STUB_LANE_RUNS="$(runs "$(run 3 completed "$HEAD" "$SEC")")" STUB_RUNS="$(runs "$(run 9)")" STUB_JOBS="$(cijob completed)"
mkdir -p "$TMP_ROOT/lone/${FIND_SCRIPT%/*}"
cp "$ROOT/$FIND_SCRIPT" "$TMP_ROOT/lone/$FIND_SCRIPT"
REVIEW_ATTEMPT=1 SCRIPT_COPY="$TMP_ROOT/lone/$FIND_SCRIPT" expect "a missing api-budget library still re-runs" 0 "Re-running ci-status (job 77) of run 9"
check_reran 1 "the re-run is handed on without the library"
if [[ ! -e "$TMP_ROOT/rt/api-budget/github-token" ]]; then ok "no reading is kept without the library"; else fail "readings kept without the library"; fi

VERIFY=.github/workflows/pr-verify.yml
VSTEP='Require a pr-verify pass on this head'
vjob() {
  jq -c --arg v "$1" --arg other "${2:-}" --arg st "${3:-completed}" --arg vstep "$VSTEP" '
    .jobs |= map(if .name != "CI Status" then . else
      .id = 77 | .status = $st | .started_at = "2026-10-23T09:50:00Z"
      | .steps |= [.[]
          | if .name == "Fail on the contract or draft policy" and $other != "" then .conclusion = "failure" else . end
          | ., (select(.name == "Require both review lanes on this head" and $v != "absent")
              | {name: $vstep} + (if $v == "" then {} else {conclusion: $v} end))]
      | if $st != "completed" then del(.conclusion)
        elif any(.steps[]; .conclusion == "failure") then .conclusion = "failure" else .conclusion = "success" end
    end)' "$ROOT/plugins/guardrails/hooks/fixtures/pr-require-checks-jobs.json"
}
pv_status() {
  jq -c --arg s "$1" --argjson extra "${2:-0}" --arg pr "${3:-42}" '.combined_status
    | (if $s == "" then . else .statuses += [.statuses[0] + {context: "pr-verify", state: $s, description: "#\($pr): pr-verify \(if $s == "success" then "PASS" else "FAIL" end) on this head"}] | .total_count += 1 end)
    | .total_count += $extra' "$ROOT/.github/scripts/pr-verify/fixtures/status-api.json"
}
vrun() {
  jq -c --argjson id "$1" --arg st "${2:-completed}" --arg sha "$HEAD" --arg at "$DONE" '.workflow_runs[0]
    | .id = $id | .status = $st | .head_sha = $sha | .updated_at = $at | .run_attempt = 1 | .head_repository = {full_name: "o/r"}
    | if $st == "completed" then . else .conclusion = null end' "$ROOT/plugins/guardrails/hooks/fixtures/pr-require-checks-runs.json"
}
vruns() {
  local IFS=,
  jq -c --argjson runs "[$*]" '.workflow_runs = $runs | .total_count = ($runs | length)' "$ROOT/plugins/guardrails/hooks/fixtures/pr-require-checks-runs.json"
}
vpr() {
  jq -c --arg sha "$HEAD" --argjson id "${1:-$KYLE}" --arg type "${2:-User}" '.head.sha = $sha | .user.id = $id | .user.type = $type' \
    "$ROOT/.github/actions/check-trusted-trigger/fixtures/api-pull-42.json"
}
export STUB_STATUS
verify_case() { LANE_PATH=$VERIFY expect "$@"; }
STUB_PR="$(vpr)" STUB_LANE_RUNS="$(vruns)" STUB_RUN_SEQ=''

STUB_RUNS="$(vruns "$(vrun 9 | jq -c '.head_repository.full_name = "someone/fork"')")" STUB_JOBS="$(vjob failure)" STUB_STATUS="$(pv_status success)"
verify_case "a verdict naming a fork head re-runs nothing: its ci-status run is not this repository's" 0 "No pr-require-checks run on $HEAD yet"
check_reran 0 "a fork head on the verify path: no job id or record"
STUB_RUNS="$(vruns "$(vrun 9)")"

STUB_JOBS="$(vjob failure)" STUB_STATUS="$(pv_status success)"
verify_case "a verify step that failed under a pr-verify success is re-run" 0 "ci-status of run 9 ended '$VSTEP' with failure, but pr-verify's status on $HEAD is now success."
check_reran 1 "the verify path hands on the job and its record"
check_calls 5 "the verify path reads the head's runs, the jobs, the status, the PR and the run again"
if grep -qxF "api -i repos/o/r/commits/$HEAD/status?per_page=100" "$TMP_ROOT/log" && [[ "$(listings head) $(listings file)" == "1 0" ]]; then
  ok "the verify path reads the head's combined status once and no review lane"
else
  fail "verify path reads: $(paste -sd'|' "$TMP_ROOT/log")"
fi
want_record="$(jq -cn --arg h "$HEAD" --arg l "$VERIFY" '{recorder_run_id: 555, run_id: 9, attempt: 2, head_sha: $h, pr_number: 42,
  job_id: 77, lane_path: $l, reason: "pr-verify'"'"'s status on the head changed after ci-status read it"}')"
if [[ "$(jq -c . "$TMP_ROOT/record.json")" == "$want_record" ]]; then ok "the verify path's record names PR Verify and its reason"; else fail "record: $(cat "$TMP_ROOT/record.json")"; fi
for state in failure pending error ''; do
  STUB_JOBS="$(vjob success)" STUB_STATUS="$(pv_status "$state")"
  verify_case "a verify step that passed under a pr-verify ${state:-absence} is re-run" 0 "but pr-verify's status on $HEAD is now ${state:-none}."
  check_reran 1 "a pass under a pr-verify ${state:-absence} is re-run"
done
STUB_JOBS="$(vjob failure other)" STUB_STATUS="$(pv_status success)"
verify_case "a verify step that failed beside another hold under a pr-verify success is re-run" 0 "now success."
check_reran 1 "the verify step's own conclusion decides, not the job's"

for pair in 'success success' 'failure failure' 'failure pending'; do
  STUB_JOBS="$(vjob "${pair% *}")" STUB_STATUS="$(pv_status "${pair#* }")"
  verify_case "a verify step that ended ${pair% *} under a pr-verify ${pair#* } is left alone" 0 "with ${pair% *}, and pr-verify's status on $HEAD is ${pair#* }; a re-run can only end the same."
  check_reran 0 "${pair% *} under ${pair#* }: nothing is re-run"
  check_calls 3 "${pair% *} under ${pair#* }: no PR read and no re-run"
done
STUB_JOBS="$(vjob success other)" STUB_STATUS="$(pv_status success)"
verify_case "a job failing on another hold while its verify step passed under a pr-verify success is left alone" 0 "with success, and pr-verify's status on $HEAD is success"
check_reran 0 "another hold's failure is not re-run on a verdict"
STUB_JOBS="$(vjob failure)" STUB_STATUS="$(pv_status success 0 7)"
verify_case "a failed verify step under another pull request's success at the head is left alone, as the step reads it" 0 "with failure, and pr-verify's status on $HEAD is none; a re-run can only end the same."
check_reran 0 "another pull request's success re-runs nothing"
for step in absent skipped; do
  STUB_JOBS="$(vjob "$step")" STUB_STATUS="$(pv_status success)"
  verify_case "a ci-status whose verify step is $step is left alone" 0 "ci-status of run 9 reports '$VSTEP' as $step, so it judged no pr-verify status; nothing to re-run."
  check_reran 0 "a verify step $step: nothing is re-run"
  check_calls 2 "a verify step $step: no status read"
done

STUB_JOBS="$(vjob failure)" STUB_STATUS="$(pv_status success 100)"
verify_case "a status list cut short fails closed" 1 "::error::the commit status of $HEAD did not come back whole; re-run this run."
check_reran 0 "a cut-short status list re-runs nothing"
STUB_STATUS_FAIL=1 verify_case "an unreadable status fails" 1 "::error::could not read the commit status of $HEAD; re-run this run."
check_reran 0 "an unreadable status re-runs nothing"
STUB_STATUS="$(jq -c '.combined_status | .total_count |= tostring' "$ROOT/.github/scripts/pr-verify/fixtures/status-api.json")" verify_case "a status whose count is not a number fails closed" 1 "did not come back whole"

STUB_STATUS="$(pv_status success)" STUB_RUNS="$(vruns "$(vrun 9 in_progress)")" STUB_JOBS="$(vjob '' '' in_progress)"
STUB_JOBS_LATER="$(vjob failure)" STUB_RUN_SEQ="$(vrun 9)"
verify_case "a ci-status still running is polled, then judged on its verify step" 0 "ended '$VSTEP' with failure, but pr-verify's status on $HEAD is now success."
check_reran 1 "a polled run whose verify step failed under a success is re-run"
STUB_JOBS_LATER="$(vjob success)"
verify_case "a polled run whose verify step read the success is left alone" 0 "a re-run can only end the same."
check_reran 0 "a polled run that read the verdict is not re-run"
STUB_JOBS_LATER='' STUB_RUNS="$(vruns "$(vrun 9 queued)")" STUB_JOBS="$(jq -c '.jobs = [] | .total_count = 0' "$ROOT/plugins/guardrails/hooks/fixtures/pr-require-checks-jobs.json")" STUB_RUN_SEQ=''
verify_case "a ci-status that has not started reads the status when it runs" 0 "ci-status of run 9 has not started; it reads the reviews and pr-verify's status when it runs."
check_reran 0 "an unstarted ci-status is not re-run"
STUB_RUNS="$(vruns)"
verify_case "no pr-require-checks run on the head yet" 0 "No pr-require-checks run on $HEAD yet"

STUB_RUNS="$(vruns "$(vrun 9)")" STUB_JOBS="$(vjob failure)" STUB_STATUS="$(pv_status success)"
REVIEW_ATTEMPT=2 REVIEW_RERUNNER_ID=$STRANGER verify_case "a PR Verify run an unlisted user re-ran is not recorded" 0 "is not a listed human"
check_unrecorded "an unlisted re-runner of PR Verify hands on the job and no record"
REVIEW_ATTEMPT=2 REVIEW_RERUNNER_ID=$KYLE verify_case "a PR Verify run a listed human re-ran is recorded" 0 "as attempt 2."
check_reran 1 "a listed human's PR Verify re-run hands on the record"
STUB_PR="$(vpr "$LANES_APP" Bot)"
LANES_PROCEED=false APP_SENDER_ID=$LANES_APP verify_case "switch on: a lanes App PR is not re-run on a verdict" 0 "is not re-run; the lost-run reconciler"
check_reran 0 "switch on: no job id or record on a verdict"
STUB_PR="$(pr)" STUB_LANE_RUNS="$(runs "$(run 3 completed "$HEAD" "$SEC")")" STUB_JOBS="$(cijob completed)"

rerun_expect() {
  local label="$1" want_rc="$2" out rc
  : >"$TMP_ROOT/log"
  out="$(PATH="$TMP_ROOT/bin:$PATH" STUB_LOG="$TMP_ROOT/log" GITHUB_REPOSITORY=o/r JOB_ID="$3" bash -e "$TMP_ROOT/rerun.sh" 2>&1)" && rc=0 || rc=$?
  if [[ "$rc" -ne "$want_rc" ]]; then fail "$label: expected rc=$want_rc got rc=$rc out='$out'"; else ok "$label"; fi
}
rerun_expect "the re-run step re-runs the found job" 0 77
if [[ "$(cat "$TMP_ROOT/log")" == 'api -X POST repos/o/r/actions/jobs/77/rerun' ]]; then ok "it posts one re-run of job 77"; else fail "posts: $(paste -sd'|' "$TMP_ROOT/log")"; fi
rerun_expect "a job id that is not a number fails" 1 '77/../x'
if [[ -s "$TMP_ROOT/log" ]]; then fail "a bad job id reached the API"; else ok "a bad job id reaches no API"; fi
export STUB_RERUN_FAIL=1
rerun_expect "a refused re-run fails the job" 1 77
unset STUB_RERUN_FAIL

test_harness::report
