#!/usr/bin/env bash
# test-scope: .github/workflows/pr-require-checks.yml automation.json scripts/ci-require-factory-verdict.sh .github/scripts/pr-pipeline/dependabot-policy.mjs scripts/fixtures/ci-factory-verdict/workflow-runs-rerun-empty-prs.json scripts/fixtures/ci-factory-verdict/workflow-runs-on-pull-request-review.json scripts/fixtures/ci-factory-verdict/check-runs-review-publish-verdict.json scripts/fixtures/ci-factory-verdict/artifacts-review-run.json .github/scripts/pr-pipeline/fixtures/timeline-22249.json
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
      if [[ "$*" == *"--jq"* ]]; then
        printf '{"sha":"%s","repo":"%s","author":"%s","changed_files":%s}\n' "${STUB_PULL_SHA:-}" "${STUB_PULL_REPO:-}" "${STUB_PULL_AUTHOR:-}" "${STUB_PULL_CHANGED:-1}"
      else
        printf '%s\n' "$STUB_PR_DETAIL"
      fi
      ;;
    repos/*/actions/workflows/on-pull-request-review.yml/runs*)
      [[ "${STUB_FAIL:-}" != runs && "$*" == *--paginate* ]] || return 1
      if [[ -n "${STUB_RUNS_LATER:-}" && "$(grep -c 'on-pull-request-review.yml/runs' "$STUB_LOG")" -gt 1 ]]; then
        printf '%s\n' "$STUB_RUNS_LATER"
      else
        printf '%s\n' "$STUB_RUNS"
      fi
      ;;
    repos/*/issues/*/timeline*)
      [[ "${STUB_FAIL:-}" != timeline && "$*" == *--paginate* ]] || return 1
      printf '%s\n' "$STUB_TIMELINE"
      ;;
    repos/*/actions/runs/*/artifacts*)
      [[ "${STUB_FAIL:-}" != artifacts && "$*" == *--paginate* ]] || return 1
      if [[ -n "${STUB_ARTIFACTS:-}" ]]; then
        printf '%s\n' "$STUB_ARTIFACTS"
        return 0
      fi
      local run_id="${endpoint#repos/*/actions/runs/}"
      run_id="${run_id%%/*}"
      jq -cs --argjson id "$run_id" --arg pr "${STUB_ARTIFACT_PR:-$pr}" '
        {artifacts: [first(.[] | .workflow_runs // [] | .[] | select(.id == $id and .run_attempt != null))
          | {name: "automation-otel-review-\($pr)-\($id)-\(.run_attempt)", expired: false, workflow_run: {id: $id}}]}
      ' <<<"$STUB_RUNS${STUB_RUNS_LATER:+$'\n'$STUB_RUNS_LATER}"
      ;;
    repos/*/check-suites/*/check-runs*)
      [[ "${STUB_FAIL:-}" != checks ]] || return 1
      printf '%s\n' "$STUB_CHECKS"
      ;;
    *) return 1 ;;
  esac
}
EOF

mkdir -p "$TMP_ROOT/bin"
cat >"$TMP_ROOT/bin/sleep" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${SLEEP_LOG:-/dev/null}"
exit 0
EOF
chmod +x "$TMP_ROOT/bin/sleep"

FIXTURES="$ROOT/scripts/fixtures/ci-factory-verdict"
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
CAPTURED_HEAD="$(jq -r '.workflow_runs[0].head_sha' "$CAPTURED_RERUN_FILE")"
CAPTURED_REPO="$(jq -r '.workflow_runs[0].head_repository.full_name' "$CAPTURED_RERUN_FILE")"

HEAD="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
BASE="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
REF="refs/heads/gh-readonly-queue/main/pr-42-$BASE"
GOOD_CHECKS='{"check_runs":[{"id":900,"name":"Review Pull Request / Publish Pipeline Verdict","app":{"slug":"github-actions"},"status":"completed","conclusion":"success"}]}'
SKIPPED_CHECKS='{"check_runs":[{"id":901,"name":"Review Pull Request / Publish Pipeline Verdict","app":{"slug":"github-actions"},"status":"completed","conclusion":"skipped"}]}'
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
    PR_HEAD_SHA="${CASE_HEAD-$HEAD}" PR_HEAD_REPO="${CASE_HEAD_REPO-o/r}" \
    PR_AUTHOR="${CASE_AUTHOR-kyle-sexton}" PR_CHANGED_FILES="${CASE_CHANGED-1}" GITHUB_REF="${CASE_REF-$REF}" \
    STUB_PULL_SHA="${CASE_PULL_SHA-$HEAD}" STUB_PULL_REPO="${CASE_PULL_REPO-o/r}" \
    STUB_PULL_AUTHOR="${CASE_PULL_AUTHOR-kyle-sexton}" STUB_PULL_CHANGED="${CASE_CHANGED-1}" STUB_FILES="${CASE_FILES-[]}" \
    STUB_PR_DETAIL="${CASE_PR_DETAIL-$DEP_PR_AUTO}" STUB_COMMITS="${CASE_COMMITS-$DEP_COMMITS_AUTO}" \
    STUB_FAIL="${CASE_FAIL:-}" STUB_RUNS="$runs_json" STUB_RUNS_LATER="${CASE_RUNS_LATER:-}" STUB_TIMELINE="${CASE_TIMELINE-$NO_BASE_CHANGE}" STUB_CHECKS="${CASE_CHECKS-$GOOD_CHECKS}" \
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
CAPTURED_RERUN_AS_REVIEW="$(jq -c '.workflow_runs[0] |= (.path = ".github/workflows/on-pull-request-review.yml" | .referenced_workflows = [{"path":"melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main","ref":"refs/heads/main"}])' "$CAPTURED_RERUN_FILE")"
EMPTY_PR_FAILED_RUN="$(jq -c --arg sha "$HEAD" '.workflow_runs |= [.[0] | .head_sha = $sha | .head_repository.full_name = "o/r"]' <<<"$CAPTURED_RERUN_AS_REVIEW")"
EMPTY_PR_RUN="$(jq -c --arg sha "$HEAD" '.workflow_runs |= [.[0] | .head_sha = $sha | .head_repository.full_name = "o/r" | .conclusion = "success"]' <<<"$CAPTURED_RERUN_AS_REVIEW")"
EMPTY_PR_FORK_RUN="$(jq -c --arg sha "$HEAD" '.workflow_runs |= [.[0] | .head_sha = $sha | .head_repository.full_name = "evil/r" | .conclusion = "success"]' <<<"$CAPTURED_RERUN_AS_REVIEW")"
EMPTY_PR_WRONG_PR_RUN="$(jq -c --arg sha "$HEAD" '.workflow_runs |= [.[0] | .head_sha = $sha | .head_repository.full_name = "o/r" | .conclusion = "success" | .pull_requests = [{"number": 999}]]' <<<"$CAPTURED_RERUN_AS_REVIEW")"
CANCELLED_RUN="$(jq -c --arg sha "$HEAD" '.workflow_runs |= [.[0] | .head_sha = $sha | .head_repository.full_name = "o/r" | .conclusion = "cancelled" | .pull_requests = [{"number": 42}]]' <<<"$CAPTURED_RERUN_AS_REVIEW")"
EMPTY_RUNS='{"workflow_runs":[]}'
NO_BASE_CHANGE="$(jq -c 'map(select(.event | test("base") | not))' "$ROOT/.github/scripts/pr-pipeline/fixtures/timeline-22249.json")"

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
OTHER_PR_RECORD="did not review #42"
NO_RECORD="left no review record"
CAPTURED_ARTIFACTS="$(<"$FIXTURES/artifacts-review-run.json")"
CAPTURED_ARTIFACTS_RUN="$(jq -c --slurpfile a "$FIXTURES/artifacts-review-run.json" '.workflow_runs |= map(.id = $a[0].artifacts[0].workflow_run.id | .pull_requests = [{"number": 22468}])' <<<"$GOOD_RUN")"
for event in pull_request merge_group; do
  CASE_ARTIFACT_PR=999 run_case "$event does not count a passing review of another pull request on the same head" 1 "$event" "$GOOD_RUN" "$OTHER_PR_RECORD"
  CASE_ARTIFACT_PR=999 CASE_CHECKS="$CAPTURED_REVIEW_VERDICT_PASS" run_case "$event does not count a review of another pull request that lists none" 1 "$event" "$EMPTY_PR_RUN" "$OTHER_PR_RECORD"
  CASE_ARTIFACTS='{"artifacts":[]}' run_case "$event does not count a passing review without its record" 1 "$event" "$GOOD_RUN" "$NO_RECORD"
  CASE_ARTIFACTS='{"artifacts":[{"name":"automation-otel-review-42-10-1","expired":false,"workflow_run":{"id":11}}]}' run_case "$event does not count a record from another run" 1 "$event" "$GOOD_RUN" "$NO_RECORD"
  CASE_ARTIFACTS='{"artifacts":[{"name":"automation-otel-review-42-10-2","expired":false,"workflow_run":{"id":10}}]}' run_case "$event does not count a record from another attempt" 1 "$event" "$GOOD_RUN" "$NO_RECORD"
  CASE_ARTIFACTS='{"artifacts":[{"name":"automation-otel-review-42-10-1","expired":true,"workflow_run":{"id":10}}]}' run_case "$event counts a review whose record has expired" 0 "$event" "$GOOD_RUN" \
    "Publish Pipeline Verdict passed"
  CASE_FAIL=artifacts run_case "$event does not count a review when its record is unreadable" 1 "$event" "$GOOD_RUN" "could not read the review record"
  run_case "$event does not count a review without a run attempt" 1 "$event" "$(jq -c 'del(.workflow_runs[].run_attempt)' <<<"$GOOD_RUN")" "could not read the review record"
  CASE_ARTIFACTS=' ' run_case "$event does not count a review when the record list is empty" 1 "$event" "$GOOD_RUN" "$NO_RECORD"
  CASE_ARTIFACTS="$CAPTURED_ARTIFACTS" CASE_PR=22468 CASE_REF="refs/heads/gh-readonly-queue/main/pr-22468-$BASE" run_case "$event counts a captured review record of this pull request" 0 "$event" "$CAPTURED_ARTIFACTS_RUN" "Publish Pipeline Verdict passed"
  CASE_ARTIFACTS="$CAPTURED_ARTIFACTS" CASE_PR=22469 CASE_REF="refs/heads/gh-readonly-queue/main/pr-22469-$BASE" run_case "$event does not count a captured review record of another pull request" 1 "$event" "$(jq -c '.workflow_runs[].pull_requests = [{"number": 22469}]' <<<"$CAPTURED_ARTIFACTS_RUN")" "did not review #22469"
done
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' run_case "dependabot auto-tier PR passes when no pipeline run exists" 0 pull_request "$EMPTY_RUNS" \
  "verified auto-tier"
CASE_FAIL=files CASE_LARGE_FILES=true CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' run_case "dependabot auto-tier PR with a large lockfile patch passes" 0 pull_request "$EMPTY_RUNS" \
  "verified auto-tier"
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' run_case "dependabot auto-tier PR passes when Review Pull Request conclusion is skipped" 0 pull_request "$SKIPPED_RUN" \
  "accepting skipped .github/workflows/on-pull-request-review.yml"
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' CASE_CHECKS="$FAILED_CHECKS" run_case "dependabot auto-tier PR still fails closed when Review Pull Request failed without passing verdict" 1 pull_request "$FAILED_RUN" \
  "conclusion='failure'"
CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":".github/workflows/ci.yml"}]' run_case "dependabot workflow PR falls through and fails without pipeline run" 1 pull_request "$EMPTY_RUNS" \
  "requiring Review Pull Request verdict"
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
cp "$ROOT/scripts/ci-require-factory-verdict.sh" "$NO_CFG_BASE/scripts/ci-require-factory-verdict.sh"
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
CASE_AUTHOR="melodic-release[bot]" CASE_CHANGED=3 CASE_PR_DETAIL="$RELEASE_PR_VALID" CASE_COMMITS="$RELEASE_COMMITS_VALID" CASE_FILES="$RELEASE_FILES_VALID" CASE_CHECKS="$FAILED_CHECKS" run_case "melodic-release[bot] release PR still fails closed when Review Pull Request failed without passing verdict" 1 pull_request "$FAILED_RUN" \
  "conclusion='failure'"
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
run_case "dual-event skipped twin with higher id does not shadow passing pull_request_target run" 0 pull_request "$DUAL_EVENT_SKIPPED_NEWER" \
  "Publish Pipeline Verdict passed"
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
TIMELINE="$(<"$ROOT/.github/scripts/pr-pipeline/fixtures/timeline-22249.json")"
BASE_CHANGED_AT="$(jq -r '.[] | select(.event == "automatic_base_change_succeeded") | .created_at' <<<"$TIMELINE")"
TIMELINE_BY_HAND="$(jq -c '(.[] | select(.event == "automatic_base_change_succeeded") | .event) = "base_ref_changed"' <<<"$TIMELINE")"
TIMELINE_NO_TIME="$(jq -c '(.[] | select(.event == "base_ref_changed") | .created_at) = null' <<<"$TIMELINE_BY_HAND")"
TIMELINE_EARLIER="$(jq -c '(.[] | select(.event == "automatic_base_change_succeeded") | .created_at) |= (fromdateiso8601 - 3600 | todate)' <<<"$TIMELINE")"
created() {
  jq -c --arg at "$BASE_CHANGED_AT" --argjson offset "$2" '.workflow_runs[].created_at = ($at | fromdateiso8601 + $offset | todate)' <<<"$1"
}
RUN_OLD_BASE="$(created "$GOOD_RUN" -60)"
RUN_SAME_SECOND="$(created "$GOOD_RUN" 0)"
RUN_NEW_BASE="$(created "$GOOD_RUN" 2)"
EARLIER_BASE="started before #42's base branch last changed"
for event in pull_request merge_group; do
  for timeline in "$TIMELINE" "$TIMELINE_BY_HAND" "$TIMELINE_EARLIER"$'\n'"$TIMELINE"; do
    CASE_TIMELINE="$timeline" run_case "$event passes with a review of the current base" 0 "$event" "$RUN_NEW_BASE" \
      "Publish Pipeline Verdict passed"
    CASE_TIMELINE="$timeline" run_case "$event waits for a review of the current base" 1 "$event" "$RUN_OLD_BASE" "$EARLIER_BASE"
    CASE_TIMELINE="$timeline" run_case "$event does not count a review from the second of the base change" 1 "$event" "$RUN_SAME_SECOND" "$EARLIER_BASE"
  done
  CASE_TIMELINE="$TIMELINE" run_case "$event does not count a review without a start time" 1 "$event" "$GOOD_RUN" \
    "could not read"
  CASE_TIMELINE="$TIMELINE_NO_TIME" run_case "$event does not count a review when a base change has no time" 1 "$event" "$RUN_NEW_BASE" \
    "could not read"
  CASE_FAIL=timeline run_case "$event does not count a review when the base history is unreadable" 1 "$event" "$RUN_NEW_BASE" \
    "could not read"
  for timeline in "" "[]" "[]"$'\n'"[]"; do
    CASE_TIMELINE="$timeline" run_case "$event does not count a review when the base history is empty" 1 "$event" "$RUN_NEW_BASE" \
      "could not read"
  done
  CASE_TIMELINE="$TIMELINE" CASE_RUNS_LATER="$RUN_NEW_BASE" run_case "$event reads again when the review of the current base registers late" 0 "$event" "$RUN_OLD_BASE" \
    "Publish Pipeline Verdict passed"
  QUEUED_NEWER="$(jq -c '.workflow_runs += [.workflow_runs[0] | .id = 30 | .status = "queued" | .conclusion = null]' <<<"$GOOD_RUN")"
  SKIPPED_NEWER="$(jq -c '(.workflow_runs[] | select(.id == 30)) |= (.status = "completed" | .conclusion = "skipped")' <<<"$QUEUED_NEWER")"
  CASE_RUNS_LATER="$SKIPPED_NEWER" run_case "$event waits out a run that ends up skipped" 0 "$event" "$QUEUED_NEWER" \
    "Publish Pipeline Verdict passed"
  run_case "$event still refuses while a newer review is queued" 1 "$event" "$QUEUED_NEWER" \
    "did not complete with success"
done
FAILED_OLD_BASE="$(created "$FAILED_RUN" -60)"
CASE_TIMELINE="$TIMELINE" CASE_CHECKS="$FAILED_CHECKS" CASE_AUTHOR="dependabot[bot]" CASE_CHANGED=1 CASE_FILES='[{"filename":"package-lock.json"}]' run_case "dependabot auto-tier PR still fails on a failed review of an earlier base" 1 pull_request "$FAILED_OLD_BASE" \
  "conclusion='failure'"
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
FAILED_THEN_OTHER_BASE="$(jq -cs '{workflow_runs: [.[].workflow_runs[0]] | (.[0].id = 1)}' <<<"$(created "$FAILED_RUN" -600)$(created "$GOOD_RUN" -60)")"
for author in dependabot release; do
  for event in pull_request merge_group; do
    for status in queued in_progress; do
      CASE_CHECKS="$FAILED_CHECKS" exempt_case "$author" "a failed review still counts on $event while a newer run is $status" 1 "$event" "$(newer_run "$FAILED_RUN" "$status" null)" \
        "conclusion='failure'"
      exempt_case "$author" "a cancelled review still counts on $event while a newer run is $status" 1 "$event" "$(newer_run "$CANCELLED_RUN" "$status" null)" \
        "completed with conclusion 'cancelled'"
      CASE_CHECKS="$EMPTY_CHECKS" exempt_case "$author" "a review without a verdict still counts on $event while a newer run is $status" 1 "$event" "$(newer_run "$GOOD_RUN" "$status" null)" \
        "status='missing'"
      exempt_case "$author" "a passing review still counts on $event while a newer run is $status" 0 "$event" "$(newer_run "$GOOD_RUN" "$status" null)" \
        "Publish Pipeline Verdict passed"
      exempt_case "$author" "a first review that is $status does not block on $event" 0 "$event" "$(jq -c --arg status "$status" '.workflow_runs[].status = $status' <<<"$PENDING_RUN")" \
        "not blocking on in-progress"
      exempt_case "$author" "a skipped run and a newer one that is $status do not block on $event" 0 "$event" "$(newer_run "$SKIPPED_RUN" "$status" null)" \
        "not blocking on in-progress"
    done
    exempt_case "$author" "a newer review that passed replaces a failed one on $event" 0 "$event" "$(newer_run "$FAILED_RUN" completed '"success"')" \
      "Publish Pipeline Verdict passed"
    CASE_TIMELINE="$TIMELINE" exempt_case "$author" "a review of another base does not replace a failed one on $event" 1 "$event" "$(newer_run "$FAILED_THEN_OTHER_BASE" in_progress null)" "$EARLIER_BASE"
    CASE_TIMELINE="$TIMELINE" exempt_case "$author" "a passing review of an earlier base does not count on $event" 1 "$event" "$RUN_OLD_BASE" "$EARLIER_BASE"
    CASE_TIMELINE="$TIMELINE" exempt_case "$author" "a passing review of the current base counts on $event" 0 "$event" "$RUN_NEW_BASE" \
      "Publish Pipeline Verdict passed"
    CASE_FAIL=timeline exempt_case "$author" "a passing review does not count on $event when the base history is unreadable" 1 "$event" "$RUN_NEW_BASE" \
      "could not read"
    CASE_FAIL=timeline exempt_case "$author" "a skipped review passes on $event whatever the base history" 0 "$event" "$SKIPPED_RUN" \
      "accepting skipped"
  done
done
MANY_SKIPPED="$(jq -c '.workflow_runs = [range(100; 220) as $id | .workflow_runs[0] | .id = $id]' <<<"$SKIPPED_RUN")"
CASE_CHECKS="$FAILED_CHECKS" exempt_case dependabot "a failed review on a later page still counts" 1 pull_request "$MANY_SKIPPED"$'\n'"$FAILED_RUN" \
  "conclusion='failure'"
run_case "a passing review on a later page counts" 0 pull_request "$MANY_SKIPPED"$'\n'"$GOOD_RUN" \
  "Publish Pipeline Verdict passed"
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

test_harness::report
