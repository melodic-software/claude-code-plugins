#!/usr/bin/env bash
# test-scope: .github/workflows/pr-require-checks.yml automation.json scripts/ci-require-automation-verdict.sh .github/scripts/pr-pipeline/dependabot-policy.mjs scripts/fixtures/ci-automation-verdict/workflow-runs-rerun-empty-prs.json scripts/fixtures/ci-automation-verdict/workflow-runs-on-pull-request-review.json scripts/fixtures/ci-automation-verdict/check-runs-review-publish-verdict.json scripts/fixtures/ci-automation-verdict/artifacts-review-run.json scripts/fixtures/ci-automation-verdict/pull-dependabot-fragments.json scripts/fixtures/ci-automation-verdict/commits-dependabot-fragments.json scripts/fixtures/ci-automation-verdict/files-dependabot-fragments.json
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/pr-require-checks.yml"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"
# shellcheck source=lib/ci-step.sh
. "$ROOT/scripts/lib/ci-step.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

NAME='Require review pull request verdict on this head'
step="$(ci_step::read "$WORKFLOW" "$NAME" "$TMP_ROOT/body.sh")" || ci_step::abort "$WORKFLOW" "$NAME"
if [[ "$step" == *"github.event_name == 'pull_request' || github.event_name == 'merge_group'"* && "$step" == *"github.event.pull_request.draft != true"* && "$step" != *"continue-on-error"* ]]; then
  ok "step runs on non-draft pull_request and merge_group and never continues on error"
else
  fail "step condition or fail-closed policy drifted"
fi

mkdir -p "$TMP_ROOT/standards/components/dependabot-policy"
cat >"$TMP_ROOT/standards/components/dependabot-policy/policy.json" <<'EOF'
{
  "schemaVersion": 2,
  "fastTrack": { "npm": ["@anthropic-ai/claude-code"], "github-actions": ["anthropics/*"], "own": ["melodic-software/*"] },
  "autoMerge": {
    "ecosystems": ["github-actions", "npm", "pip", "uv", "nuget"],
    "publishers": { "actions/*": { "tier": "auto" }, "github/*": { "tier": "auto" }, "anthropics/*": { "tier": "auto" } },
    "reviewOnly": [
      { "repository": "o/r", "ecosystem": "npm", "directory": "/plugins/sql-server", "dependency": "tedious" }
    ],
    "excludeSemverMajor": true
  }
}
EOF

cat >"$TMP_ROOT/gh-read.sh" <<'EOF'
gh_read() {
  local endpoint="$1"
  printf '%s\n' "$*" >>"$STUB_LOG"
  case "$endpoint" in
    repos/*/pulls/*/files*)
      [[ "${STUB_FAIL:-}" != files ]] || return 1
      printf '%s\n' "$STUB_FILES"
      ;;
    repos/*/pulls/*/commits*)
      [[ "${STUB_FAIL:-}" != commits ]] || return 1
      printf '%s\n' "$STUB_COMMITS"
      ;;
    repos/*/pulls/*)
      [[ "${STUB_FAIL:-}" != pull ]] || return 1
      if [[ "${2:-}" == --jq ]]; then
        jq -c --arg sha "${STUB_PULL_SHA:-}" --arg repo "${STUB_PULL_REPO:-}" --arg author "${STUB_PULL_AUTHOR:-}" --argjson changed "${STUB_PULL_CHANGED:-1}" --arg base "${STUB_PULL_BASE#refs/heads/}" \
          '.head.sha = $sha | .head.repo.full_name = $repo | .user.login = $author | .changed_files = $changed | if $base == "" then del(.base.ref) else .base.ref = $base end' "$STUB_PULL" | jq -rc "$3"
      else
        printf '%s\n' "$STUB_PR_DETAIL"
      fi
      ;;
    repos/*/actions/workflows/on-pull-request-review.yml/runs*)
      [[ "${STUB_FAIL:-}" != runs ]] || return 1
      printf '%s\n' "$STUB_RUNS"
      ;;
    repos/*/actions/runs/*/artifacts*)
      [[ "${STUB_FAIL:-}" != artifacts && "$*" == *--paginate* ]] || return 1
      if [[ -n "${STUB_ARTIFACTS:-}" ]]; then
        printf '%s\n' "$STUB_ARTIFACTS"
        return 0
      fi
      local run_id="${endpoint#repos/*/actions/runs/}"
      run_id="${run_id%%/*}"
      jq -c --argjson id "$run_id" --arg pr "${STUB_ARTIFACT_PR:-$pr}" '
        {artifacts: [first(.workflow_runs // [] | .[] | select(.id == $id and .run_attempt != null))
          | {name: "automation-otel-review-\($pr)-\($id)-\(.run_attempt)", expired: false, workflow_run: {id: $id}}]}
      ' <<<"$STUB_RUNS"
      ;;
    repos/*/check-suites/*/check-runs*)
      [[ "${STUB_FAIL:-}" != checks ]] || return 1
      if [[ -n "${STUB_CHECKS_BY_SUITE:-}" ]]; then
        local suite_num="${endpoint#*check-suites/}"
        suite_num="${suite_num%%/check-runs*}"
        [[ "${STUB_FAIL_SUITE:-}" != "$suite_num" ]] || return 1
        jq -c --arg sid "$suite_num" '.[$sid] // {"check_runs":[]}' <<<"$STUB_CHECKS_BY_SUITE"
      else
        printf '%s\n' "$STUB_CHECKS"
      fi
      ;;
    *) return 1 ;;
  esac
}
EOF

mkdir -p "$TMP_ROOT/bin"
cat >"$TMP_ROOT/bin/gh" <<'EOF'
#!/usr/bin/env bash
printf 'gh %s\n' "$*" >>"$STUB_LOG"
[[ "$1" == api ]] || exit 1
shift
[[ "$1" != --paginate ]] || shift
pr="$PR_NUMBER"
if [[ "$EVENT_NAME" == merge_group && "$GITHUB_REF" =~ /pr-([0-9]+)-[0-9a-f]{40}$ ]]; then
  pr="${BASH_REMATCH[1]}"
fi
case "$1" in
  repos/*/actions/runs/*/artifacts*)
    [[ "${STUB_FAIL:-}" != artifacts ]] || exit 1
    run="${1#*actions/runs/}"
    run="${run%%/*}"
    jq -nc --argjson run "$run" --arg pr "$pr" '{artifacts: [range(1; 6) as $a | {id: ($run * 10 + $a), name: "automation-otel-review-\($pr)-\($run)-\($a)", expired: false, workflow_run: {id: $run}}]}'
    ;;
  repos/*/actions/artifacts/*/zip)
    [[ "${STUB_FAIL:-}" != telemetry ]] || exit 1
    id="${1#*actions/artifacts/}"
    id="${id%%/*}"
    run=$((id / 10))
    attempt=$((id % 10))
    dir="$(mktemp -d)"
    bases="${STUB_RECORDED_BASE-main}"
    by_run="$(jq -r --arg run "$run" '.[$run] // empty' <<<"${STUB_BASE_BY_RUN:-{\}}")"
    [[ -z "$by_run" ]] || bases="$by_run"
    jq -c --arg run "$run" --argjson attempt "$attempt" --arg pr "$pr" --arg bases "$bases" '
      if .eventType == "stage.completed" and .stage == "review" then
        (.runRef.id, .dispatchMetadata.runId) = $run
        | (.runRef.attempt, .dispatchMetadata.runAttempt) = $attempt
        | (.workItemRef.id, .dispatchMetadata.entityId) = $pr
        | if $bases == "~none" then del(.dispatchMetadata.baseRef) else ($bases | split(" ")[]) as $base | .dispatchMetadata.baseRef = $base end
      else . end' "$STUB_TELEMETRY" >"$dir/telemetry.jsonl"
    python3 -c 'import sys, zipfile; zipfile.ZipFile(sys.stdout.buffer, "w").write(sys.argv[1], "telemetry.jsonl")' "$dir/telemetry.jsonl"
    rm -rf "$dir"
    ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$TMP_ROOT/bin/gh"
cat >"$TMP_ROOT/bin/sleep" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${SLEEP_LOG:-/dev/null}"
exit 0
EOF
chmod +x "$TMP_ROOT/bin/sleep"

FIXTURES="$ROOT/scripts/fixtures/ci-automation-verdict"
CAPTURED_RERUN_FILE="$FIXTURES/workflow-runs-rerun-empty-prs.json"
CAPTURED_REVIEW_RUN_FILE="$FIXTURES/workflow-runs-on-pull-request-review.json"
CAPTURED_REVIEW_VERDICT_FILE="$FIXTURES/check-runs-review-publish-verdict.json"
CAPTURED_REVIEW_RUNS="$(<"$CAPTURED_REVIEW_RUN_FILE")"
CAPTURED_REVIEW_VERDICT_FAIL="$(<"$CAPTURED_REVIEW_VERDICT_FILE")"
CAPTURED_REVIEW_VERDICT_PASS="$(jq -c '.check_runs[0].conclusion = "success"' "$CAPTURED_REVIEW_VERDICT_FILE")"
LEGACY_NAME_CHECKS="$(jq -c '.check_runs[0].name = "PR Pipeline / Publish Pipeline Verdict" | .check_runs[0].conclusion = "success"' "$CAPTURED_REVIEW_VERDICT_FILE")"
CAPTURED_REVIEW_HEAD="$(jq -r '.workflow_runs[0].head_sha' "$CAPTURED_REVIEW_RUN_FILE")"
CAPTURED_REVIEW_REPO="$(jq -r '.workflow_runs[0].head_repository.full_name' "$CAPTURED_REVIEW_RUN_FILE")"
CAPTURED_REVIEW_PR="$(jq -r '.workflow_runs[0].pull_requests[0].number' "$CAPTURED_REVIEW_RUN_FILE")"
CAPTURED_REVIEW_SUITE="$(jq -r '.workflow_runs[0].check_suite_id' "$CAPTURED_REVIEW_RUN_FILE")"
captured_review_variants() {
  jq -c --arg spec "$*" '
    .workflow_runs[0] as $run
    | .workflow_runs = [$spec | split(" ")[] | split(":") as $f
        | $run + {id: ($f[0] | tonumber),
            check_suite_id: (if $f[1] == "null" then null else ($f[1] | tonumber) end),
            event: $f[2], status: $f[3],
            conclusion: (if $f[4] == "null" then null else $f[4] end),
            html_url: ($run.html_url | sub("/runs/[0-9]+$"; "/runs/\($f[0])"))}]
    | .total_count = (.workflow_runs | length)' "$CAPTURED_REVIEW_RUN_FILE"
}
CAPTURED_REVIEW_RUN_BASE_URL="$(jq -r '.workflow_runs[0].html_url | sub("/[0-9]+$"; "")' "$CAPTURED_REVIEW_RUN_FILE")"
DUAL_EVENT_NOOP_SUCCESS_NEWER="$(captured_review_variants 15:505:pull_request:completed:success 25:525:pull_request_target:completed:success)"
SAME_EVENT_NOOP_SUCCESS_NEWER="$(captured_review_variants 15:505:pull_request:completed:success 25:525:pull_request:completed:success)"
DUAL_EVENT_NOOP_NEWER_TWIN_CANCELLED="$(captured_review_variants 15:505:pull_request:completed:success 20:520:pull_request:completed:cancelled 25:525:pull_request_target:completed:success)"
DUAL_EVENT_NOOP_NEWER_TWIN_IN_PROGRESS="$(captured_review_variants 15:505:pull_request:completed:success 20:520:pull_request:in_progress:null 25:525:pull_request_target:completed:success)"
DUAL_EVENT_NOOP_TWIN_NULL_SUITE="$(captured_review_variants 15:null:pull_request:completed:success 25:525:pull_request_target:completed:success)"
LABEL_NOOPS_BOTH_EVENTS_NEWER="$(captured_review_variants 15:505:pull_request:completed:success 20:520:pull_request_target:completed:success 25:525:pull_request:completed:success 30:530:pull_request_target:completed:success)"
LABEL_NOOPS_OVER_CANCELLED_INTERMEDIATE="$(captured_review_variants 15:505:pull_request:completed:success 20:520:pull_request:completed:cancelled 25:525:pull_request:completed:success 30:530:pull_request_target:completed:success)"
LATEST_CANCELLED_OVER_PASS="$(captured_review_variants 15:505:pull_request:completed:success 20:520:pull_request:completed:cancelled)"
TWENTY_TWO_NOOPS_OVER_PASS="$(captured_review_variants 15:505:pull_request:completed:success 20:520:pull_request:completed:success 21:521:pull_request_target:completed:success 22:522:pull_request:completed:success 23:523:pull_request_target:completed:success 24:524:pull_request:completed:success 25:525:pull_request_target:completed:success 26:526:pull_request:completed:success 27:527:pull_request_target:completed:success 28:528:pull_request:completed:success 29:529:pull_request_target:completed:success 30:530:pull_request:completed:success 31:531:pull_request_target:completed:success 32:532:pull_request:completed:success 33:533:pull_request_target:completed:success 34:534:pull_request:completed:success 35:535:pull_request_target:completed:success 36:536:pull_request:completed:success 37:537:pull_request_target:completed:success 38:538:pull_request:completed:success 39:539:pull_request_target:completed:success 40:540:pull_request:completed:success 41:541:pull_request_target:completed:success | jq -c '{total_count, workflow_runs: [.workflow_runs[] | {id, check_suite_id, run_attempt, path, head_sha, head_repository: {full_name: .head_repository.full_name}, event, pull_requests: [.pull_requests[] | {number}], referenced_workflows, status, conclusion, html_url}]}')"
NEWER_FAILED_VERDICT_BETWEEN="$(captured_review_variants 15:505:pull_request_target:completed:success 20:520:pull_request:completed:failure 25:525:pull_request:completed:success)"
NEWER_FAILED_RUN_NO_VERDICT_BETWEEN="$(captured_review_variants 15:505:pull_request:completed:success 20:520:pull_request:completed:failure 25:525:pull_request:completed:success)"
ALL_NOOPS_BOTH_EVENTS="$(captured_review_variants 15:505:pull_request_target:completed:success 25:525:pull_request:completed:success)"
CAPTURED_HEAD="$(jq -r '.workflow_runs[0].head_sha' "$CAPTURED_RERUN_FILE")"
CAPTURED_REPO="$(jq -r '.workflow_runs[0].head_repository.full_name' "$CAPTURED_RERUN_FILE")"

HEAD="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
BASE="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
REF="refs/heads/gh-readonly-queue/main/pr-42-$BASE"
GOOD_CHECKS='{"check_runs":[{"id":900,"name":"Review Pull Request / Publish Pipeline Verdict","app":{"slug":"github-actions"},"status":"completed","conclusion":"success"}]}'
SKIPPED_CHECKS='{"check_runs":[{"id":901,"name":"Review Pull Request / Publish Pipeline Verdict","app":{"slug":"github-actions"},"status":"completed","conclusion":"skipped"}]}'
IN_PROGRESS_CHECKS="$(jq -c '.check_runs[0].status = "in_progress" | .check_runs[0].conclusion = null' "$CAPTURED_REVIEW_VERDICT_FILE")"
FOREIGN_CHECKS='{"check_runs":[{"id":902,"name":"Review Pull Request / Publish Pipeline Verdict","app":{"slug":"third-party-app"},"status":"completed","conclusion":"success"}]}'
FAILED_CHECKS="$(jq -c '.check_runs[0].conclusion = "failure"' "$CAPTURED_REVIEW_VERDICT_FILE")"
CANCELLED_CHECKS="$(jq -c '.check_runs[0].conclusion = "cancelled"' "$CAPTURED_REVIEW_VERDICT_FILE")"
EMPTY_CHECKS='{"check_runs":[]}'
REF_WF='[{"path":"melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main","ref":"refs/heads/main"}]'
SPOOF_REF_WF='[{"path":"evil/ci-workflows/.github/workflows/review-pull-request.yml@main","ref":"refs/heads/main"}]'
PRS='[{"number":42}]'
OTHER_PRS='[{"number":999}]'

DEP_PR_AUTO='{"user":{"login":"dependabot[bot]","id":49699333},"title":"chore(deps): Bump mermaid from 12.4.0 to 12.4.1","body":"","head":{"ref":"dependabot/npm_and_yarn/mermaid-12.4.1"},"commits":1,"changed_files":1}'
DEP_COMMITS_AUTO='[{"sha":"'"$HEAD"'","author":{"id":49699333,"login":"dependabot[bot]"},"committer":{"id":19864447},"commit":{"message":"chore(deps): Bump mermaid from 12.4.0 to 12.4.1\n\nBumps [mermaid](https://example.invalid/mermaid) from 12.4.0 to 12.4.1.\n\n---\nupdated-dependencies:\n- dependency-name: mermaid\n  dependency-version: 12.4.1\n  update-type: version-update:semver-patch\n...","verification":{"verified":true,"reason":"valid"}}}]'
DEP_PR_REVIEW_ONLY='{"user":{"login":"dependabot[bot]","id":49699333},"title":"chore(deps): Bump tedious from 18.0.0 to 18.0.1","body":"","head":{"ref":"dependabot/npm_and_yarn/plugins/sql-server/tedious-18.0.1"},"commits":1,"changed_files":1}'
DEP_COMMITS_REVIEW_ONLY='[{"sha":"'"$HEAD"'","author":{"id":49699333,"login":"dependabot[bot]"},"committer":{"id":19864447},"commit":{"message":"chore(deps): Bump tedious from 18.0.0 to 18.0.1\n\nBumps [tedious](https://example.invalid/tedious) from 18.0.0 to 18.0.1.\n\n---\nupdated-dependencies:\n- dependency-name: tedious\n  dependency-version: 18.0.1\n  update-type: version-update:semver-patch\n...","verification":{"verified":true,"reason":"valid"}}}]'
DEP_PR_MAJOR='{"user":{"login":"dependabot[bot]","id":49699333},"title":"chore(deps): Bump mermaid from 12.4.0 to 13.0.0","body":"","head":{"ref":"dependabot/npm_and_yarn/mermaid-13.0.0"},"commits":1,"changed_files":1}'
DEP_COMMITS_MAJOR='[{"sha":"'"$HEAD"'","author":{"id":49699333,"login":"dependabot[bot]"},"committer":{"id":19864447},"commit":{"message":"chore(deps): Bump mermaid from 12.4.0 to 13.0.0\n\nBumps [mermaid](https://example.invalid/mermaid) from 12.4.0 to 13.0.0.\n\n---\nupdated-dependencies:\n- dependency-name: mermaid\n  dependency-version: 13.0.0\n  update-type: version-update:semver-major\n...","verification":{"verified":true,"reason":"valid"}}}]'
RELEASE_PR_VALID='{"user":{"login":"melodic-release[bot]","id":337859524},"head":{"ref":"release/plugins","sha":"'"$HEAD"'","repo":{"full_name":"o/r"}},"commits":1,"changed_files":3}'
RELEASE_PR_SPOOF_ID='{"user":{"login":"melodic-release[bot]","id":999999},"head":{"ref":"release/plugins","sha":"'"$HEAD"'","repo":{"full_name":"o/r"}},"commits":1,"changed_files":3}'
RELEASE_PR_WRONG_BRANCH='{"user":{"login":"melodic-release[bot]","id":337859524},"head":{"ref":"feat/not-release","sha":"'"$HEAD"'","repo":{"full_name":"o/r"}},"commits":1,"changed_files":3}'
RELEASE_PR_FORK_REPO='{"user":{"login":"melodic-release[bot]","id":337859524},"head":{"ref":"release/plugins","sha":"'"$HEAD"'","repo":{"full_name":"evil/r"}},"commits":1,"changed_files":3}'
RELEASE_PR_TWO_COMMITS='{"user":{"login":"melodic-release[bot]","id":337859524},"head":{"ref":"release/plugins","sha":"'"$HEAD"'","repo":{"full_name":"o/r"}},"commits":2,"changed_files":3}'
RELEASE_COMMITS_VALID='[{"sha":"'"$HEAD"'","author":{"id":337859524,"login":"melodic-release[bot]"},"committer":{"id":19864447,"login":"web-flow"},"commit":{"verification":{"verified":true,"reason":"valid"}}}]'
CAPTURED_RELEASE_PR_VALID="$(jq -c --arg sha "$CAPTURED_REVIEW_HEAD" --arg repo "$CAPTURED_REVIEW_REPO" '.head.sha = $sha | .head.repo.full_name = $repo' <<<"$RELEASE_PR_VALID")"
CAPTURED_RELEASE_COMMITS_VALID="$(jq -c --arg sha "$CAPTURED_REVIEW_HEAD" '.[0].sha = $sha' <<<"$RELEASE_COMMITS_VALID")"
RELEASE_COMMITS_HUMAN='[{"sha":"'"$HEAD"'","author":{"id":153232337,"login":"kyle-sexton"},"committer":{"id":19864447,"login":"web-flow"},"commit":{"verification":{"verified":true,"reason":"valid"}}}]'
RELEASE_COMMITS_UNVERIFIED='[{"sha":"'"$HEAD"'","author":{"id":337859524,"login":"melodic-release[bot]"},"committer":{"id":19864447,"login":"web-flow"},"commit":{"verification":{"verified":false,"reason":"unsigned"}}}]'
RELEASE_FILES_VALID='[{"filename":".changes/user-interface/fix-a.md","status":"removed"},{"filename":"plugins/user-interface/.claude-plugin/plugin.json","status":"modified"},{"filename":"plugins/user-interface/CHANGELOG.md","status":"modified"}]'
RELEASE_FILES_NON_RELEASE='[{"filename":".changes/user-interface/fix-a.md","status":"removed"},{"filename":"plugins/user-interface/.claude-plugin/plugin.json","status":"modified"},{"filename":"plugins/user-interface/hooks/run.sh","status":"modified"}]'
RELEASE_FILES_MODIFIED_FRAGMENT='[{"filename":".changes/user-interface/fix-a.md","status":"modified"},{"filename":"plugins/user-interface/.claude-plugin/plugin.json","status":"modified"},{"filename":"plugins/user-interface/CHANGELOG.md","status":"modified"}]'

run_case() {
  local label="$1" want_rc="$2" event="$3" runs_json="$4"
  local out rc
  : >"$TMP_ROOT/log"
  : >"$TMP_ROOT/sleep.log"
  rm -f "$TMP_ROOT/pr-files.json"
  if [[ ${CASE_LARGE_FILES:-} == true ]]; then
    if ! jq -c '.[0].patch = ("x" * 2200000) | .[:1], .[1:]' <<<"${CASE_FILES-[]}" >"$TMP_ROOT/pr-files.json" ||
      [[ $(wc -c <"$TMP_ROOT/pr-files.json") -lt 2200000 ]]; then
      fail "$label: missing large file pages"
      return
    fi
  fi
  out="$(PATH="$TMP_ROOT/bin:$PATH" RUNNER_TEMP="$TMP_ROOT" STUB_LOG="$TMP_ROOT/log" SLEEP_LOG="$TMP_ROOT/sleep.log" \
    STANDARDS_DIR="${CASE_STANDARDS-$TMP_ROOT/standards}" BASE_DIR="${CASE_BASE-$ROOT}" \
    GITHUB_REPOSITORY="${CASE_REPO-o/r}" EVENT_NAME="$event" PR_NUMBER="${CASE_PR-42}" \
    EVENT_BASE_REF="${CASE_BASE_REF-refs/heads/main}" STUB_PULL="$ROOT/.github/scripts/pr-pipeline/fixtures/pr-21065.json" STUB_PULL_BASE="${CASE_LIVE_BASE-${CASE_BASE_REF-refs/heads/main}}" STUB_RECORDED_BASE="${CASE_RECORDED_BASE-main}" STUB_BASE_BY_RUN="${CASE_BASE_BY_RUN:-}" \
    STUB_TELEMETRY="$ROOT/.github/scripts/pr-pipeline/fixtures/telemetry-49929971609.jsonl" \
    PR_HEAD_SHA="${CASE_HEAD-$HEAD}" PR_HEAD_REPO="${CASE_HEAD_REPO-o/r}" \
    PR_AUTHOR="${CASE_AUTHOR-kyle-sexton}" PR_CHANGED_FILES="${CASE_CHANGED-1}" GITHUB_REF="${CASE_REF-$REF}" \
    STUB_PULL_SHA="${CASE_PULL_SHA-$HEAD}" STUB_PULL_REPO="${CASE_PULL_REPO-o/r}" \
    STUB_PULL_AUTHOR="${CASE_PULL_AUTHOR-kyle-sexton}" STUB_PULL_CHANGED="${CASE_CHANGED-1}" STUB_FILES="${CASE_FILES-[]}" \
    STUB_PR_DETAIL="${CASE_PR_DETAIL-$DEP_PR_AUTO}" STUB_COMMITS="${CASE_COMMITS-$DEP_COMMITS_AUTO}" \
    STUB_FAIL="${CASE_FAIL:-}" STUB_RUNS="$runs_json" STUB_CHECKS="${CASE_CHECKS-$GOOD_CHECKS}" \
    STUB_CHECKS_BY_SUITE="${CASE_CHECKS_BY_SUITE:-}" STUB_FAIL_SUITE="${CASE_FAIL_SUITE:-}" \
    STUB_ARTIFACTS="${CASE_ARTIFACTS:-}" STUB_ARTIFACT_PR="${CASE_ARTIFACT_PR:-}" \
    bash -e "$TMP_ROOT/body.sh" 2>&1)" && rc=0 || rc=$?
  if [[ "$rc" -ne "$want_rc" ]]; then
    fail "$label: expected rc=$want_rc got rc=$rc out='$out'"
  elif [[ -n "${5:-}" && "$out" != *"$5"* ]]; then
    fail "$label: output lacks '$5': '$out'"
  else
    ok "$label"
  fi
}

GOOD_RUN='{"workflow_runs":[{"id":10,"check_suite_id":500,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"o/r"},"event":"pull_request","pull_requests":'"$PRS"',"referenced_workflows":'"$REF_WF"',"status":"completed","conclusion":"success","html_url":"https://github.com/o/r/actions/runs/10"}]}'
TARGET_RUN='{"workflow_runs":[{"id":15,"check_suite_id":505,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"o/r"},"event":"pull_request_target","pull_requests":'"$PRS"',"referenced_workflows":'"$REF_WF"',"status":"completed","conclusion":"success","html_url":"https://github.com/o/r/actions/runs/15"}]}'
MULTI_PASS_LATEST='{"workflow_runs":[{"id":10,"check_suite_id":500,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"o/r"},"event":"pull_request","pull_requests":'"$PRS"',"referenced_workflows":'"$REF_WF"',"status":"completed","conclusion":"failure","html_url":"https://github.com/o/r/actions/runs/10"},{"id":20,"check_suite_id":520,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"o/r"},"event":"pull_request","pull_requests":'"$PRS"',"referenced_workflows":'"$REF_WF"',"status":"completed","conclusion":"success","html_url":"https://github.com/o/r/actions/runs/20"}]}'
MULTI_FAIL_LATEST='{"workflow_runs":[{"id":10,"check_suite_id":500,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"o/r"},"event":"pull_request","pull_requests":'"$PRS"',"referenced_workflows":'"$REF_WF"',"status":"completed","conclusion":"success","html_url":"https://github.com/o/r/actions/runs/10"},{"id":20,"check_suite_id":520,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"o/r"},"event":"pull_request","pull_requests":'"$PRS"',"referenced_workflows":'"$REF_WF"',"status":"completed","conclusion":"failure","html_url":"https://github.com/o/r/actions/runs/20"}]}'
FAILED_RUN='{"workflow_runs":[{"id":11,"check_suite_id":501,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"o/r"},"event":"pull_request","pull_requests":'"$PRS"',"referenced_workflows":'"$REF_WF"',"status":"completed","conclusion":"failure","html_url":"https://github.com/o/r/actions/runs/11"}]}'
SPOOFED_PATH='{"workflow_runs":[{"id":12,"check_suite_id":502,"run_attempt":1,"path":".github/workflows/evil.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"o/r"},"event":"pull_request","pull_requests":'"$PRS"',"referenced_workflows":'"$REF_WF"',"status":"completed","conclusion":"success","html_url":"https://github.com/o/r/actions/runs/12"}]}'
SPOOFED_REF='{"workflow_runs":[{"id":17,"check_suite_id":507,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"o/r"},"event":"pull_request","pull_requests":'"$PRS"',"referenced_workflows":'"$SPOOF_REF_WF"',"status":"completed","conclusion":"success","html_url":"https://github.com/o/r/actions/runs/17"}]}'
OTHER_PR_RUN='{"workflow_runs":[{"id":18,"check_suite_id":508,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"o/r"},"event":"pull_request","pull_requests":'"$OTHER_PRS"',"referenced_workflows":'"$REF_WF"',"status":"completed","conclusion":"success","html_url":"https://github.com/o/r/actions/runs/18"}]}'
FORK_RUN='{"workflow_runs":[{"id":16,"check_suite_id":506,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"evil/r"},"event":"pull_request","pull_requests":'"$PRS"',"referenced_workflows":'"$REF_WF"',"status":"completed","conclusion":"success","html_url":"https://github.com/o/r/actions/runs/16"}]}'
WRONG_SHA='{"workflow_runs":[{"id":13,"check_suite_id":503,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$BASE"'","head_repository":{"full_name":"o/r"},"event":"pull_request","pull_requests":'"$PRS"',"referenced_workflows":'"$REF_WF"',"status":"completed","conclusion":"success","html_url":"https://github.com/o/r/actions/runs/13"}]}'
PENDING_RUN='{"workflow_runs":[{"id":14,"check_suite_id":504,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"o/r"},"event":"pull_request","pull_requests":'"$PRS"',"referenced_workflows":'"$REF_WF"',"status":"in_progress","conclusion":null,"html_url":"https://github.com/o/r/actions/runs/14"}]}'
SKIPPED_RUN='{"workflow_runs":[{"id":19,"check_suite_id":509,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"o/r"},"event":"pull_request","pull_requests":'"$PRS"',"referenced_workflows":'"$REF_WF"',"status":"completed","conclusion":"skipped","html_url":"https://github.com/o/r/actions/runs/19"}]}'
DUAL_EVENT_SKIPPED_NEWER='{"workflow_runs":[{"id":15,"check_suite_id":505,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"o/r"},"event":"pull_request_target","pull_requests":'"$PRS"',"referenced_workflows":'"$REF_WF"',"status":"completed","conclusion":"success","html_url":"https://github.com/o/r/actions/runs/15"},{"id":25,"check_suite_id":525,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"o/r"},"event":"pull_request","pull_requests":'"$PRS"',"referenced_workflows":'"$REF_WF"',"status":"completed","conclusion":"skipped","html_url":"https://github.com/o/r/actions/runs/25"}]}'
DUAL_EVENT_FAIL_THEN_SUCCESS="$(captured_review_variants 15:505:pull_request:completed:failure 25:525:pull_request_target:completed:success)"
DUAL_EVENT_CANCELLED_THEN_SUCCESS="$(captured_review_variants 15:505:pull_request:completed:cancelled 25:525:pull_request_target:completed:success)"
DUAL_EVENT_TIMED_OUT_THEN_SUCCESS="$(captured_review_variants 15:505:pull_request:completed:timed_out 25:525:pull_request_target:completed:success)"
DUAL_EVENT_IN_PROGRESS_TWIN="$(captured_review_variants 15:505:pull_request:in_progress:null 25:525:pull_request_target:completed:success)"
CAPTURED_RERUN_AS_REVIEW="$(jq -c '.workflow_runs[0] |= (.path = ".github/workflows/on-pull-request-review.yml" | .referenced_workflows = [{"path":"melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main","ref":"refs/heads/main"}])' "$CAPTURED_RERUN_FILE")"
EMPTY_PR_FAILED_RUN="$(jq -c --arg sha "$HEAD" '.workflow_runs |= [.[0] | .head_sha = $sha | .head_repository.full_name = "o/r"]' <<<"$CAPTURED_RERUN_AS_REVIEW")"
EMPTY_PR_RUN="$(jq -c --arg sha "$HEAD" '.workflow_runs |= [.[0] | .head_sha = $sha | .head_repository.full_name = "o/r" | .conclusion = "success"]' <<<"$CAPTURED_RERUN_AS_REVIEW")"
EMPTY_PR_FORK_RUN="$(jq -c --arg sha "$HEAD" '.workflow_runs |= [.[0] | .head_sha = $sha | .head_repository.full_name = "evil/r" | .conclusion = "success"]' <<<"$CAPTURED_RERUN_AS_REVIEW")"
EMPTY_PR_WRONG_PR_RUN="$(jq -c --arg sha "$HEAD" '.workflow_runs |= [.[0] | .head_sha = $sha | .head_repository.full_name = "o/r" | .conclusion = "success" | .pull_requests = [{"number": 999}]]' <<<"$CAPTURED_RERUN_AS_REVIEW")"
CANCELLED_RUN="$(jq -c --arg sha "$HEAD" '.workflow_runs |= [.[0] | .head_sha = $sha | .head_repository.full_name = "o/r" | .conclusion = "cancelled" | .pull_requests = [{"number": 42}]]' <<<"$CAPTURED_RERUN_AS_REVIEW")"
EMPTY_RUNS='{"workflow_runs":[]}'

run_case "pull_request passes on completed success with pinned referenced_workflows and passing verdict check run" 0 pull_request "$GOOD_RUN" \
  "$HEAD: .github/workflows/on-pull-request-review.yml Publish Pipeline Verdict passed"
run_case "pull_request_target run passes with passing verdict check run" 0 pull_request "$TARGET_RUN" \
  "Publish Pipeline Verdict passed"
run_case "merge_group passes when queued PR head has completed success" 0 merge_group "$GOOD_RUN" \
  "Publish Pipeline Verdict passed"
run_case "multiple runs pick newest by id when newer passed" 0 pull_request "$MULTI_PASS_LATEST" \
  "Publish Pipeline Verdict passed"
CASE_CHECKS="$FAILED_CHECKS" run_case "multiple runs fail closed when newest failed without passing verdict" 1 pull_request "$MULTI_FAIL_LATEST" \
  "conclusion='failure'"
if grep -q 'check-suites/520/' "$TMP_ROOT/log"; then
  ok "multiple runs checked newest run check suite 520"
else
  fail "expected newest run check suite 520 to be queried, got: $(cat "$TMP_ROOT/log")"
fi
CASE_CHECKS="$SKIPPED_CHECKS" run_case "skipped verdict check run fails closed" 1 pull_request "$GOOD_RUN" \
  "conclusion='skipped'"
CASE_CHECKS="$FOREIGN_CHECKS" run_case "foreign-app verdict check run fails closed" 1 pull_request "$GOOD_RUN" \
  "status='missing'"
CASE_CHECKS="$EMPTY_CHECKS" run_case "missing verdict check run fails closed" 1 pull_request "$GOOD_RUN" \
  "status='missing'"
run_case "spoofed referenced_workflows fails closed" 1 pull_request "$SPOOFED_REF" \
  "no .github/workflows/on-pull-request-review.yml run started"
run_case "other PR number in pull_requests fails closed" 1 pull_request "$OTHER_PR_RUN" \
  "no .github/workflows/on-pull-request-review.yml run started"
OTHER_PR_RECORD="holds the review record of another pull request"
NO_RECORD="left no review record"
CAPTURED_ARTIFACTS="$(<"$FIXTURES/artifacts-review-run.json")"
CAPTURED_ARTIFACTS_RUN="$(jq -c --slurpfile a "$FIXTURES/artifacts-review-run.json" '.workflow_runs |= map(.id = $a[0].artifacts[0].workflow_run.id | .pull_requests = [{"number": 22468}])' <<<"$GOOD_RUN")"
for event in pull_request merge_group; do
  CASE_ARTIFACT_PR=999 run_case "$event does not count a passing review of another pull request on the same head" 1 "$event" "$GOOD_RUN" "$OTHER_PR_RECORD"
  CASE_ARTIFACT_PR=999 CASE_CHECKS="$CAPTURED_REVIEW_VERDICT_PASS" run_case "$event does not count a review of another pull request that lists none" 1 "$event" "$EMPTY_PR_RUN" "$OTHER_PR_RECORD"
  CASE_ARTIFACTS='{"artifacts":[]}' run_case "$event does not count a passing review without its record" 1 "$event" "$GOOD_RUN" "$NO_RECORD; re-run its Publish Pipeline Verdict job. If its record has aged out, a new review run replaces it."
  CASE_ARTIFACTS='{"artifacts":[{"name":"automation-otel-review-42-10-1","expired":false,"workflow_run":{"id":11}}]}' run_case "$event does not count a record from another run" 1 "$event" "$GOOD_RUN" "$NO_RECORD"
  CASE_ARTIFACTS='{"artifacts":[{"name":"automation-otel-review-42-10-2","expired":false,"workflow_run":{"id":10}}]}' run_case "$event does not count a record from another attempt" 1 "$event" "$GOOD_RUN" "$NO_RECORD"
  CASE_ARTIFACTS='{"artifacts":[{"name":"automation-otel-review-42-10-1","expired":true,"workflow_run":{"id":10}}]}' run_case "$event counts a review whose record has expired" 0 "$event" "$GOOD_RUN" \
    "Publish Pipeline Verdict passed"
  CASE_ARTIFACTS='{"artifacts":[{"name":"automation-otel-review-42-10-1","expired":false,"workflow_run":{"id":10}},{"name":"automation-otel-review-999-10-1","expired":false,"workflow_run":{"id":10}}]}' run_case "$event does not count a run that also holds another pull request's record" 1 "$event" "$GOOD_RUN" "$OTHER_PR_RECORD"
  CASE_FAIL=artifacts run_case "$event does not count a review when its record is unreadable" 1 "$event" "$GOOD_RUN" "could not read the review record"
  run_case "$event does not count a review without a run attempt" 1 "$event" "$(jq -c 'del(.workflow_runs[].run_attempt)' <<<"$GOOD_RUN")" "could not read the review record"
  CASE_ARTIFACTS=' ' run_case "$event does not count a review when the artifacts response is blank" 1 "$event" "$GOOD_RUN" "could not read the review record"
  CASE_ARTIFACTS='not json' run_case "$event does not count a review when the artifacts response is not JSON" 1 "$event" "$GOOD_RUN" "could not read the review record"
  CASE_ARTIFACTS='{"total_count":0}' run_case "$event does not count a review when the artifacts response has no artifacts list" 1 "$event" "$GOOD_RUN" "could not read the review record"
  CASE_ARTIFACTS='{"artifacts":{}}' run_case "$event does not count a review when the artifacts field is not a list" 1 "$event" "$GOOD_RUN" "could not read the review record"
  CASE_ARTIFACTS=$'{"artifacts":[]}\n{"total_count":0}' run_case "$event does not count a review when one artifacts page has no list" 1 "$event" "$GOOD_RUN" "could not read the review record"
  CASE_ARTIFACTS="$CAPTURED_ARTIFACTS" CASE_PR=22468 CASE_REF="refs/heads/gh-readonly-queue/main/pr-22468-$BASE" run_case "$event counts a captured review record of this pull request" 0 "$event" "$CAPTURED_ARTIFACTS_RUN" "Publish Pipeline Verdict passed"
  CASE_ARTIFACTS="$CAPTURED_ARTIFACTS" CASE_PR=22469 CASE_REF="refs/heads/gh-readonly-queue/main/pr-22469-$BASE" run_case "$event does not count a captured review record of another pull request" 1 "$event" "$(jq -c '.workflow_runs[].pull_requests = [{"number": 22469}]' <<<"$CAPTURED_ARTIFACTS_RUN")" "a review of #22469 alone passes"
done
EXEMPT_NO_RECORD="accepting On Pull Request Review run (https://github.com/o/r/actions/runs/10) without a review record"
CASE_ARTIFACTS='{"artifacts":[]}' CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' run_case "dependabot auto-tier PR passes a review without its record" 0 pull_request "$GOOD_RUN" "$EXEMPT_NO_RECORD"
CASE_ARTIFACTS='{"artifacts":[]}' CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" run_case "melodic-release[bot] release PR passes a review without its record" 0 pull_request "$GOOD_RUN" "$EXEMPT_NO_RECORD"
CASE_ARTIFACT_PR=999 CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' run_case "dependabot auto-tier PR is refused a review holding another pull request's record" 1 pull_request "$GOOD_RUN" "$OTHER_PR_RECORD"
CASE_FAIL=artifacts CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' run_case "dependabot auto-tier PR is refused a review whose record is unreadable" 1 pull_request "$GOOD_RUN" "could not read the review record"
CASE_ARTIFACTS=' ' CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' run_case "dependabot auto-tier PR is refused a review whose artifacts response is blank" 1 pull_request "$GOOD_RUN" "could not read the review record"
CASE_ARTIFACTS='{"artifacts":{}}' CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' run_case "dependabot auto-tier PR is refused a review whose artifacts field is not a list" 1 pull_request "$GOOD_RUN" "could not read the review record"
CASE_ARTIFACTS='{"artifacts":[]}' CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"plugins/sql-server/package-lock.json"}]' CASE_PR_DETAIL="$DEP_PR_REVIEW_ONLY" CASE_COMMITS="$DEP_COMMITS_REVIEW_ONLY" run_case "dependabot reviewOnly package is refused a review without its record" 1 pull_request "$GOOD_RUN" "$NO_RECORD"
CASE_ARTIFACTS='{"artifacts":[]}' CASE_PULL_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" run_case "melodic-release[bot] release PR passes in merge_group a review without its record" 0 merge_group "$GOOD_RUN" "$EXEMPT_NO_RECORD"
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' run_case "dependabot auto-tier PR passes when no pipeline run exists" 0 pull_request "$EMPTY_RUNS" \
  "verified auto-tier"
CASE_FAIL=files CASE_LARGE_FILES=true CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' run_case "dependabot auto-tier PR with a large lockfile patch passes" 0 pull_request "$EMPTY_RUNS" \
  "verified auto-tier"
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' run_case "dependabot auto-tier PR passes when Review Pull Request conclusion is skipped" 0 pull_request "$SKIPPED_RUN" \
  "accepting skipped .github/workflows/on-pull-request-review.yml"
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' CASE_CHECKS="$EMPTY_CHECKS" run_case "dependabot auto-tier PR passes when Review Pull Request succeeded without Publish Pipeline Verdict" 0 pull_request "$GOOD_RUN" \
  "#42 is verified Dependabot auto-tier; accepting .github/workflows/on-pull-request-review.yml run without Publish Pipeline Verdict (https://github.com/o/r/actions/runs/10)."
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' CASE_CHECKS="$FAILED_CHECKS" run_case "dependabot auto-tier PR fails closed when Review Pull Request succeeded with failing Publish Pipeline Verdict" 1 pull_request "$GOOD_RUN" \
  "conclusion='failure'"
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' CASE_CHECKS="$FAILED_CHECKS" run_case "dependabot auto-tier PR still fails closed when Review Pull Request failed without passing verdict" 1 pull_request "$FAILED_RUN" \
  "conclusion='failure'"
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":".github/workflows/ci.yml"}]' run_case "dependabot workflow PR falls through and fails without pipeline run" 1 pull_request "$EMPTY_RUNS" \
  "requiring Review Pull Request verdict"
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":".github/workflows/ci.yml"}]' CASE_CHECKS="$EMPTY_CHECKS" run_case "dependabot workflow PR fails closed when Review Pull Request succeeded without Publish Pipeline Verdict" 1 pull_request "$GOOD_RUN" \
  "status='missing'"
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":".github/requirements-relock.txt"}]' run_case "dependabot .github/requirements PR fails on skipped pipeline run" 1 pull_request "$SKIPPED_RUN" \
  "completed with conclusion 'skipped'"
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":".github/workflows/ci.yml"}]' run_case "dependabot workflow PR passes when Review Pull Request verdict passes" 0 pull_request "$GOOD_RUN" \
  "Publish Pipeline Verdict passed"
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"plugins/sql-server/package-lock.json"}]' CASE_PR_DETAIL="$DEP_PR_REVIEW_ONLY" CASE_COMMITS="$DEP_COMMITS_REVIEW_ONLY" run_case "dependabot reviewOnly package fails closed on skipped pipeline run" 1 pull_request "$SKIPPED_RUN" \
  "review-only:tedious"
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"plugins/sql-server/package-lock.json"}]' CASE_PR_DETAIL="$DEP_PR_REVIEW_ONLY" CASE_COMMITS="$DEP_COMMITS_REVIEW_ONLY" run_case "dependabot reviewOnly package passes when Review Pull Request verdict passes" 0 pull_request "$GOOD_RUN" \
  "Publish Pipeline Verdict passed"
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' CASE_PR_DETAIL="$DEP_PR_MAJOR" CASE_COMMITS="$DEP_COMMITS_MAJOR" run_case "dependabot major bump fails closed on skipped pipeline run" 1 pull_request "$SKIPPED_RUN" \
  "semver-major"
NO_CFG_BASE="$TMP_ROOT/no-cfg-base"
mkdir -p "$NO_CFG_BASE/.github/scripts/pr-pipeline" "$NO_CFG_BASE/scripts"
cp "$ROOT/.github/scripts/pr-pipeline/dependabot-policy.mjs" "$NO_CFG_BASE/.github/scripts/pr-pipeline/dependabot-policy.mjs"
cp "$ROOT/scripts/ci-require-automation-verdict.sh" "$NO_CFG_BASE/scripts/ci-require-automation-verdict.sh"
cp "$ROOT/.github/scripts/pr-pipeline/lib-verdict.sh" "$NO_CFG_BASE/.github/scripts/pr-pipeline/lib-verdict.sh"
CASE_BASE="$NO_CFG_BASE" CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' run_case "dependabot PR fails closed with automation-config-missing when automation.json is absent" 1 pull_request "$EMPTY_RUNS" \
  "automation-config-missing"
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" run_case "melodic-release[bot] release PR passes when no pipeline run exists" 0 pull_request "$EMPTY_RUNS" \
  "verified release branch"
# File names and statuses from https://github.com/melodic-software/claude-code-plugins/pull/21869/files
RELEASE_SAMPLE='[{"filename":".changes/session-flow/test-21862-observer-defaults-canaries-00e53096.md","status":"removed"},{"filename":"plugins/session-flow/.claude-plugin/plugin.json","status":"modified"},{"filename":"plugins/session-flow/CHANGELOG.md","status":"modified"}]'
NON_RELEASE_SAMPLE=$(jq -c '.[-1].filename = "plugins/session-flow/hooks/run.sh"' <<<"$RELEASE_SAMPLE")
CASE_FAIL=files CASE_LARGE_FILES=true CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_SAMPLE" run_case "large paginated release response passes" 0 pull_request "$SKIPPED_RUN" \
  "accepting skipped .github/workflows/on-pull-request-review.yml"
CASE_FAIL=files CASE_LARGE_FILES=true CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$NON_RELEASE_SAMPLE" run_case "large paginated response checks the last file" 1 pull_request "$SKIPPED_RUN" \
  "failed verified release-branch provenance or file allowlist check"
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" run_case "melodic-release[bot] PR with empty details fails closed" 1 pull_request "$SKIPPED_RUN" \
  "could not verify melodic-release[bot] PR #42 provenance and files; refusing fail-closed."
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" run_case "melodic-release[bot] release PR passes when Review Pull Request conclusion is skipped" 0 pull_request "$SKIPPED_RUN" \
  "accepting skipped .github/workflows/on-pull-request-review.yml"
CASE_PULL_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" run_case "melodic-release[bot] release PR passes in merge_group when Review Pull Request is skipped" 0 merge_group "$SKIPPED_RUN" \
  "accepting skipped .github/workflows/on-pull-request-review.yml"
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" CASE_CHECKS="$EMPTY_CHECKS" run_case "melodic-release[bot] release PR passes when Review Pull Request succeeded without Publish Pipeline Verdict" 0 pull_request "$GOOD_RUN" \
  "#42 is verified melodic-release[bot] release PR; accepting .github/workflows/on-pull-request-review.yml run without Publish Pipeline Verdict (https://github.com/o/r/actions/runs/10)."
CASE_PULL_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" CASE_CHECKS="$EMPTY_CHECKS" run_case "melodic-release[bot] release PR passes in merge_group when Review Pull Request succeeded without Publish Pipeline Verdict" 0 merge_group "$GOOD_RUN" \
  "#42 is verified melodic-release[bot] release PR; accepting .github/workflows/on-pull-request-review.yml run without Publish Pipeline Verdict (https://github.com/o/r/actions/runs/10)."
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$CAPTURED_RELEASE_PR_VALID" CASE_COMMITS="$CAPTURED_RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" CASE_CHECKS_BY_SUITE='{"505":'"$EMPTY_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "melodic-release[bot] release PR passes when dual-event runs both succeeded without Publish Pipeline Verdict" 0 pull_request "$DUAL_EVENT_NOOP_SUCCESS_NEWER" \
  "#$CAPTURED_REVIEW_PR is verified melodic-release[bot] release PR; accepting .github/workflows/on-pull-request-review.yml run without Publish Pipeline Verdict ($CAPTURED_REVIEW_RUN_BASE_URL/25)."
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$CAPTURED_RELEASE_PR_VALID" CASE_COMMITS="$CAPTURED_RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" CASE_CHECKS_BY_SUITE='{"505":'"$EMPTY_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "melodic-release[bot] release PR passes when opposite-event twin is still in_progress and latest succeeded without Publish Pipeline Verdict" 0 pull_request "$DUAL_EVENT_IN_PROGRESS_TWIN" \
  "#$CAPTURED_REVIEW_PR is verified melodic-release[bot] release PR; accepting .github/workflows/on-pull-request-review.yml run without Publish Pipeline Verdict ($CAPTURED_REVIEW_RUN_BASE_URL/25)."
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" CASE_CHECKS="$FAILED_CHECKS" run_case "melodic-release[bot] release PR fails closed when Review Pull Request succeeded with failing Publish Pipeline Verdict" 1 pull_request "$GOOD_RUN" \
  "conclusion='failure'"
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" CASE_CHECKS="$SKIPPED_CHECKS" run_case "melodic-release[bot] release PR fails closed when Review Pull Request succeeded with skipped Publish Pipeline Verdict" 1 pull_request "$GOOD_RUN" \
  "conclusion='skipped'"
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" CASE_CHECKS="$IN_PROGRESS_CHECKS" run_case "melodic-release[bot] release PR fails closed when Review Pull Request succeeded with in_progress Publish Pipeline Verdict" 1 pull_request "$GOOD_RUN" \
  "status='in_progress'"
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" CASE_CHECKS="$EMPTY_CHECKS" run_case "melodic-release[bot] release PR fails closed when Review Pull Request failed without Publish Pipeline Verdict" 1 pull_request "$FAILED_RUN" \
  "status='missing'"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$CAPTURED_RELEASE_PR_VALID" CASE_COMMITS="$CAPTURED_RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" CASE_CHECKS_BY_SUITE='{"505":'"$EMPTY_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "melodic-release[bot] release PR fails closed when opposite-event twin failed without Publish Pipeline Verdict" 1 pull_request "$DUAL_EVENT_FAIL_THEN_SUCCESS" \
  "completed with conclusion 'failure' ($CAPTURED_REVIEW_RUN_BASE_URL/15)"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$CAPTURED_RELEASE_PR_VALID" CASE_COMMITS="$CAPTURED_RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" CASE_CHECKS_BY_SUITE='{"505":'"$EMPTY_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "melodic-release[bot] release PR fails closed when opposite-event twin was cancelled without Publish Pipeline Verdict" 1 pull_request "$DUAL_EVENT_CANCELLED_THEN_SUCCESS" \
  "completed with conclusion 'cancelled' ($CAPTURED_REVIEW_RUN_BASE_URL/15)"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$CAPTURED_RELEASE_PR_VALID" CASE_COMMITS="$CAPTURED_RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" CASE_CHECKS_BY_SUITE='{"505":'"$EMPTY_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "melodic-release[bot] release PR fails closed when opposite-event twin timed out without Publish Pipeline Verdict" 1 pull_request "$DUAL_EVENT_TIMED_OUT_THEN_SUCCESS" \
  "completed with conclusion 'timed_out' ($CAPTURED_REVIEW_RUN_BASE_URL/15)"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$CAPTURED_RELEASE_PR_VALID" CASE_COMMITS="$CAPTURED_RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" CASE_CHECKS_BY_SUITE='{"525":'"$EMPTY_CHECKS"'}' run_case "melodic-release[bot] release PR fails closed when opposite-event twin has null check_suite_id" 1 pull_request "$DUAL_EVENT_NOOP_TWIN_NULL_SUITE" \
  "On Pull Request Review run ($CAPTURED_REVIEW_RUN_BASE_URL/15) has no valid check_suite_id"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$CAPTURED_RELEASE_PR_VALID" CASE_COMMITS="$CAPTURED_RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" CASE_CHECKS_BY_SUITE='{"505":'"$FAILED_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "melodic-release[bot] release PR fails closed when opposite-event twin had failing Publish Pipeline Verdict" 1 pull_request "$DUAL_EVENT_NOOP_SUCCESS_NEWER" \
  "runs/15) did not execute a passing 'Review Pull Request / Publish Pipeline Verdict' job (status='completed', conclusion='failure')"
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" CASE_CHECKS="$FAILED_CHECKS" run_case "melodic-release[bot] release PR still fails closed when Review Pull Request failed without passing verdict" 1 pull_request "$FAILED_RUN" \
  "conclusion='failure'"
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_NON_RELEASE" CASE_CHECKS="$EMPTY_CHECKS" run_case "melodic-release[bot] PR touching non-release file fails closed when Review Pull Request succeeded without Publish Pipeline Verdict" 1 pull_request "$GOOD_RUN" \
  "status='missing'"
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_NON_RELEASE" run_case "melodic-release[bot] PR touching non-release file fails closed on skipped pipeline run" 1 pull_request "$SKIPPED_RUN" \
  "failed verified release-branch provenance or file allowlist check"
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_MODIFIED_FRAGMENT" run_case "melodic-release[bot] PR modifying instead of removing .changes fragment fails closed" 1 pull_request "$SKIPPED_RUN" \
  "failed verified release-branch provenance or file allowlist check"
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_HUMAN" CASE_FILES="$RELEASE_FILES_VALID" run_case "melodic-release[bot] PR with non-release commit author fails closed" 1 pull_request "$SKIPPED_RUN" \
  "failed verified release-branch provenance or file allowlist check"
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_UNVERIFIED" CASE_FILES="$RELEASE_FILES_VALID" run_case "melodic-release[bot] PR with unverified commit fails closed" 1 pull_request "$SKIPPED_RUN" \
  "failed verified release-branch provenance or file allowlist check"
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_TWO_COMMITS" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" run_case "melodic-release[bot] PR with truncated commits fails closed" 1 pull_request "$SKIPPED_RUN" \
  "failed verified release-branch provenance or file allowlist check"
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=4 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" run_case "melodic-release[bot] PR with truncated files fails closed" 1 pull_request "$SKIPPED_RUN" \
  "returned 3 file(s) vs changed_files=4 (truncated)"
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_SPOOF_ID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" run_case "melodic-release[bot] with spoofed user ID fails closed on skipped pipeline run" 1 pull_request "$SKIPPED_RUN" \
  "failed verified release-branch provenance or file allowlist check"
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_WRONG_BRANCH" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" run_case "melodic-release[bot] on non-release branch fails closed on skipped pipeline run" 1 pull_request "$SKIPPED_RUN" \
  "failed verified release-branch provenance or file allowlist check"
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_FORK_REPO" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" run_case "melodic-release[bot] with mismatched head repo fails closed on skipped pipeline run" 1 pull_request "$SKIPPED_RUN" \
  "failed verified release-branch provenance or file allowlist check"
DEP_FRAG_PR_VALID="$(<"$FIXTURES/pull-dependabot-fragments.json")"
DEP_FRAG_COMMITS_VALID="$(<"$FIXTURES/commits-dependabot-fragments.json")"
DEP_FRAG_FILES_VALID="$(<"$FIXTURES/files-dependabot-fragments.json")"
DEP_FRAG_HEAD="$(jq -r '.head.sha' <<<"$DEP_FRAG_PR_VALID")"
DEP_FRAG_REPO="$(jq -r '.head.repo.full_name' <<<"$DEP_FRAG_PR_VALID")"
DEP_FRAG_PR="$(jq -r '.number' <<<"$DEP_FRAG_PR_VALID")"
DEP_FRAG_CHANGED="$(jq -r '.changed_files' <<<"$DEP_FRAG_PR_VALID")"
DEP_FRAG_GOOD_RUN="$(jq -c --arg sha "$DEP_FRAG_HEAD" --arg repo "$DEP_FRAG_REPO" --argjson pr "$DEP_FRAG_PR" '.workflow_runs[0].head_sha = $sha | .workflow_runs[0].head_repository.full_name = $repo | .workflow_runs[0].pull_requests = [{number: $pr}]' <<<"$GOOD_RUN")"
DEP_FRAG_SKIPPED_RUN="$(jq -c --arg sha "$DEP_FRAG_HEAD" --arg repo "$DEP_FRAG_REPO" --argjson pr "$DEP_FRAG_PR" '.workflow_runs[0].head_sha = $sha | .workflow_runs[0].head_repository.full_name = $repo | .workflow_runs[0].pull_requests = [{number: $pr}]' <<<"$SKIPPED_RUN")"
DEP_FRAG_FILES_BAD="$(jq -c '.[0].filename = ".changes/ai-briefing/manual-note.md"' <<<"$DEP_FRAG_FILES_VALID")"
DEP_FRAG_ON_PLUGINS="$(jq -c '.head.ref = "release/plugins"' <<<"$DEP_FRAG_PR_VALID")"
CASE_REPO="$DEP_FRAG_REPO" CASE_HEAD_REPO="$DEP_FRAG_REPO" CASE_HEAD="$DEP_FRAG_HEAD" CASE_PR="$DEP_FRAG_PR" \
  CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED="$DEP_FRAG_CHANGED" CASE_PR_DETAIL="$DEP_FRAG_PR_VALID" CASE_COMMITS="$DEP_FRAG_COMMITS_VALID" CASE_FILES="$DEP_FRAG_FILES_VALID" CASE_CHECKS="$EMPTY_CHECKS" run_case "melodic-release[bot] dependabot-fragments PR adding dependabot fragment is exempt from AI review" 0 pull_request "$DEP_FRAG_GOOD_RUN" \
  "verified release branch"
CASE_REPO="$DEP_FRAG_REPO" CASE_HEAD_REPO="$DEP_FRAG_REPO" CASE_HEAD="$DEP_FRAG_HEAD" CASE_PR="$DEP_FRAG_PR" \
  CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED="$DEP_FRAG_CHANGED" CASE_PR_DETAIL="$DEP_FRAG_PR_VALID" CASE_COMMITS="$DEP_FRAG_COMMITS_VALID" CASE_FILES="$DEP_FRAG_FILES_BAD" run_case "melodic-release[bot] dependabot-fragments PR adding non-dependabot fragment fails closed" 1 pull_request "$DEP_FRAG_SKIPPED_RUN" \
  "failed verified release-branch provenance or file allowlist check"
CASE_REPO="$DEP_FRAG_REPO" CASE_HEAD_REPO="$DEP_FRAG_REPO" CASE_HEAD="$DEP_FRAG_HEAD" CASE_PR="$DEP_FRAG_PR" \
  CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED="$DEP_FRAG_CHANGED" CASE_PR_DETAIL="$DEP_FRAG_ON_PLUGINS" CASE_COMMITS="$DEP_FRAG_COMMITS_VALID" CASE_FILES="$DEP_FRAG_FILES_VALID" run_case "melodic-release[bot] release/plugins PR adding a fragment fails closed" 1 pull_request "$DEP_FRAG_SKIPPED_RUN" \
  "failed verified release-branch provenance or file allowlist check"
run_case "dual-event skipped twin with higher id does not shadow passing pull_request_target run" 0 pull_request "$DUAL_EVENT_SKIPPED_NEWER" \
  "Publish Pipeline Verdict passed"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "dual-event no-op success twin with higher id does not shadow passing pull_request run" 0 pull_request "$DUAL_EVENT_NOOP_SUCCESS_NEWER" \
  "Publish Pipeline Verdict passed ($CAPTURED_REVIEW_RUN_BASE_URL/15)"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_ARTIFACTS='{"artifacts":[{"name":"automation-otel-review-'"$CAPTURED_REVIEW_PR"'-15-1","expired":false,"workflow_run":{"id":15}}]}' \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "dual-event no-op success twin counts the record of the run whose verdict passed" 0 pull_request "$DUAL_EVENT_NOOP_SUCCESS_NEWER" \
  "Publish Pipeline Verdict passed ($CAPTURED_REVIEW_RUN_BASE_URL/15)"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_ARTIFACTS='{"artifacts":[{"name":"automation-otel-review-'"$CAPTURED_REVIEW_PR"'-25-1","expired":false,"workflow_run":{"id":25}}]}' \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "dual-event no-op success twin counts only the record of the run whose verdict passed" 1 pull_request "$DUAL_EVENT_NOOP_SUCCESS_NEWER" \
  "run ($CAPTURED_REVIEW_RUN_BASE_URL/15) left no review record"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_CHECKS_BY_SUITE='{"505":'"$FAILED_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "dual-event no-op success twin still fails closed when opposite-event verdict failed" 1 pull_request "$DUAL_EVENT_NOOP_SUCCESS_NEWER" \
  "conclusion='failure'"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "newer same-event no-op run without verdict falls back to older same-event passing verdict" 0 pull_request "$SAME_EVENT_NOOP_SUCCESS_NEWER" \
  "Publish Pipeline Verdict passed ($CAPTURED_REVIEW_RUN_BASE_URL/15)"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_ARTIFACTS='{"artifacts":[{"name":"automation-otel-review-999-15-1","expired":false,"workflow_run":{"id":15}}]}' \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "an older run the walk adopts is refused when it holds another pull request's record" 1 pull_request "$SAME_EVENT_NOOP_SUCCESS_NEWER" \
  "holds the review record of another pull request"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"520":'"$EMPTY_CHECKS"',"525":'"$EMPTY_CHECKS"',"530":'"$EMPTY_CHECKS"'}' run_case "label-removal no-op runs of both events fall back past each other to the passing verdict" 0 pull_request "$LABEL_NOOPS_BOTH_EVENTS_NEWER" \
  "Publish Pipeline Verdict passed ($CAPTURED_REVIEW_RUN_BASE_URL/15)"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_ARTIFACTS='{"artifacts":[{"name":"automation-otel-review-'"$CAPTURED_REVIEW_PR"'-15-1","expired":false,"workflow_run":{"id":15}}]}' \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"520":'"$EMPTY_CHECKS"',"525":'"$EMPTY_CHECKS"',"530":'"$EMPTY_CHECKS"'}' run_case "a multi-hop walk counts the record of the run whose verdict passed" 0 pull_request "$LABEL_NOOPS_BOTH_EVENTS_NEWER" \
  "Publish Pipeline Verdict passed ($CAPTURED_REVIEW_RUN_BASE_URL/15)"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_ARTIFACTS='{"artifacts":[{"name":"automation-otel-review-'"$CAPTURED_REVIEW_PR"'-25-1","expired":false,"workflow_run":{"id":25}}]}' \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"520":'"$EMPTY_CHECKS"',"525":'"$EMPTY_CHECKS"',"530":'"$EMPTY_CHECKS"'}' run_case "a multi-hop walk does not count the record of a no-op run it passed over" 1 pull_request "$LABEL_NOOPS_BOTH_EVENTS_NEWER" \
  "run ($CAPTURED_REVIEW_RUN_BASE_URL/15) left no review record"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"520":'"$FAILED_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "older passing verdict never overrides a newer failed verdict behind a no-op run" 1 pull_request "$NEWER_FAILED_VERDICT_BETWEEN" \
  "runs/20) did not execute a passing 'Review Pull Request / Publish Pipeline Verdict' job (status='completed', conclusion='failure')"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"520":'"$EMPTY_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "fallback stops at a newer failed run without a verdict" 1 pull_request "$NEWER_FAILED_RUN_NO_VERDICT_BETWEEN" \
  "runs/20) did not execute a passing 'Review Pull Request / Publish Pipeline Verdict' job (status='missing', conclusion='missing')"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" CASE_FAIL_SUITE=505 \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "check-suite read failure during the fallback fails closed with a re-run hint" 1 pull_request "$SAME_EVENT_NOOP_SUCCESS_NEWER" \
  "::error::$CAPTURED_REVIEW_HEAD: could not read Publish Pipeline Verdict check run for suite 505 ($CAPTURED_REVIEW_RUN_BASE_URL/15); re-run this run."
if [[ "$(grep -c 'check-suites/' "$TMP_ROOT/log")" -eq 2 ]]; then
  ok "fallback read failure stops after the failed suite read"
else
  fail "expected exactly two check-suite reads ending at suite 505, got: $(cat "$TMP_ROOT/log")"
fi
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_CHECKS_BY_SUITE='{"505":'"$EMPTY_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "no run at the head published a verdict fails closed" 1 pull_request "$ALL_NOOPS_BOTH_EVENTS" \
  "status='missing'"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"520":'"$CANCELLED_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "dual-event no-op twin never falls back past newer cancelled opposite-event run" 1 pull_request "$DUAL_EVENT_NOOP_NEWER_TWIN_CANCELLED" \
  "status='missing'"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"520":'"$EMPTY_CHECKS"',"525":'"$EMPTY_CHECKS"',"530":'"$EMPTY_CHECKS"'}' run_case "twin unlabeled no-ops fall back past verdictless cancelled intermediate run to earlier passing verdict" 0 pull_request "$LABEL_NOOPS_OVER_CANCELLED_INTERMEDIATE" \
  "Publish Pipeline Verdict passed ($CAPTURED_REVIEW_RUN_BASE_URL/15)"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_ARTIFACTS='{"artifacts":[{"name":"automation-otel-review-999-15-1","expired":false,"workflow_run":{"id":15}}]}' \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"520":'"$EMPTY_CHECKS"',"525":'"$EMPTY_CHECKS"',"530":'"$EMPTY_CHECKS"'}' run_case "fallback past verdictless cancelled run still refuses another pull request's review record" 1 pull_request "$LABEL_NOOPS_OVER_CANCELLED_INTERMEDIATE" \
  "holds the review record of another pull request"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_CHECKS_BY_SUITE='{"505":'"$FAILED_CHECKS"',"520":'"$EMPTY_CHECKS"',"525":'"$EMPTY_CHECKS"',"530":'"$EMPTY_CHECKS"'}' run_case "fallback past verdictless cancelled run still fails closed on earlier failing verdict" 1 pull_request "$LABEL_NOOPS_OVER_CANCELLED_INTERMEDIATE" \
  "conclusion='failure'"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"520":'"$EMPTY_CHECKS"'}' run_case "newest verdictless cancelled run falls back to earlier passing verdict on same head" 0 pull_request "$LATEST_CANCELLED_OVER_PASS" \
  "Publish Pipeline Verdict passed ($CAPTURED_REVIEW_RUN_BASE_URL/15)"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_CHECKS_BY_SUITE='{"505":'"$EMPTY_CHECKS"',"520":'"$EMPTY_CHECKS"'}' run_case "newest verdictless cancelled run without earlier verdict fails closed" 1 pull_request "$LATEST_CANCELLED_OVER_PASS" \
  "completed with conclusion 'cancelled' ($CAPTURED_REVIEW_RUN_BASE_URL/20)"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"'}' run_case "walk past more than 20 twin no-op runs uses per_page=100 and finds earlier passing verdict" 0 pull_request "$TWENTY_TWO_NOOPS_OVER_PASS" \
  "Publish Pipeline Verdict passed ($CAPTURED_REVIEW_RUN_BASE_URL/15)"
if grep -q "runs?head_sha=$CAPTURED_REVIEW_HEAD&per_page=100" "$TMP_ROOT/log"; then
  ok "workflow runs query requests per_page=100"
else
  fail "expected per_page=100 in workflow runs query, got: $(cat "$TMP_ROOT/log")"
fi
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "dual-event no-op twin never falls back past newer in-progress opposite-event run" 1 pull_request "$DUAL_EVENT_NOOP_NEWER_TWIN_IN_PROGRESS" \
  "status='missing'"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_CHECKS_BY_SUITE='{"505":'"$GOOD_CHECKS"',"525":'"$EMPTY_CHECKS"'}' run_case "dual-event no-op twin with null check_suite_id fails closed" 1 pull_request "$DUAL_EVENT_NOOP_TWIN_NULL_SUITE" \
  "status='missing'"
run_case "non-dependabot PR fails closed when all Review Pull Request runs are skipped" 1 pull_request "$SKIPPED_RUN" \
  "completed with conclusion 'skipped'"
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=2 CASE_FILES=$'[{"filename":".github/workflows/ci.yml"}]\n[{"filename":"package-lock.json"}]' run_case "dependabot multi-page workflow file on page 1 falls through and fails closed" 1 pull_request "$EMPTY_RUNS" \
  "requiring Review Pull Request verdict"
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=2 CASE_FILES='[{"filename":"package-lock.json"}]' run_case "dependabot truncated file listing fails closed" 1 pull_request "$EMPTY_RUNS" \
  "returned 1 file(s) vs changed_files=2 (truncated)"
CASE_HEAD_REPO="fork/r" run_case "fork pull_request fails closed before querying runs" 1 pull_request "$GOOD_RUN" \
  "does not match 'o/r'"
CASE_PULL_REPO="fork/r" run_case "fork merge_group fails closed" 1 merge_group "$GOOD_RUN" \
  "does not match 'o/r'"
CASE_REPO="$CAPTURED_REPO" CASE_HEAD_REPO="$CAPTURED_REPO" CASE_HEAD="$CAPTURED_HEAD" CASE_PR=21279 CASE_CHECKS="$CAPTURED_REVIEW_VERDICT_PASS" run_case "captured live rerun payload with empty pull_requests and failed conclusion passes with captured passing verdict" 0 pull_request "$CAPTURED_RERUN_AS_REVIEW" \
  "Publish Pipeline Verdict passed"
run_case "pull_request passes on failure conclusion when Publish Pipeline Verdict passed" 0 pull_request "$FAILED_RUN" \
  "Publish Pipeline Verdict passed"
CASE_CHECKS="$FAILED_CHECKS" run_case "pull_request fails closed on failure conclusion when verdict failed" 1 pull_request "$FAILED_RUN" \
  "conclusion='failure'"
CASE_CHECKS="$CANCELLED_CHECKS" run_case "pull_request fails closed on failure conclusion when verdict cancelled" 1 pull_request "$FAILED_RUN" \
  "conclusion='cancelled'"
CASE_CHECKS="$EMPTY_CHECKS" run_case "pull_request fails closed on failure conclusion when verdict missing" 1 pull_request "$FAILED_RUN" \
  "status='missing'"
run_case "pull_request fails closed on cancelled workflow conclusion even with passing check stub" 1 pull_request "$CANCELLED_RUN" \
  "completed with conclusion 'cancelled'"
CASE_CHECKS="$CAPTURED_REVIEW_VERDICT_PASS" run_case "empty pull_requests array with matching head_sha and head_repository passes with passing verdict" 0 pull_request "$EMPTY_PR_RUN" \
  "Publish Pipeline Verdict passed"
CASE_CHECKS="$EMPTY_CHECKS" run_case "empty pull_requests array fails closed when verdict is missing" 1 pull_request "$EMPTY_PR_RUN" \
  "status='missing'"
CASE_CHECKS="$CAPTURED_REVIEW_VERDICT_PASS" run_case "empty pull_requests array on failed workflow passes when Publish Pipeline Verdict passed" 0 pull_request "$EMPTY_PR_FAILED_RUN" \
  "Publish Pipeline Verdict passed"
CASE_CHECKS="$FAILED_CHECKS" run_case "empty pull_requests array on failed workflow fails closed when verdict failed" 1 pull_request "$EMPTY_PR_FAILED_RUN" \
  "conclusion='failure'"
run_case "empty pull_requests array still rejects fork head_repository" 1 pull_request "$EMPTY_PR_FORK_RUN" \
  "no .github/workflows/on-pull-request-review.yml run started"
run_case "captured rerun payload with wrong PR number in pull_requests still fails closed" 1 pull_request "$EMPTY_PR_WRONG_PR_RUN" \
  "no .github/workflows/on-pull-request-review.yml run started"
run_case "pull_request fails closed on spoofed workflow path" 1 pull_request "$SPOOFED_PATH" \
  "no .github/workflows/on-pull-request-review.yml run started"
run_case "pull_request fails closed on fork workflow head_repository" 1 pull_request "$FORK_RUN" \
  "no .github/workflows/on-pull-request-review.yml run started"
run_case "pull_request fails closed on mismatched head_sha" 1 pull_request "$WRONG_SHA" \
  "no .github/workflows/on-pull-request-review.yml run started"
run_case "pull_request fails closed immediately with zero sleep when run is in_progress" 1 pull_request "$PENDING_RUN" \
  "did not complete with success"
if [[ ! -s "$TMP_ROOT/sleep.log" ]]; then
  ok "in_progress Review Pull Request run triggers zero sleep calls"
else
  fail "expected zero sleep calls for in_progress run, got: $(cat "$TMP_ROOT/sleep.log")"
fi
run_case "merge_group fails closed immediately on pending run" 1 merge_group "$PENDING_RUN" \
  "did not complete with success"
run_case "pull_request fails closed when no run exists" 1 pull_request "$EMPTY_RUNS" \
  "no .github/workflows/on-pull-request-review.yml run started"
run_case "no-run error names the causes that reach it, not a fork or kill switch" 1 pull_request "$EMPTY_RUNS" \
  "after 3 reads 5s apart (a run not registered yet, a disabled workflow, or an untrusted run)"
if [[ "$(wc -l <"$TMP_ROOT/sleep.log" | tr -d ' ')" -le 2 ]] && ! grep -qx '30' "$TMP_ROOT/sleep.log"; then
  ok "missing run retries at most twice with short sleep (no 30s polling loop)"
else
  fail "expected short bounded retry for missing run, got sleeps: $(tr '\n' ' ' <"$TMP_ROOT/sleep.log")"
fi
CASE_HEAD="not-a-sha" run_case "non-40-hex head SHA fails closed" 1 pull_request "$GOOD_RUN" \
  "is not a 40-hex commit SHA"
CASE_REF="refs/heads/main" run_case "unparsable merge_group ref fails closed" 1 merge_group "$GOOD_RUN" \
  "cannot read a pull request number"
CASE_FAIL=pull run_case "merge_group pull read failure fails closed" 1 merge_group "$GOOD_RUN" \
  "could not read #42 head metadata"
CASE_FAIL=runs run_case "workflow runs read failure fails closed" 1 pull_request "$GOOD_RUN" \
  "could not read On Pull Request Review workflow runs"
CASE_FAIL=checks run_case "check-suite verdict read failure fails closed" 1 pull_request "$GOOD_RUN" \
  "could not read Publish Pipeline Verdict check run"

CAPTURED_REVIEW_RUN_SUCCESS="$(jq -c '.workflow_runs[0].conclusion = "success"' "$CAPTURED_REVIEW_RUN_FILE")"
CAPTURED_REVIEW_RUN_SPOOF="$(jq -c '.workflow_runs[0].referenced_workflows = [{"path":"evil/ci-workflows/.github/workflows/review-pull-request.yml@main","ref":"refs/heads/main"}]' "$CAPTURED_REVIEW_RUN_FILE")"
CAPTURED_REVIEW_RUN_PENDING="$(jq -c '.workflow_runs[0].status = "in_progress" | .workflow_runs[0].conclusion = null' "$CAPTURED_REVIEW_RUN_FILE")"
CAPTURED_REVIEW_REF="refs/heads/gh-readonly-queue/main/pr-$CAPTURED_REVIEW_PR-$BASE"

CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" CASE_CHECKS="$CAPTURED_REVIEW_VERDICT_PASS" \
  run_case "captured on-pull-request-review.yml passes on pull_request with captured passing verdict" 0 pull_request "$CAPTURED_REVIEW_RUN_SUCCESS" \
  ".github/workflows/on-pull-request-review.yml Publish Pipeline Verdict passed"
if grep -q "check-suites/$CAPTURED_REVIEW_SUITE/check-runs?check_name=Review%20Pull%20Request%20%2F%20Publish%20Pipeline%20Verdict" "$TMP_ROOT/log"; then
  ok "on-pull-request-review.yml queries captured check suite with Review Pull Request verdict name"
else
  fail "expected Review Pull Request check_name query on suite $CAPTURED_REVIEW_SUITE, got: $(cat "$TMP_ROOT/log")"
fi
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_PULL_REPO="$CAPTURED_REVIEW_REPO" CASE_PULL_SHA="$CAPTURED_REVIEW_HEAD" CASE_REF="$CAPTURED_REVIEW_REF" CASE_CHECKS="$CAPTURED_REVIEW_VERDICT_PASS" \
  run_case "captured on-pull-request-review.yml passes in merge_group" 0 merge_group "$CAPTURED_REVIEW_RUN_SUCCESS" \
  ".github/workflows/on-pull-request-review.yml Publish Pipeline Verdict passed"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" CASE_CHECKS="$CAPTURED_REVIEW_VERDICT_FAIL" \
  run_case "captured failing Review Pull Request Publish Pipeline Verdict fails closed" 1 pull_request "$CAPTURED_REVIEW_RUNS" \
  "did not execute a passing 'Review Pull Request / Publish Pipeline Verdict' job"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" CASE_CHECKS="$LEGACY_NAME_CHECKS" \
  run_case "legacy check-run name on on-pull-request-review.yml suite fails closed" 1 pull_request "$CAPTURED_REVIEW_RUN_SUCCESS" \
  "status='missing'"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" CASE_CHECKS="$CAPTURED_REVIEW_VERDICT_PASS" \
  run_case "spoofed on-pull-request-review.yml referenced_workflows fails closed" 1 pull_request "$CAPTURED_REVIEW_RUN_SPOOF" \
  "no .github/workflows/on-pull-request-review.yml run started"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  run_case "captured in-progress on-pull-request-review.yml fails closed with zero sleep" 1 pull_request "$CAPTURED_REVIEW_RUN_PENDING" \
  "did not complete with success"
if [[ ! -s "$TMP_ROOT/sleep.log" ]]; then
  ok "captured in-progress on-pull-request-review.yml run triggers zero sleep calls"
else
  fail "expected zero sleep calls for in-progress review run, got: $(cat "$TMP_ROOT/sleep.log")"
fi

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
