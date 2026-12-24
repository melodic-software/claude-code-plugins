#!/usr/bin/env bash
# test-scope: .github/scripts/pr-pipeline/resolve-merge.sh .github/scripts/pr-pipeline/lib-verdict.sh .github/scripts/pr-pipeline/dependabot-policy.mjs .github/scripts/pr-pipeline/resolve-review-file.test.sh .github/scripts/pr-pipeline/fixtures/*.json .github/scripts/pr-pipeline/fixtures/*.jsonl docs/conventions/pr-pipeline.yaml
set -uo pipefail
unset RUNNER_TEMP GITHUB_RUN_ID GITHUB_WORKFLOW_REF

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
FIX_DIR="$SELF_DIR/fixtures"
# shellcheck source=/dev/null
. "$REPO_ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/resolve-review-file.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

mkdir -p "$TMP_ROOT/bin"
cat <<'EOF' >"$TMP_ROOT/bin/gh"
#!/usr/bin/env bash
set -euo pipefail
for endpoint in "$@"; do [[ "$endpoint" != repos/* ]] || break; done
case "$endpoint" in
  repos/*/pulls/*/commits*) cat "$MOCK_PR_COMMITS_FILE" ;;
  repos/*/pulls/*/files*) cat "$MOCK_PR_FILES_FILE" ;;
  repos/*/pulls/*) cat "$MOCK_PR_FILE" ;;
  repos/*/actions/runs/*/jobs*) cat "$MOCK_JOBS_FILE" ;;
  repos/*/actions/runs/*/artifacts*)
    if [[ -n "${MOCK_ARTIFACTS_ONCE:-}" ]]; then
      [[ ! -e "$MOCK_ARTIFACTS_ONCE" ]] || exit 1
      : >"$MOCK_ARTIFACTS_ONCE"
    fi
    cat "$MOCK_ARTIFACTS_FILE"
    ;;
  repos/*/actions/artifacts/17641056514/zip) cat "$MOCK_REVIEW_FILE_ZIP" ;;
  repos/*/actions/artifacts/*/zip) cat "$MOCK_ARTIFACT_ZIP_FILE" ;;
  repos/*/actions/runs/*) cat "$MOCK_RUN_FILE" ;;
  repos/*/actions/workflows/pr-require-checks.yml/runs*) echo '{"workflow_runs":[]}' ;;
  repos/*/actions/workflows/on-pull-request-review.yml/runs*) cat "$MOCK_RUNS_FILE" ;;
  repos/*/check-suites/*/check-runs*) cat "$MOCK_CHECKS_FILE" ;;
  *) echo "unexpected gh api endpoint: $endpoint" >&2; exit 2 ;;
esac
EOF
chmod +x "$TMP_ROOT/bin/gh"

REPO="melodic-software/claude-code-plugins"
SHA="$(jq -r '.head.sha' "$FIX_DIR/pr-21065.json")"
RUN_ID="$(jq -r '.id' "$FIX_DIR/workflow-run-47405314875.json")"

write_json() {
  local name="$1"
  cat >"$TMP_ROOT/$name"
  printf '%s\n' "$TMP_ROOT/$name"
}

make_zip() {
  local src="$1" dst="$TMP_ROOT/$2" member="$3"
  python3 -c '
import sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w") as zf:
    zf.write(sys.argv[2], sys.argv[3])
' "$dst" "$src" "$member"
  printf '%s\n' "$dst"
}

assert_has() {
  local hay="$1" needle="$2" msg="$3"
  if grep -qxF "$needle" <<<"$hay"; then
    ok "$msg"
  else
    fail "$msg (expected '$needle', got: $hay)"
  fi
}

assert_only() {
  local got="$1" want="$2" msg="$3"
  if [[ "$got" == "$want" ]]; then
    ok "$msg"
  else
    fail "$msg (expected only '$want', got: $got)"
  fi
}

POLICY_JSON="$(
  write_json dependabot-policy.json <<'EOF'
{
  "schemaVersion": 2,
  "fastTrack": { "npm": [], "github-actions": [], "own": ["melodic-software/*"] },
  "autoMerge": { "ecosystems": ["npm"], "publishers": {}, "reviewOnly": [], "excludeSemverMajor": true }
}
EOF
)"
RUN_PASS="$(jq '.conclusion = "success"' "$FIX_DIR/workflow-run-47405314875.json" | write_json run-pass.json)"
CHECKS_RUN_PASS="$(jq '.path = ".github/workflows/pr-require-checks.yml" | .event = "pull_request"' "$RUN_PASS" | write_json checks-run-pass.json)"
RUNS_REVIEWED="$(jq '.workflow_runs = [.workflow_runs[0] | .event = "pull_request_target" | .conclusion = "success"]' "$FIX_DIR/workflow-runs-21065.json" | write_json runs-reviewed.json)"
PR_DEPENDABOT="$(jq '.user = {"login":"dependabot[bot]","id":49699333} | .title = "chore(deps): Bump mermaid from 12.4.0 to 12.4.1 in /lib/cdn-pins" | .body = "Updates `mermaid` from 12.4.0 to 12.4.1" | .head.ref = "dependabot/npm_and_yarn/lib/cdn-pins/mermaid-12.4.1" | .commits = 1 | .changed_files = 1' "$FIX_DIR/pr-21065.json" | write_json pr-dependabot.json)"
COMMITS_DEPENDABOT="$(jq -n --arg sha "$SHA" '[{"sha":$sha,"author":{"id":49699333,"login":"dependabot[bot]"},"committer":{"id":19864447},"commit":{"message":"chore(deps): Bump mermaid from 12.4.0 to 12.4.1\n\nBumps [mermaid](https://example.invalid/mermaid) from 12.4.0 to 12.4.1.\n\n---\nupdated-dependencies:\n- dependency-name: mermaid\n  dependency-version: 12.4.1\n  update-type: version-update:semver-patch\n...","verification":{"verified":true,"reason":"valid"}}}]' | write_json commits-dependabot.json)"
FILES_AUTO="$(write_json files-auto.json <<<'[{"filename":"lib/cdn-pins/package.json"}]')"
FILES_PROTECTED="$(write_json files-protected.json <<<'[{"filename":".github/requirements-relock.txt"}]')"
FILES_LIKE_REASON="$(write_json files-like-reason.json <<<'[{"filename":"docs/a,policy-unreadable:b,commits-unavailable"}]')"
CFG_REVIEWS_OFF="$(write_json cfg-reviews-off.json <<<'{"stages":{"code-review":{"enabled":false},"security-review":{"enabled":false}}}')"

TELEMETRY_PASS="$(jq -c --arg run "$RUN_ID" '
  if .schemaVersion == 1 then
    .runRef.id = $run | .dispatchMetadata.runId = $run | .workItemRef.id = "21065" | .dispatchMetadata.entityId = "21065"
  elif .resourceSpans then
    (.resourceSpans[0].scopeSpans[0].spans[0].attributes[] | select(.key == "cicd.pipeline.run.id") | .value.stringValue) = $run
  else . end' "$FIX_DIR/telemetry-49929971609.jsonl" | write_json telemetry-pass.jsonl)"
ZIP_PASS="$(make_zip "$TELEMETRY_PASS" telemetry-pass.zip telemetry.jsonl)"
ARTIFACTS_NO_REVIEW_FILE="$FIX_DIR/artifacts-47405314875.json"
ARTIFACTS_REVIEWED="$(jq --argjson run "$RUN_ID" '.artifacts += [{"id":17641056514,"name":"automation-review-state-21065-\($run)-1","expired":false,"workflow_run":{"id":$run}}]' "$ARTIFACTS_NO_REVIEW_FILE" | write_json artifacts-reviewed.json)"
REVIEW_FILE_PASS="$(jq --argjson run "$RUN_ID" --arg sha "$SHA" '.pr_number = 21065 | .run_id = $run | .head_sha = $sha' "$FIX_DIR/review-state-51280422056.json" | write_json review-file-pass.json)"

review_file_zip() {
  local name="$1" filter="$2"
  make_zip "$(jq "$filter" "$REVIEW_FILE_PASS" | write_json "$name.json")" "$name.zip" review-state.json
}

without_reviewer() {
  local name="$1" provenance="$2"
  review_file_zip "$name" '(.code_review, .security_review) |= (.verdict = "skip" | .provenance = "'"$provenance"'" | .partitions[0] |= (.verdict = "skip" | .provenance = "'"$provenance"'"))'
}

REVIEW_ZIP_PASS="$(review_file_zip review-passed .)"
REVIEW_ZIP_FALLBACK="$(review_file_zip review-fallback '(.code_review, .security_review).partitions[0].provenance = "fallback"')"
REVIEW_ZIP_DEGRADED="$(without_reviewer review-degraded degraded-deterministic)"
REVIEW_ZIP_OFF="$(without_reviewer review-off automation-off-deterministic)"
REVIEW_ZIP_CODE_ONLY="$(review_file_zip review-code-only '.security_review |= (.verdict = "skip" | .provenance = "automation-off-deterministic")')"
REVIEW_ZIP_SECURITY_ONLY="$(review_file_zip review-security-only '.code_review |= (.verdict = "skip" | .provenance = "automation-off-deterministic")')"

review_tier() {
  local event="$1" review_zip="$2" out="$TMP_ROOT/out.txt"
  shift 2
  local -a trigger=(EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)
  case "$event" in
    checks) trigger+=(MOCK_RUN_FILE="$CHECKS_RUN_PASS" WR_RUN_PATH=.github/workflows/pr-require-checks.yml) ;;
    review) trigger+=(MOCK_RUN_FILE="$RUN_PASS" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml) ;;
    *) trigger=(EVENT_NAME="$event" INPUT_PR=21065) ;;
  esac
  : >"$out"
  env PATH="$TMP_ROOT/bin:$PATH" GITHUB_REPOSITORY="$REPO" GITHUB_OUTPUT="$out" PIPELINE_CONFIG_FILE="$REPO_ROOT/docs/conventions/pr-pipeline.yaml" \
    MOCK_PR_FILE="$PR_DEPENDABOT" MOCK_PR_COMMITS_FILE="$COMMITS_DEPENDABOT" MOCK_PR_FILES_FILE="$FILES_PROTECTED" MOCK_RUNS_FILE="$RUNS_REVIEWED" \
    MOCK_JOBS_FILE="$FIX_DIR/jobs-49664498092.json" MOCK_CHECKS_FILE="$FIX_DIR/check-runs-128195815879-verdict.json" \
    MOCK_ARTIFACTS_FILE="$ARTIFACTS_REVIEWED" MOCK_REVIEW_FILE_ZIP="$review_zip" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
    STANDARDS_POLICY_FILE="$POLICY_JSON" AUTOMATION_CONFIG_FILE="$REPO_ROOT/automation.json" "${trigger[@]}" "$@" \
    bash "$SELF_DIR/resolve-merge.sh" >/dev/null
  cat "$out"
}

assert_waits() {
  local event="$1" review_zip="$2" msg="$3" res
  shift 3
  res="$(review_tier "$event" "$review_zip" "$@")"
  case "$event" in
    checks | pull_request_target) assert_only "$res" "proceed=false" "review-tier Dependabot PR waits on $event: $msg" ;;
    *) assert_has "$res" "pipeline-outcome=hold" "review-tier Dependabot PR is on hold on $event: $msg" ;;
  esac
}

for event in checks pull_request_target review workflow_dispatch; do
  for review_zip in "$REVIEW_ZIP_PASS" "$REVIEW_ZIP_FALLBACK"; do
    res="$(review_tier "$event" "$review_zip")"
    assert_has "$res" "pipeline-outcome=pass" "review-tier Dependabot PR passes on $event when a reviewer passed both reviews (${review_zip##*/})"
  done
  assert_waits "$event" "$REVIEW_ZIP_DEGRADED" "both reviews stopped at a usage limit, although their jobs are green"
  assert_waits "$event" "$REVIEW_ZIP_DEGRADED" "the provider is switched off" ANTHROPIC_PROVIDER_DISABLED=true
  assert_waits "$event" "$REVIEW_ZIP_OFF" "both reviews are switched off" PR_REVIEW_DISABLED=true SECURITY_REVIEW_DISABLED=true
  assert_waits "$event" "$REVIEW_ZIP_OFF" "both review stages are off in automation.json" AUTOMATION_CONFIG_FILE="$CFG_REVIEWS_OFF"
  assert_waits "$event" "$REVIEW_ZIP_CODE_ONLY" "only the code review ran" SECURITY_REVIEW_DISABLED=true
  assert_waits "$event" "$REVIEW_ZIP_SECURITY_ONLY" "only the security review ran" PR_REVIEW_DISABLED=true
  assert_waits "$event" "$REVIEW_ZIP_PASS" "the run has no review file" MOCK_ARTIFACTS_FILE="$ARTIFACTS_NO_REVIEW_FILE"
done
while IFS='|' read -r name filter; do
  assert_waits checks "$(review_file_zip "review-${name// /-}" "$filter")" "$name"
done <<'EOF'
a pass reused from an earlier run|.code_review.provenance = "carried-forward:0123456789ab"
one part reused from an earlier run|.code_review.partitions += [.code_review.partitions[0] + {"provenance": "carried-forward:0123456789ab"}]
a pass from Codex|.security_review.provenance = "codex-fallback"
a review without a part|.code_review.partitions = []
the review file of another repository|.repository = "melodic-software/standards"
the review file of another pull request|.pr_number = 1
the review file of another run|.run_id = 1
the review file of another attempt|.run_attempt = 2
the review file of another commit|.head_sha = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
the review file of another base branch|.base_ref = "feat/parent"
an empty review file|empty
EOF
for event in review workflow_dispatch; do
  rm -f "$TMP_ROOT/artifacts-read"
  res="$(review_tier "$event" "$REVIEW_ZIP_PASS" MOCK_ARTIFACTS_ONCE="$TMP_ROOT/artifacts-read")"
  assert_only "$res" "proceed=false" "an unreadable artifact list only skips on $event"
  res="$(review_tier "$event" "$ZIP_PASS")"
  assert_only "$res" "proceed=false" "an unreadable review file only skips on $event"
  res="$(review_tier "$event" "$REVIEW_ZIP_OFF" STANDARDS_POLICY_FILE= MOCK_PR_FILES_FILE="$FILES_AUTO")"
  assert_only "$res" "proceed=false" "an unreadable Dependabot policy only skips on $event"
  res="$(review_tier "$event" "$REVIEW_ZIP_OFF" STANDARDS_POLICY_FILE=)"
  assert_has "$res" "pipeline-outcome=hold" "a protected path holds on $event while the Dependabot policy is unreadable"
  res="$(review_tier "$event" "$REVIEW_ZIP_OFF" MOCK_PR_FILES_FILE="$FILES_LIKE_REASON")"
  assert_has "$res" "pipeline-outcome=hold" "a file name that looks like a policy reason holds on $event"
done

res="$(review_tier review "$REVIEW_ZIP_OFF" MOCK_PR_FILES_FILE="$FILES_AUTO")"
assert_has "$res" "pipeline-outcome=pass" "auto-tier Dependabot PR follows the policy after its Review Pull Request run"

test_harness::report
