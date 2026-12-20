#!/usr/bin/env bash
# test-scope: .github/workflows/pr-require-checks.yml automation.json scripts/ci-require-automation-verdict.sh .github/scripts/pr-pipeline/dependabot-policy.mjs scripts/fixtures/ci-automation-verdict/workflow-runs-rerun-empty-prs.json scripts/fixtures/ci-automation-verdict/workflow-runs-on-pull-request-review.json scripts/fixtures/ci-automation-verdict/check-runs-review-publish-verdict.json scripts/fixtures/ci-automation-verdict/artifacts-review-run.json scripts/fixtures/ci-automation-verdict/otel-review-dispatch-telemetry.jsonl scripts/fixtures/ci-automation-verdict/pull-dependabot-fragments.json scripts/fixtures/ci-automation-verdict/commits-dependabot-fragments.json scripts/fixtures/ci-automation-verdict/files-dependabot-fragments.json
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

std_step="$(awk '/- name: Check out the run'\''s standards commit/{found=1} found{print; if (/uses:/) exit}' "$WORKFLOW")"
if [[ "$std_step" == *"github.event_name == 'merge_group'"* && "$std_step" == *"github.event_name == 'pull_request'"* && "$std_step" == *"github.event.pull_request.draft != true"* ]]; then
  ok "standards checkout runs on both merge_group and non-draft pull_request"
else
  fail "standards checkout condition drifted: $std_step"
fi

mkdir -p "$TMP_ROOT/standards/components/dependabot-policy" "$TMP_ROOT/standards/components/trusted-actors"
cat >"$TMP_ROOT/standards/components/trusted-actors/trusted-actors.json" <<'EOF'
{
  "version": 1,
  "actors": [
    { "id": 153232337, "login": "kyle-sexton", "kind": "human" },
    { "id": 337595936, "login": "melodic-automation-lanes[bot]", "kind": "bot" }
  ]
}
EOF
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
      if [[ "$endpoint" == *"event=workflow_dispatch"* ]]; then
        [[ "${STUB_FAIL:-}" != dispatch_runs && "$*" == *--paginate* ]] || return 1
        printf '%s\n' "${STUB_DISPATCH_RUNS:-$STUB_RUNS}"
      else
        [[ "${STUB_FAIL:-}" != runs ]] || return 1
        printf '%s\n' "$STUB_RUNS"
      fi
      ;;
    repos/*/issues/*/comments*)
      [[ "${STUB_FAIL:-}" != comments && "$*" == *--paginate* ]] || return 1
      printf '%s\n' "${STUB_COMMENTS:-[]}"
      ;;
    repos/*/actions/runs/*/artifacts*)
      [[ "${STUB_FAIL:-}" != artifacts && "$*" == *--paginate* ]] || return 1
      local run_id="${endpoint#repos/*/actions/runs/}"
      run_id="${run_id%%/*}"
      if [[ -n "${STUB_ARTIFACTS_BY_RUN:-}" ]]; then
        [[ "${STUB_FAIL_ARTIFACT_RUN:-}" != "$run_id" ]] || return 1
        jq -c --arg rid "$run_id" '.[$rid] // {"artifacts":[]}' <<<"$STUB_ARTIFACTS_BY_RUN"
        return 0
      fi
      if [[ -n "${STUB_ARTIFACTS:-}" ]]; then
        printf '%s\n' "$STUB_ARTIFACTS"
        return 0
      fi
      local d_runs="${STUB_DISPATCH_RUNS:-}"
      [[ -n "$d_runs" ]] || d_runs='{"workflow_runs":[]}'
      jq -sc --argjson id "$run_id" --arg pr "${STUB_ARTIFACT_PR:-$pr}" '
        {artifacts: [first(.[] | .workflow_runs // [] | .[] | select(.id == $id and .run_attempt != null))
          | {name: "automation-otel-review-\($pr)-\($id)-\(.run_attempt)", expired: false, workflow_run: {id: $id}}]}
      ' <<<"${STUB_RUNS}"$'\n'"$d_runs"
      ;;
    repos/*/check-suites/*/check-runs*)
      if [[ "$endpoint" == *"Verify%20Trigger"* ]]; then
        [[ "${STUB_FAIL:-}" != verify_trigger ]] || return 1
        local vt_checks="${STUB_VERIFY_TRIGGER_CHECKS:-}"
        [[ -n "$vt_checks" ]] || vt_checks='{"check_runs":[]}'
        printf '%s\n' "$vt_checks"
      else
        [[ "${STUB_FAIL:-}" != checks ]] || return 1
        if [[ -n "${STUB_CHECKS_BY_SUITE:-}" ]]; then
          local suite_num="${endpoint#*check-suites/}"
          suite_num="${suite_num%%/check-runs*}"
          [[ "${STUB_FAIL_SUITE:-}" != "$suite_num" ]] || return 1
          jq -c --arg sid "$suite_num" '.[$sid] // {"check_runs":[]}' <<<"$STUB_CHECKS_BY_SUITE"
        else
          printf '%s\n' "$STUB_CHECKS"
        fi
      fi
      ;;
    *) return 1 ;;
  esac
}
download_run_artifact() {
  local run_id="$1" artifact_name="$2" dest_dir="$3"
  printf 'download %s %s\n' "$run_id" "$artifact_name" >>"$STUB_LOG"
  mkdir -p "$dest_dir"
  case "$artifact_name" in
    automation-pr-context-*)
      [[ "${STUB_FAIL_DOWNLOAD:-}" != ctx ]] || return 1
      [[ -z "${STUB_CTX_SUMMARY:-}" ]] || printf '%s\n' "$STUB_CTX_SUMMARY" >"$dest_dir/partition-summary.json"
      ;;
    automation-otel-review-*)
      [[ "${STUB_FAIL_DOWNLOAD:-}" != otel ]] || return 1
      [[ -z "${STUB_OTEL_TELEMETRY:-}" ]] || printf '%s\n' "$STUB_OTEL_TELEMETRY" >"$dest_dir/telemetry.jsonl"
      [[ -z "${STUB_OTEL_ROLLUP:-}" ]] || printf '%s\n' "$STUB_OTEL_ROLLUP" >"$dest_dir/rollup.jsonl"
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
SYNC_PR_VALID='{"user":{"login":"melodic-standards-sync[bot]","id":300666570},"head":{"ref":"chore/standards-sync","sha":"'"$HEAD"'","repo":{"full_name":"o/r"}},"commits":1,"changed_files":2}'
SYNC_PR_WRONG_BRANCH='{"user":{"login":"melodic-standards-sync[bot]","id":300666570},"head":{"ref":"feat/not-sync","sha":"'"$HEAD"'","repo":{"full_name":"o/r"}},"commits":1,"changed_files":2}'
SYNC_COMMITS_VALID='[{"sha":"'"$HEAD"'","author":{"id":300666570,"login":"melodic-standards-sync[bot]"},"committer":{"id":19864447,"login":"web-flow"},"commit":{"verification":{"verified":true,"reason":"valid"}}}]'
SYNC_COMMITS_UNVERIFIED='[{"sha":"'"$HEAD"'","author":{"id":300666570,"login":"melodic-standards-sync[bot]"},"committer":{"id":19864447,"login":"web-flow"},"commit":{"verification":{"verified":false,"reason":"unsigned"}}}]'
SYNC_FILES_VALID='[{"filename":".github/workflows/actions.lock","status":"modified"},{"filename":".github/workflows/maintenance-scan-codeql.yml","status":"added"}]'
SYNC_FILES_TAKEOVER='[{"filename":".github/workflows/actions.lock","status":"modified"},{"filename":".github/actions/custom/action.yml","status":"modified"}]'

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
    STUB_FAIL="${CASE_FAIL:-}" STUB_RUNS="$runs_json" STUB_DISPATCH_RUNS="${CASE_DISPATCH_RUNS:-}" \
    STUB_CHECKS="${CASE_CHECKS-$GOOD_CHECKS}" STUB_VERIFY_TRIGGER_CHECKS="${CASE_VERIFY_TRIGGER_CHECKS:-}" \
    STUB_CHECKS_BY_SUITE="${CASE_CHECKS_BY_SUITE:-}" STUB_FAIL_SUITE="${CASE_FAIL_SUITE:-}" \
    STUB_ARTIFACTS="${CASE_ARTIFACTS:-}" STUB_ARTIFACTS_BY_RUN="${CASE_ARTIFACTS_BY_RUN:-}" \
    STUB_FAIL_ARTIFACT_RUN="${CASE_FAIL_ARTIFACT_RUN:-}" STUB_ARTIFACT_PR="${CASE_ARTIFACT_PR:-}" \
    STUB_COMMENTS="${CASE_COMMENTS:-[]}" LANES_APP_ID="${CASE_LANES_APP_ID:-}" \
    STUB_CTX_SUMMARY="${CASE_CTX_SUMMARY:-}" STUB_OTEL_TELEMETRY="${CASE_OTEL_TELEMETRY:-}" \
    STUB_OTEL_ROLLUP="${CASE_OTEL_ROLLUP:-}" STUB_FAIL_DOWNLOAD="${CASE_FAIL_DOWNLOAD:-}" \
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
CASE_AUTHOR="melodic-standards-sync[bot]" CASE_CHANGED=2 CASE_PR_DETAIL="$SYNC_PR_VALID" CASE_COMMITS="$SYNC_COMMITS_VALID" CASE_FILES="$SYNC_FILES_VALID" run_case "verified melodic-standards-sync[bot] chore/standards-sync PR with allowlisted files passes when no review run exists" 0 pull_request "$EMPTY_RUNS" \
  "verified chore/standards-sync branch, commit provenance, and allowlisted files (2 file(s) checked); AI review is not required"
CASE_AUTHOR="melodic-standards-sync[bot]" CASE_CHANGED=2 CASE_PR_DETAIL="$SYNC_PR_VALID" CASE_COMMITS="$SYNC_COMMITS_VALID" CASE_FILES="$SYNC_FILES_TAKEOVER" run_case "melodic-standards-sync[bot] touching non-allowlisted .github/actions path fails closed when no review run exists" 1 pull_request "$EMPTY_RUNS" \
  "failed verified chore/standards-sync provenance or file allowlist check; requiring Review Pull Request verdict"
CASE_AUTHOR="melodic-standards-sync[bot]" CASE_CHANGED=2 CASE_PR_DETAIL="$SYNC_PR_WRONG_BRANCH" CASE_COMMITS="$SYNC_COMMITS_VALID" CASE_FILES="$SYNC_FILES_VALID" run_case "melodic-standards-sync[bot] on non-sync branch fails closed when no review run exists" 1 pull_request "$EMPTY_RUNS" \
  "failed verified chore/standards-sync provenance or file allowlist check; requiring Review Pull Request verdict"
CASE_AUTHOR="melodic-standards-sync[bot]" CASE_CHANGED=2 CASE_PR_DETAIL="$SYNC_PR_VALID" CASE_COMMITS="$SYNC_COMMITS_UNVERIFIED" CASE_FILES="$SYNC_FILES_VALID" run_case "melodic-standards-sync[bot] with unverified commit fails closed when no review run exists" 1 pull_request "$EMPTY_RUNS" \
  "failed verified chore/standards-sync provenance or file allowlist check; requiring Review Pull Request verdict"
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
  "is in_progress ($CAPTURED_REVIEW_RUN_BASE_URL/20) and did not complete with success yet"
DUAL_EVENT_QUEUED_WITH_NOOP_TWIN="$(captured_review_variants 15:505:pull_request:queued:null 25:525:pull_request_target:completed:success)"
CASE_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD_REPO="$CAPTURED_REVIEW_REPO" CASE_HEAD="$CAPTURED_REVIEW_HEAD" CASE_PR="$CAPTURED_REVIEW_PR" \
  CASE_CHECKS_BY_SUITE='{"525":'"$EMPTY_CHECKS"'}' run_case "dual-event no-op completed twin reports queued opposite-event run instead of missing verdict" 1 pull_request "$DUAL_EVENT_QUEUED_WITH_NOOP_TWIN" \
  "is queued ($CAPTURED_REVIEW_RUN_BASE_URL/15) and did not complete with success yet"
if [[ ! -s "$TMP_ROOT/sleep.log" ]]; then
  ok "queued twin behind completed no-op twin triggers zero sleep calls"
else
  fail "expected zero sleep calls for queued twin behind no-op twin, got: $(cat "$TMP_ROOT/sleep.log")"
fi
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

MAIN_TIP="cccccccccccccccccccccccccccccccccccccccc"
DISPATCH_REF_WF='[{"path":"melodic-software/ci-workflows/.github/workflows/verify-trigger.yml@main","ref":"refs/heads/main"},{"path":"melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main","ref":"refs/heads/main"}]'
DISPATCH_ACTOR='{"id":153232337,"login":"kyle-sexton","type":"User"}'
DISPATCH_UNTRUSTED_ACTOR='{"id":999999,"login":"intruder","type":"User"}'
DISPATCH_BOT_ACTOR='{"id":337595936,"login":"melodic-automation-lanes[bot]","type":"Bot"}'
DISPATCH_RUN='{"workflow_runs":[{"id":100,"check_suite_id":600,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_branch":"main","head_sha":"'"$MAIN_TIP"'","head_repository":{"full_name":"o/r"},"event":"workflow_dispatch","pull_requests":[],"referenced_workflows":'"$DISPATCH_REF_WF"',"status":"completed","conclusion":"success","actor":'"$DISPATCH_ACTOR"',"triggering_actor":'"$DISPATCH_ACTOR"',"html_url":"https://github.com/o/r/actions/runs/100"}]}'
DISPATCH_VERIFY_PASS='{"check_runs":[{"id":910,"name":"Verify Trigger / Verify Trigger","app":{"slug":"github-actions"},"status":"completed","conclusion":"success","started_at":"2026-12-19T10:00:00Z","completed_at":"2026-12-19T10:00:05Z"}]}'
DISPATCH_VERIFY_FAIL='{"check_runs":[{"id":910,"name":"Verify Trigger / Verify Trigger","app":{"slug":"github-actions"},"status":"completed","conclusion":"failure","started_at":"2026-12-19T10:00:00Z","completed_at":"2026-12-19T10:00:05Z"}]}'
DISPATCH_VERIFY_FOREIGN='{"check_runs":[{"id":910,"name":"Verify Trigger / Verify Trigger","app":{"slug":"third-party-app"},"status":"completed","conclusion":"success","started_at":"2026-12-19T10:00:00Z","completed_at":"2026-12-19T10:00:05Z"}]}'
DISPATCH_VERDICT_PASS='{"check_runs":[{"id":920,"name":"Review Pull Request / Publish Pipeline Verdict","app":{"slug":"github-actions"},"status":"completed","conclusion":"success","started_at":"2026-12-19T10:01:00Z","completed_at":"2026-12-19T10:01:30Z"}]}'
DISPATCH_VERDICT_NO_TS='{"check_runs":[{"id":920,"name":"Review Pull Request / Publish Pipeline Verdict","app":{"slug":"github-actions"},"status":"completed","conclusion":"success"}]}'

make_verdict_comment() {
  local id="$1" actor="$2" updated="$3" body="$4"
  local login="${actor%%|*}" rest="${actor#*|}"
  local uid="${rest%%|*}" utype="${rest#*|}"
  jq -nc --argjson id "$id" --arg login "$login" --argjson uid "$uid" --arg utype "$utype" --arg updated "$updated" --arg body "$body" \
    '[{id: $id, user: {login: $login, id: $uid, type: $utype}, created_at: $updated, updated_at: $updated, body: $body}]'
}

LANES_BOT_ACTOR='melodic-automation-lanes[bot]|337595936|Bot'
GHA_BOT_ACTOR='github-actions[bot]|41898282|Bot'
DISPATCH_COMMENT_BODY=$'<!-- automation-review-pull-request -->\n<!-- automation-review-pull-request:v1 sha='"$HEAD"$' outcome=pass code=pass code_findings=0 code_provenance=none security=pass security_findings=0 security_provenance=none -->\n### Pull Request Review Passed'
DISPATCH_COMMENT_LANES="$(make_verdict_comment 700 "$LANES_BOT_ACTOR" "2026-12-19T10:01:15Z" "$DISPATCH_COMMENT_BODY")"
DISPATCH_COMMENT_GHA="$(make_verdict_comment 701 "$GHA_BOT_ACTOR" "2026-12-19T10:01:15Z" "$DISPATCH_COMMENT_BODY")"
DISPATCH_COMMENT_SEC_SKIP="$(make_verdict_comment 702 "$LANES_BOT_ACTOR" "2026-12-19T10:01:15Z" $'<!-- automation-review-pull-request -->\n<!-- automation-review-pull-request:v1 sha='"$HEAD"$' outcome=pass code=pass code_findings=0 code_provenance=none security=skip security_findings=0 security_provenance=none -->\n### Pull Request Review Passed')"
DISPATCH_COMMENT_DEGRADED="$(make_verdict_comment 703 "$LANES_BOT_ACTOR" "2026-12-19T10:01:15Z" $'<!-- automation-review-pull-request -->\n<!-- automation-review-pull-request:v1 sha='"$HEAD"$' outcome=pass code=skip code_findings=0 code_provenance=degraded-deterministic security=skip security_findings=0 security_provenance=degraded-deterministic -->\n### Pull Request Review Passed')"
DISPATCH_COMMENT_PLUS_UNTRUSTED="$(jq -c '. + [{id: 799, user: {login: "intruder", id: 999999, type: "User"}, created_at: "2026-12-19T10:05:00Z", updated_at: "2026-12-19T10:05:00Z", body: "<!-- automation-review-pull-request -->\n<!-- automation-review-pull-request:v1 sha='"$HEAD"$' outcome=fail code=fail security=fail -->"}]' <<<"$DISPATCH_COMMENT_LANES")"

TRUSTED_STANDARDS="$TMP_ROOT/standards-trusted"
mkdir -p "$TRUSTED_STANDARDS/components/trusted-actors"
cat >"$TRUSTED_STANDARDS/components/trusted-actors/trusted-actors.json" <<'EOF'
{
  "version": 1,
  "actors": [
    { "id": 153232337, "login": "kyle-sexton", "kind": "human" },
    { "id": 337595936, "login": "melodic-automation-lanes[bot]", "kind": "bot" }
  ]
}
EOF

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch on main passes on pull_request when no pull_request run exists" 0 pull_request "$EMPTY_RUNS" \
  "workflow_dispatch Publish Pipeline Verdict passed (https://github.com/o/r/actions/runs/100)"
if [[ ! -s "$TMP_ROOT/sleep.log" ]]; then
  ok "passing workflow_dispatch on empty pull_request runs triggers zero sleep calls"
else
  fail "expected zero sleep calls for passing workflow_dispatch, got: $(cat "$TMP_ROOT/sleep.log")"
fi

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS_BY_SUITE='{"501":'"$FAILED_CHECKS"',"600":'"$DISPATCH_VERDICT_PASS"'}' CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "newer workflow_dispatch on main passes after failed pull_request run" 0 pull_request "$FAILED_RUN" \
  "workflow_dispatch Publish Pipeline Verdict passed (https://github.com/o/r/actions/runs/100)"

CASE_STANDARDS="$TRUSTED_STANDARDS" CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS_BY_SUITE='{"501":'"$FAILED_CHECKS"',"600":'"$DISPATCH_VERDICT_PASS"'}' CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch on main passes in merge_group with trusted-actors verification" 0 merge_group "$FAILED_RUN" \
  "workflow_dispatch Publish Pipeline Verdict passed (https://github.com/o/r/actions/runs/100)"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_GHA" \
  run_case "workflow_dispatch fails closed on github-actions[bot] verdict comment" 1 pull_request "$EMPTY_RUNS" \
  "no trusted verdict comment on #42"

DISPATCH_ARTS_FRESH='{"artifacts":[{"name":"automation-otel-review-42-100-1","expired":false,"workflow_run":{"id":100}},{"name":"automation-pr-context-42-1","expired":false,"workflow_run":{"id":100}},{"name":"automation-otel-code-review-p01-primary-1","expired":false,"workflow_run":{"id":100}},{"name":"automation-otel-security-review-p01-primary-1","expired":false,"workflow_run":{"id":100}}]}'
DISPATCH_ARTS_CODE_ONLY='{"artifacts":[{"name":"automation-otel-review-42-100-1","expired":false,"workflow_run":{"id":100}},{"name":"automation-pr-context-42-1","expired":false,"workflow_run":{"id":100}},{"name":"automation-otel-code-review-p01-primary-1","expired":false,"workflow_run":{"id":100}}]}'
DISPATCH_ARTS_EXPIRED_CTX='{"artifacts":[{"name":"automation-otel-review-42-100-1","expired":false,"workflow_run":{"id":100}},{"name":"automation-pr-context-42-1","expired":true,"workflow_run":{"id":100}}]}'
DISPATCH_ARTS_OTHER_CTX='{"artifacts":[{"name":"automation-otel-review-42-100-1","expired":false,"workflow_run":{"id":100}},{"name":"automation-pr-context-999-1","expired":false,"workflow_run":{"id":100}}]}'
CTX_SUMMARY_VALID='{"schema_version":1,"pr_number":42,"head_sha":"'"$HEAD"'","tier":1,"coverage_mode":"full","partition_count":1,"deduped_summary":{"pure_renames":[],"copies_unchanged":[],"generated_media":[],"binaries":[],"submodules":[]},"partitions":[{"id":"01","partitionId":"partition-01","partitionMode":"full","diffFile":"pr.diff","byteLength":1015,"fileCount":1,"requiredFilesReviewed":[".github/workflows/on-pull-request-review.yml"]}]}'
CTX_SUMMARY_WRONG_SHA="$(jq -c --arg sha "$BASE" '.head_sha = $sha' <<<"$CTX_SUMMARY_VALID")"
CTX_SUMMARY_WRONG_PR="$(jq -c '.pr_number = 999' <<<"$CTX_SUMMARY_VALID")"
OTEL_TELEM_PASS=$'{"resourceSpans":[{"resource":{"attributes":[{"key":"service.name","value":{"stringValue":"automation-core"}}]},"scopeSpans":[{"scope":{"name":"automation-core","version":"1.0.0"},"spans":[{"traceId":"5eb03cd36b3b2d6ba6af80df55de9393","spanId":"136367b87aa8fce8","parentSpanId":"136367b87aa8fce8","name":"automation.review.pull-request-review","kind":3,"startTimeUnixNano":"1797719652106000000","endTimeUnixNano":"1797719652106000000","attributes":[{"key":"automation.stage","value":{"stringValue":"review"}},{"key":"automation.harness","value":{"stringValue":"claude-code"}},{"key":"automation.provider","value":{"stringValue":"anthropic"}},{"key":"automation.work_type","value":{"stringValue":"review"}},{"key":"automation.capability_tier","value":{"stringValue":"balanced"}},{"key":"automation.routing_enforcement","value":{"stringValue":"catalog-enforced"}},{"key":"automation.stop_reason","value":{"stringValue":"completed"}},{"key":"automation.status","value":{"stringValue":"pass"}},{"key":"automation.turns_used","value":{"intValue":"0"}},{"key":"automation.duration_ms","value":{"intValue":"0"}},{"key":"cicd.pipeline.run.id","value":{"stringValue":"100"}},{"key":"gen_ai.system","value":{"stringValue":"anthropic"}},{"key":"gen_ai.request.model","value":{"stringValue":"unknown"}},{"key":"gen_ai.usage.input_tokens","value":{"intValue":"0"}},{"key":"gen_ai.usage.output_tokens","value":{"intValue":"0"}},{"key":"automation.capability","value":{"stringValue":"pull-request-review"}}],"status":{"code":1}}]}]}]}\n{"schemaVersion":1,"eventId":"43b9c8e5293039e46cd9936a","eventType":"stage.completed","timestamp":"2026-12-19T22:34:12.106Z","traceparent":"00-5eb03cd36b3b2d6ba6af80df55de9393-136367b87aa8fce8-01","repository":"o/r","stage":"review","status":"completed","workItemRef":{"provider":"github","id":"42","url":"https://github.com/o/r/pull/42"},"runRef":{"id":"100","url":"https://github.com/o/r/actions/runs/100","runner":"Linux","attempt":1},"deepLinks":[],"dispatchMetadata":{"capability":"pull-request-review","outcome":"success","entityKind":"pr","entityId":"42","baseRef":"main","runId":"100","runAttempt":1}}'
OTEL_TELEM_FAIL="${OTEL_TELEM_PASS//\"outcome\":\"success\"/\"outcome\":\"failure\"}"
OTEL_ROLLUP_PASS='{"windowStartIso":"2026-12-19T22:34:12.106Z","windowEndIso":"2026-12-19T22:34:12.106Z","runsTotal":2,"passCount":2,"failCount":0,"skipCount":0,"holdCount":0}'
OTEL_ROLLUP_SINGLE='{"windowStartIso":"2026-12-19T22:34:12.106Z","windowEndIso":"2026-12-19T22:34:12.106Z","runsTotal":1,"passCount":1,"failCount":0,"skipCount":0,"holdCount":0}'
OTEL_ROLLUP_HOLD='{"windowStartIso":"2026-12-19T22:34:12.106Z","windowEndIso":"2026-12-19T22:34:12.106Z","runsTotal":2,"passCount":1,"failCount":0,"skipCount":0,"holdCount":1}'

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_ARTIFACTS="$DISPATCH_ARTS_FRESH" CASE_CTX_SUMMARY="$CTX_SUMMARY_VALID" CASE_OTEL_TELEMETRY="$OTEL_TELEM_PASS" CASE_OTEL_ROLLUP="$OTEL_ROLLUP_PASS" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch clean first-pass passes with no PR comment via immutable context and telemetry artifacts" 0 pull_request "$EMPTY_RUNS" \
  "workflow_dispatch Publish Pipeline Verdict passed (https://github.com/o/r/actions/runs/100)"
CASE_STANDARDS="$TRUSTED_STANDARDS" CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_ARTIFACTS="$DISPATCH_ARTS_FRESH" CASE_CTX_SUMMARY="$CTX_SUMMARY_VALID" CASE_OTEL_TELEMETRY="$OTEL_TELEM_PASS" CASE_OTEL_ROLLUP="$OTEL_ROLLUP_PASS" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch clean first-pass passes in merge_group with no PR comment" 0 merge_group "$EMPTY_RUNS" \
  "workflow_dispatch Publish Pipeline Verdict passed (https://github.com/o/r/actions/runs/100)"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_ARTIFACTS="$DISPATCH_ARTS_CODE_ONLY" CASE_CTX_SUMMARY="$CTX_SUMMARY_VALID" CASE_OTEL_TELEMETRY="$OTEL_TELEM_PASS" CASE_OTEL_ROLLUP="$OTEL_ROLLUP_PASS" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch fails closed on partial-stage run missing security-review lane artifact" 1 pull_request "$EMPTY_RUNS" \
  "did not run both code-review and security-review stages"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_ARTIFACTS="$DISPATCH_ARTS_FRESH" CASE_CTX_SUMMARY="$CTX_SUMMARY_VALID" CASE_OTEL_TELEMETRY="$OTEL_TELEM_PASS" CASE_OTEL_ROLLUP="$OTEL_ROLLUP_SINGLE" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch fails closed when rollup records fewer than two review lanes" 1 pull_request "$EMPTY_RUNS" \
  "review telemetry artifact did not record a passing outcome"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_ARTIFACTS="$DISPATCH_ARTS_FRESH" CASE_CTX_SUMMARY="$CTX_SUMMARY_VALID" CASE_OTEL_TELEMETRY="$OTEL_TELEM_PASS" CASE_OTEL_ROLLUP="$OTEL_ROLLUP_HOLD" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch fails closed when rollup records a held lane" 1 pull_request "$EMPTY_RUNS" \
  "review telemetry artifact did not record a passing outcome"
CASE_STANDARDS="" CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_ARTIFACTS="$DISPATCH_ARTS_FRESH" CASE_CTX_SUMMARY="$CTX_SUMMARY_VALID" CASE_OTEL_TELEMETRY="$OTEL_TELEM_PASS" CASE_OTEL_ROLLUP="$OTEL_ROLLUP_PASS" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch fails closed when STANDARDS_DIR is unset" 1 pull_request "$EMPTY_RUNS" \
  "trusted-actors.json is unavailable"
CASE_STANDARDS="$TMP_ROOT/no-trusted-actors" CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_ARTIFACTS="$DISPATCH_ARTS_FRESH" CASE_CTX_SUMMARY="$CTX_SUMMARY_VALID" CASE_OTEL_TELEMETRY="$OTEL_TELEM_PASS" CASE_OTEL_ROLLUP="$OTEL_ROLLUP_PASS" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch fails closed when trusted-actors.json is missing" 1 pull_request "$EMPTY_RUNS" \
  "trusted-actors.json is unavailable"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_ARTIFACTS="$DISPATCH_ARTS_EXPIRED_CTX" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch with expired context artifact falls back to trusted melodic-automation-lanes[bot] comment" 0 pull_request "$EMPTY_RUNS" \
  "workflow_dispatch Publish Pipeline Verdict passed"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_ARTIFACTS="$DISPATCH_ARTS_FRESH" CASE_CTX_SUMMARY="$CTX_SUMMARY_WRONG_SHA" CASE_OTEL_TELEMETRY="$OTEL_TELEM_PASS" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch fails closed when context artifact head_sha does not match" 1 pull_request "$EMPTY_RUNS" \
  "context artifact does not match $HEAD"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_ARTIFACTS="$DISPATCH_ARTS_FRESH" CASE_CTX_SUMMARY="$CTX_SUMMARY_WRONG_PR" CASE_OTEL_TELEMETRY="$OTEL_TELEM_PASS" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch fails closed when context artifact pr_number does not match" 1 pull_request "$EMPTY_RUNS" \
  "context artifact does not match #42"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_ARTIFACTS="$DISPATCH_ARTS_OTHER_CTX" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch fails closed when run holds another PR context artifact" 1 pull_request "$EMPTY_RUNS" \
  "holds the context record of another pull request"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_ARTIFACTS="$DISPATCH_ARTS_FRESH" CASE_CTX_SUMMARY='not json' CASE_OTEL_TELEMETRY="$OTEL_TELEM_PASS" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch fails closed when context artifact partition-summary.json is malformed" 1 pull_request "$EMPTY_RUNS" \
  "partition-summary.json is malformed"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_ARTIFACTS="$DISPATCH_ARTS_FRESH" CASE_FAIL_DOWNLOAD=ctx CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch fails closed when context artifact download fails" 1 pull_request "$EMPTY_RUNS" \
  "could not download review artifacts"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_ARTIFACTS="$DISPATCH_ARTS_FRESH" CASE_CTX_SUMMARY="$CTX_SUMMARY_VALID" CASE_FAIL_DOWNLOAD=otel CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch fails closed when telemetry artifact download fails" 1 pull_request "$EMPTY_RUNS" \
  "could not download review artifacts"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_ARTIFACTS="$DISPATCH_ARTS_FRESH" CASE_CTX_SUMMARY="$CTX_SUMMARY_VALID" CASE_OTEL_TELEMETRY="$OTEL_TELEM_FAIL" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch fails closed when telemetry artifact records non-pass outcome (e.g. kill-switch skip)" 1 pull_request "$EMPTY_RUNS" \
  "review telemetry artifact did not record a passing outcome"

CAPTURED_OTEL_TELEM_FILE="$FIXTURES/otel-review-dispatch-telemetry.jsonl"
CAPTURED_OTEL_TELEM="$(<"$CAPTURED_OTEL_TELEM_FILE")"
CAPTURED_OTEL_PR="$(jq -rs '.[1].dispatchMetadata.entityId' "$CAPTURED_OTEL_TELEM_FILE")"
CAPTURED_OTEL_RUN_ID="$(jq -rs '.[1].runRef.id' "$CAPTURED_OTEL_TELEM_FILE")"
CAPTURED_OTEL_REPO="$(jq -rs '.[1].repository' "$CAPTURED_OTEL_TELEM_FILE")"
CAPTURED_DISPATCH_RUN="$(jq -c --argjson id "$CAPTURED_OTEL_RUN_ID" --arg repo "$CAPTURED_OTEL_REPO" '.workflow_runs[0] |= (.id = $id | .head_repository.full_name = $repo | .html_url = "https://github.com/\($repo)/actions/runs/\($id)")' <<<"$DISPATCH_RUN")"
CAPTURED_DISPATCH_ARTS="$(jq -nc --argjson id "$CAPTURED_OTEL_RUN_ID" --arg pr "$CAPTURED_OTEL_PR" '{artifacts:[{name:"automation-otel-review-\($pr)-\($id)-1",expired:false,workflow_run:{id:$id}},{name:"automation-pr-context-\($pr)-1",expired:false,workflow_run:{id:$id}},{name:"automation-otel-code-review-p01-primary-1",expired:false,workflow_run:{id:$id}},{name:"automation-otel-security-review-p01-primary-1",expired:false,workflow_run:{id:$id}}]}')"
CAPTURED_CTX_SUMMARY="$(jq -c --argjson pr "$CAPTURED_OTEL_PR" '.pr_number = $pr' <<<"$CTX_SUMMARY_VALID")"
CAPTURED_OTEL_REF="refs/heads/gh-readonly-queue/main/pr-$CAPTURED_OTEL_PR-$BASE"
CASE_REPO="$CAPTURED_OTEL_REPO" CASE_HEAD_REPO="$CAPTURED_OTEL_REPO" CASE_PR="$CAPTURED_OTEL_PR" CASE_DISPATCH_RUNS="$CAPTURED_DISPATCH_RUN" CASE_ARTIFACTS="$CAPTURED_DISPATCH_ARTS" CASE_CTX_SUMMARY="$CAPTURED_CTX_SUMMARY" CASE_OTEL_TELEMETRY="$CAPTURED_OTEL_TELEM" CASE_OTEL_ROLLUP="$OTEL_ROLLUP_PASS" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch passes on captured PR-entity telemetry without workItemRef" 0 pull_request "$EMPTY_RUNS" \
  "workflow_dispatch Publish Pipeline Verdict passed (https://github.com/$CAPTURED_OTEL_REPO/actions/runs/$CAPTURED_OTEL_RUN_ID)"
CASE_STANDARDS="$TRUSTED_STANDARDS" CASE_REPO="$CAPTURED_OTEL_REPO" CASE_PULL_REPO="$CAPTURED_OTEL_REPO" CASE_REF="$CAPTURED_OTEL_REF" CASE_DISPATCH_RUNS="$CAPTURED_DISPATCH_RUN" CASE_ARTIFACTS="$CAPTURED_DISPATCH_ARTS" CASE_CTX_SUMMARY="$CAPTURED_CTX_SUMMARY" CASE_OTEL_TELEMETRY="$CAPTURED_OTEL_TELEM" CASE_OTEL_ROLLUP="$OTEL_ROLLUP_PASS" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch passes in merge_group on captured PR-entity telemetry without workItemRef" 0 merge_group "$EMPTY_RUNS" \
  "workflow_dispatch Publish Pipeline Verdict passed (https://github.com/$CAPTURED_OTEL_REPO/actions/runs/$CAPTURED_OTEL_RUN_ID)"
CAPTURED_OTEL_WRONG_ENTITY="$(jq -cs '(.[1].dispatchMetadata.entityId = "999") | .[]' "$CAPTURED_OTEL_TELEM_FILE")"
CASE_REPO="$CAPTURED_OTEL_REPO" CASE_HEAD_REPO="$CAPTURED_OTEL_REPO" CASE_PR="$CAPTURED_OTEL_PR" CASE_DISPATCH_RUNS="$CAPTURED_DISPATCH_RUN" CASE_ARTIFACTS="$CAPTURED_DISPATCH_ARTS" CASE_CTX_SUMMARY="$CAPTURED_CTX_SUMMARY" CASE_OTEL_TELEMETRY="$CAPTURED_OTEL_WRONG_ENTITY" CASE_OTEL_ROLLUP="$OTEL_ROLLUP_PASS" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch fails closed when telemetry without workItemRef records another entityId" 1 pull_request "$EMPTY_RUNS" \
  "review telemetry artifact did not record a passing outcome"
CAPTURED_OTEL_WRONG_WORKITEM="$(jq -cs '(.[1].workItemRef = {"provider":"github","id":"999","url":"https://github.com/o/r/pull/999"}) | .[]' "$CAPTURED_OTEL_TELEM_FILE")"
CASE_REPO="$CAPTURED_OTEL_REPO" CASE_HEAD_REPO="$CAPTURED_OTEL_REPO" CASE_PR="$CAPTURED_OTEL_PR" CASE_DISPATCH_RUNS="$CAPTURED_DISPATCH_RUN" CASE_ARTIFACTS="$CAPTURED_DISPATCH_ARTS" CASE_CTX_SUMMARY="$CAPTURED_CTX_SUMMARY" CASE_OTEL_TELEMETRY="$CAPTURED_OTEL_WRONG_WORKITEM" CASE_OTEL_ROLLUP="$OTEL_ROLLUP_PASS" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch fails closed when present workItemRef.id mismatches PR number" 1 pull_request "$EMPTY_RUNS" \
  "review telemetry artifact did not record a passing outcome"
CAPTURED_OTEL_WRONG_SPAN_ENTITY="$(jq -cs '(.[0].resourceSpans[0].scopeSpans[0].spans[0].attributes |= map(if .key == "automation.entity.id" then .value.stringValue = "999" else . end)) | .[]' "$CAPTURED_OTEL_TELEM_FILE")"
CASE_REPO="$CAPTURED_OTEL_REPO" CASE_HEAD_REPO="$CAPTURED_OTEL_REPO" CASE_PR="$CAPTURED_OTEL_PR" CASE_DISPATCH_RUNS="$CAPTURED_DISPATCH_RUN" CASE_ARTIFACTS="$CAPTURED_DISPATCH_ARTS" CASE_CTX_SUMMARY="$CAPTURED_CTX_SUMMARY" CASE_OTEL_TELEMETRY="$CAPTURED_OTEL_WRONG_SPAN_ENTITY" CASE_OTEL_ROLLUP="$OTEL_ROLLUP_PASS" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch fails closed when span automation.entity.id mismatches PR number" 1 pull_request "$EMPTY_RUNS" \
  "review telemetry artifact did not record a passing outcome"
CAPTURED_OTEL_WRONG_SPAN_KIND="$(jq -cs '(.[0].resourceSpans[0].scopeSpans[0].spans[0].attributes |= map(if .key == "automation.entity.kind" then .value.stringValue = "issue" else . end)) | .[]' "$CAPTURED_OTEL_TELEM_FILE")"
CASE_REPO="$CAPTURED_OTEL_REPO" CASE_HEAD_REPO="$CAPTURED_OTEL_REPO" CASE_PR="$CAPTURED_OTEL_PR" CASE_DISPATCH_RUNS="$CAPTURED_DISPATCH_RUN" CASE_ARTIFACTS="$CAPTURED_DISPATCH_ARTS" CASE_CTX_SUMMARY="$CAPTURED_CTX_SUMMARY" CASE_OTEL_TELEMETRY="$CAPTURED_OTEL_WRONG_SPAN_KIND" CASE_OTEL_ROLLUP="$OTEL_ROLLUP_PASS" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch fails closed when span automation.entity.kind is not pr" 1 pull_request "$EMPTY_RUNS" \
  "review telemetry artifact did not record a passing outcome"
CAPTURED_OTEL_WRONG_REPO="$(jq -cs '(.[1].repository = "other/repo") | .[]' "$CAPTURED_OTEL_TELEM_FILE")"
CASE_REPO="$CAPTURED_OTEL_REPO" CASE_HEAD_REPO="$CAPTURED_OTEL_REPO" CASE_PR="$CAPTURED_OTEL_PR" CASE_DISPATCH_RUNS="$CAPTURED_DISPATCH_RUN" CASE_ARTIFACTS="$CAPTURED_DISPATCH_ARTS" CASE_CTX_SUMMARY="$CAPTURED_CTX_SUMMARY" CASE_OTEL_TELEMETRY="$CAPTURED_OTEL_WRONG_REPO" CASE_OTEL_ROLLUP="$OTEL_ROLLUP_PASS" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch fails closed when telemetry lifecycle event repository mismatches" 1 pull_request "$EMPTY_RUNS" \
  "review telemetry artifact did not record a passing outcome"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_SEC_SKIP" \
  run_case "workflow_dispatch fails closed when comment records security=skip without deterministic provenance" 1 pull_request "$EMPTY_RUNS" \
  "did not record a passing review"

DISPATCH_NEWER_IN_PROGRESS="$(jq -c '.workflow_runs += [(.workflow_runs[0] | .id = 160 | .check_suite_id = 660 | .status = "in_progress" | .conclusion = null | .html_url = "https://github.com/o/r/actions/runs/160")]' <<<"$DISPATCH_RUN")"
DISPATCH_ARTS_NEWER_CTX_ONLY='{"160":{"artifacts":[{"name":"automation-pr-context-42-1","expired":false,"workflow_run":{"id":160}}]},"100":{"artifacts":[{"name":"automation-otel-review-42-100-1","expired":false,"workflow_run":{"id":100}},{"name":"automation-pr-context-42-1","expired":false,"workflow_run":{"id":100}},{"name":"automation-otel-code-review-p01-primary-1","expired":false,"workflow_run":{"id":100}},{"name":"automation-otel-security-review-p01-primary-1","expired":false,"workflow_run":{"id":100}}]}}'
CASE_DISPATCH_RUNS="$DISPATCH_NEWER_IN_PROGRESS" CASE_ARTIFACTS_BY_RUN="$DISPATCH_ARTS_NEWER_CTX_ONLY" CASE_CTX_SUMMARY="$CTX_SUMMARY_VALID" CASE_OTEL_TELEMETRY="$OTEL_TELEM_PASS" CASE_OTEL_ROLLUP="$OTEL_ROLLUP_PASS" CASE_CHECKS_BY_SUITE='{"600":'"$DISPATCH_VERDICT_PASS"'}' CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "newer in-progress workflow_dispatch with context artifact blocks older passing dispatch run" 1 pull_request "$EMPTY_RUNS" \
  "workflow_dispatch run (https://github.com/o/r/actions/runs/160) is in_progress"

DISPATCH_NEWER_EARLY_FAIL="$(jq -c '.workflow_runs += [(.workflow_runs[0] | .id = 160 | .check_suite_id = 660 | .status = "completed" | .conclusion = "failure" | .html_url = "https://github.com/o/r/actions/runs/160")]' <<<"$DISPATCH_RUN")"
CASE_DISPATCH_RUNS="$DISPATCH_NEWER_EARLY_FAIL" CASE_ARTIFACTS_BY_RUN="$DISPATCH_ARTS_NEWER_CTX_ONLY" CASE_CTX_SUMMARY="$CTX_SUMMARY_VALID" CASE_OTEL_TELEMETRY="$OTEL_TELEM_PASS" CASE_OTEL_ROLLUP="$OTEL_ROLLUP_PASS" CASE_CHECKS_BY_SUITE='{"600":'"$DISPATCH_VERDICT_PASS"'}' CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "newer early-failed workflow_dispatch with context artifact blocks older passing dispatch run" 1 pull_request "$EMPTY_RUNS" \
  "workflow_dispatch run (https://github.com/o/r/actions/runs/160) completed with conclusion 'failure'"

DISPATCH_PAGINATED_RUNS="$(jq -c '.workflow_runs = [(.workflow_runs[0] | .id = 150 | .check_suite_id = 650 | .html_url = "https://github.com/o/r/actions/runs/150")]' <<<"$DISPATCH_RUN")"$'\n'"$DISPATCH_RUN"
CASE_DISPATCH_RUNS="$DISPATCH_PAGINATED_RUNS" CASE_ARTIFACTS_BY_RUN='{"150":{"artifacts":[{"name":"automation-otel-review-999-150-1","expired":false,"workflow_run":{"id":150}}]},"100":{"artifacts":[{"name":"automation-otel-review-42-100-1","expired":false,"workflow_run":{"id":100}}]}}' CASE_CHECKS_BY_SUITE='{"600":'"$DISPATCH_VERDICT_PASS"'}' CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch finds passing run on page 2 of paginated runs response" 0 pull_request "$EMPTY_RUNS" \
  "workflow_dispatch Publish Pipeline Verdict passed (https://github.com/o/r/actions/runs/100)"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_DEGRADED" \
  run_case "workflow_dispatch on main passes on degraded-deterministic code provenance" 0 pull_request "$EMPTY_RUNS" \
  "workflow_dispatch Publish Pipeline Verdict passed"

DISPATCH_WITH_NEWER_OTHER_PR="$(jq -c '.workflow_runs += [(.workflow_runs[0] | .id = 150 | .check_suite_id = 650 | .html_url = "https://github.com/o/r/actions/runs/150")]' <<<"$DISPATCH_RUN")"
DISPATCH_ARTIFACTS_TWO_PRS='{"150":{"artifacts":[{"name":"automation-otel-review-999-150-1","expired":false,"workflow_run":{"id":150}}]},"100":{"artifacts":[{"name":"automation-otel-review-42-100-1","expired":false,"workflow_run":{"id":100}}]}}'
CASE_DISPATCH_RUNS="$DISPATCH_WITH_NEWER_OTHER_PR" CASE_ARTIFACTS_BY_RUN="$DISPATCH_ARTIFACTS_TWO_PRS" CASE_CHECKS_BY_SUITE='{"600":'"$DISPATCH_VERDICT_PASS"'}' CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch skips newer dispatch run for another PR and accepts passing run for this PR" 0 pull_request "$EMPTY_RUNS" \
  "workflow_dispatch Publish Pipeline Verdict passed (https://github.com/o/r/actions/runs/100)"

DISPATCH_WITH_21_NEWER_OTHER_PRS="$(jq -c '
  .workflow_runs[0] as $base
  | .workflow_runs = ([$base] + [range(101; 122) as $id | $base | .id = $id | .check_suite_id = ($id + 500) | .html_url = "https://github.com/o/r/actions/runs/\($id)"])
' <<<"$DISPATCH_RUN")"
DISPATCH_ARTIFACTS_22_RUNS="$(jq -nc '
  ([range(101; 122) as $id | {key: ($id | tostring), value: {artifacts: [{name: "automation-otel-review-999-\($id)-1", expired: false, workflow_run: {id: $id}}]}}]
   + [{key: "100", value: {artifacts: [{name: "automation-otel-review-42-100-1", expired: false, workflow_run: {id: 100}}]}}])
  | from_entries
')"
CASE_DISPATCH_RUNS="$DISPATCH_WITH_21_NEWER_OTHER_PRS" CASE_ARTIFACTS_BY_RUN="$DISPATCH_ARTIFACTS_22_RUNS" CASE_CHECKS_BY_SUITE='{"600":'"$DISPATCH_VERDICT_PASS"'}' CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch scans past more than 20 newer dispatch runs for other PRs" 0 pull_request "$EMPTY_RUNS" \
  "workflow_dispatch Publish Pipeline Verdict passed (https://github.com/o/r/actions/runs/100)"

NEWER_NOOP_PR_RUN="$(jq -c '.workflow_runs[0].id = 250 | .workflow_runs[0].check_suite_id = 550' <<<"$GOOD_RUN")"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS_BY_SUITE='{"550":'"$EMPTY_CHECKS"',"600":'"$DISPATCH_VERDICT_PASS"'}' CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "newer verdictless no-op pull_request run does not shadow passing workflow_dispatch run" 0 pull_request "$NEWER_NOOP_PR_RUN" \
  "workflow_dispatch Publish Pipeline Verdict passed (https://github.com/o/r/actions/runs/100)"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_PLUS_UNTRUSTED" \
  run_case "untrusted user comment after valid bot verdict comment does not shadow workflow_dispatch pass" 0 pull_request "$EMPTY_RUNS" \
  "workflow_dispatch Publish Pipeline Verdict passed"

DISPATCH_COMMENTS_PAGINATED=$'[{"id":650,"user":{"login":"kyle-sexton","id":153232337,"type":"User"},"updated_at":"2026-12-19T10:00:00Z","body":"lgtm"}]\n'"$DISPATCH_COMMENT_LANES"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENTS_PAGINATED" \
  run_case "workflow_dispatch passes when trusted verdict comment is on page 2 of paginated PR comments" 0 pull_request "$EMPTY_RUNS" \
  "workflow_dispatch Publish Pipeline Verdict passed"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_ARTIFACT_PR=999 CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch fails closed when run holds another PR review record" 1 pull_request "$EMPTY_RUNS" \
  "no .github/workflows/on-pull-request-review.yml run started"

DISPATCH_COMMENT_WRONG_SHA="$(make_verdict_comment 704 "$LANES_BOT_ACTOR" "2026-12-19T10:01:15Z" $'<!-- automation-review-pull-request -->\n<!-- automation-review-pull-request:v1 sha='"$BASE"$' outcome=pass code=pass code_findings=0 code_provenance=none security=pass security_findings=0 security_provenance=none -->')"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_WRONG_SHA" \
  run_case "workflow_dispatch fails closed when verdict comment records wrong head SHA" 1 pull_request "$EMPTY_RUNS" \
  "verdict comment on #42 does not match $HEAD"

DISPATCH_NON_MAIN="$(jq -c '.workflow_runs[0].head_branch = "feat/evil"' <<<"$DISPATCH_RUN")"
CASE_DISPATCH_RUNS="$DISPATCH_NON_MAIN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch on non-main branch fails closed" 1 pull_request "$EMPTY_RUNS" \
  "no .github/workflows/on-pull-request-review.yml run started"

DISPATCH_FORK_REPO="$(jq -c '.workflow_runs[0].head_repository.full_name = "evil/r"' <<<"$DISPATCH_RUN")"
CASE_DISPATCH_RUNS="$DISPATCH_FORK_REPO" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch from fork head_repository fails closed" 1 pull_request "$EMPTY_RUNS" \
  "no .github/workflows/on-pull-request-review.yml run started"

DISPATCH_SPOOF_REVIEW_WF="$(jq -c '.workflow_runs[0].referenced_workflows = [{"path":"melodic-software/ci-workflows/.github/workflows/verify-trigger.yml@main","ref":"refs/heads/main"},{"path":"evil/ci-workflows/.github/workflows/review-pull-request.yml@main","ref":"refs/heads/main"}]' <<<"$DISPATCH_RUN")"
CASE_DISPATCH_RUNS="$DISPATCH_SPOOF_REVIEW_WF" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch with spoofed review-pull-request referenced_workflows fails closed" 1 pull_request "$EMPTY_RUNS" \
  "no .github/workflows/on-pull-request-review.yml run started"

DISPATCH_NO_VERIFY_WF="$(jq -c '.workflow_runs[0].referenced_workflows = [{"path":"melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main","ref":"refs/heads/main"}]' <<<"$DISPATCH_RUN")"
CASE_DISPATCH_RUNS="$DISPATCH_NO_VERIFY_WF" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch without verify-trigger.yml@main referenced_workflows fails closed" 1 pull_request "$EMPTY_RUNS" \
  "no .github/workflows/on-pull-request-review.yml run started"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$FAILED_CHECKS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch fails closed when Publish Pipeline Verdict failed" 1 pull_request "$EMPTY_RUNS" \
  "did not execute a passing 'Review Pull Request / Publish Pipeline Verdict' job"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$EMPTY_CHECKS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch fails closed when Publish Pipeline Verdict is missing" 1 pull_request "$EMPTY_RUNS" \
  "did not execute a passing 'Review Pull Request / Publish Pipeline Verdict' job"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$FOREIGN_CHECKS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch fails closed when Publish Pipeline Verdict is from foreign app" 1 pull_request "$EMPTY_RUNS" \
  "did not execute a passing 'Review Pull Request / Publish Pipeline Verdict' job"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_FAIL" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch fails closed when Verify Trigger failed" 1 pull_request "$EMPTY_RUNS" \
  "did not execute a passing 'Verify Trigger / Verify Trigger' job"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$EMPTY_CHECKS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch fails closed when Verify Trigger is missing (e.g. tag ref)" 1 pull_request "$EMPTY_RUNS" \
  "did not execute a passing 'Verify Trigger / Verify Trigger' job"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_FOREIGN" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch fails closed when Verify Trigger is from foreign app" 1 pull_request "$EMPTY_RUNS" \
  "did not execute a passing 'Verify Trigger / Verify Trigger' job"

DISPATCH_BOT_RUN="$(jq -c --argjson bot "$DISPATCH_BOT_ACTOR" '.workflow_runs[0].actor = $bot | .workflow_runs[0].triggering_actor = $bot' <<<"$DISPATCH_RUN")"
CASE_DISPATCH_RUNS="$DISPATCH_BOT_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch fails closed when actor is a bot" 1 pull_request "$EMPTY_RUNS" \
  "untrusted actor"

DISPATCH_UNTRUSTED_HUMAN_RUN="$(jq -c --argjson u "$DISPATCH_UNTRUSTED_ACTOR" '.workflow_runs[0].actor = $u | .workflow_runs[0].triggering_actor = $u' <<<"$DISPATCH_RUN")"
CASE_STANDARDS="$TRUSTED_STANDARDS" CASE_DISPATCH_RUNS="$DISPATCH_UNTRUSTED_HUMAN_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch fails closed when actor is not in trusted-actors.json" 1 merge_group "$EMPTY_RUNS" \
  "untrusted actor"

DISPATCH_UNTRUSTED_RERUNNER="$(jq -c --argjson u "$DISPATCH_UNTRUSTED_ACTOR" '.workflow_runs[0].triggering_actor = $u' <<<"$DISPATCH_RUN")"
CASE_STANDARDS="$TRUSTED_STANDARDS" CASE_DISPATCH_RUNS="$DISPATCH_UNTRUSTED_RERUNNER" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch fails closed when triggering_actor is not in trusted-actors.json" 1 merge_group "$EMPTY_RUNS" \
  "untrusted actor"

DISPATCH_COMMENT_HUMAN="$(make_verdict_comment 705 "kyle-sexton|153232337|User" "2026-12-19T10:01:15Z" "$DISPATCH_COMMENT_BODY")"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_HUMAN" \
  run_case "workflow_dispatch fails closed on human-authored verdict comment" 1 pull_request "$EMPTY_RUNS" \
  "no trusted verdict comment on #42"

DISPATCH_COMMENT_OTHER_BOT="$(make_verdict_comment 706 "melodic-ai[bot]|288071998|Bot" "2026-12-19T10:01:15Z" "$DISPATCH_COMMENT_BODY")"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_OTHER_BOT" \
  run_case "workflow_dispatch fails closed on untrusted bot verdict comment" 1 pull_request "$EMPTY_RUNS" \
  "no trusted verdict comment on #42"

DISPATCH_COMMENT_SPOOF_LANES_ID="$(make_verdict_comment 707 "melodic-automation-lanes[bot]|999999|Bot" "2026-12-19T10:01:15Z" "$DISPATCH_COMMENT_BODY")"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_SPOOF_LANES_ID" \
  run_case "workflow_dispatch fails closed on spoofed melodic-automation-lanes[bot] user ID" 1 pull_request "$EMPTY_RUNS" \
  "no trusted verdict comment on #42"

DISPATCH_COMMENT_SPOOF_GHA_TYPE="$(make_verdict_comment 708 "github-actions[bot]|41898282|User" "2026-12-19T10:01:15Z" "$DISPATCH_COMMENT_BODY")"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_SPOOF_GHA_TYPE" \
  run_case "workflow_dispatch fails closed when verdict comment user type is not Bot" 1 pull_request "$EMPTY_RUNS" \
  "no trusted verdict comment on #42"

DISPATCH_COMMENT_STALE="$(make_verdict_comment 709 "$LANES_BOT_ACTOR" "2026-12-19T09:59:00Z" "$DISPATCH_COMMENT_BODY")"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_STALE" \
  run_case "workflow_dispatch fails closed when verdict comment predates Publish Pipeline Verdict" 1 pull_request "$EMPTY_RUNS" \
  "stale"

DISPATCH_COMMENT_TAMPERED_AFTER="$(make_verdict_comment 710 "$LANES_BOT_ACTOR" "2026-12-19T10:05:00Z" "$DISPATCH_COMMENT_BODY")"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_TAMPERED_AFTER" \
  run_case "workflow_dispatch fails closed when verdict comment was edited after Publish Pipeline Verdict" 1 pull_request "$EMPTY_RUNS" \
  "tampered"

DISPATCH_COMMENT_QUOTED="$(make_verdict_comment 711 "$LANES_BOT_ACTOR" "2026-12-19T10:01:15Z" $'> <!-- automation-review-pull-request -->\n<!-- automation-review-pull-request:v1 sha='"$HEAD"$' outcome=pass code=pass security=pass -->')"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_QUOTED" \
  run_case "workflow_dispatch fails closed on quoted verdict marker" 1 pull_request "$EMPTY_RUNS" \
  "no trusted verdict comment on #42"

DISPATCH_COMMENT_DUP_KEY="$(make_verdict_comment 712 "$LANES_BOT_ACTOR" "2026-12-19T10:01:15Z" $'<!-- automation-review-pull-request -->\n<!-- automation-review-pull-request:v1 sha='"$BASE"$' sha='"$HEAD"$' outcome=pass code=pass security=pass -->')"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_DUP_KEY" \
  run_case "workflow_dispatch fails closed on duplicate metadata keys in verdict comment" 1 pull_request "$EMPTY_RUNS" \
  "tampered"

DISPATCH_COMMENT_NO_META="$(make_verdict_comment 713 "$LANES_BOT_ACTOR" "2026-12-19T10:01:15Z" $'<!-- automation-review-pull-request -->\n### Pull Request Review Passed')"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_NO_META" \
  run_case "workflow_dispatch fails closed when verdict comment lacks v1 metadata line" 1 pull_request "$EMPTY_RUNS" \
  "tampered"

DISPATCH_COMMENT_HOLD="$(make_verdict_comment 714 "$LANES_BOT_ACTOR" "2026-12-19T10:01:15Z" $'<!-- automation-review-pull-request -->\n<!-- automation-review-pull-request:v1 sha='"$HEAD"$' outcome=hold code=pass code_provenance=none security=hold security_provenance=none -->')"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_HOLD" \
  run_case "workflow_dispatch fails closed when verdict comment outcome is hold" 1 pull_request "$EMPTY_RUNS" \
  "did not record a passing review"

DISPATCH_COMMENT_CODE_SKIP_NONE="$(make_verdict_comment 715 "$LANES_BOT_ACTOR" "2026-12-19T10:01:15Z" $'<!-- automation-review-pull-request -->\n<!-- automation-review-pull-request:v1 sha='"$HEAD"$' outcome=pass code=skip code_provenance=none security=pass security_provenance=none -->')"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_CODE_SKIP_NONE" \
  run_case "workflow_dispatch fails closed when code-review was skipped without degradation" 1 pull_request "$EMPTY_RUNS" \
  "did not record a passing review"

DISPATCH_COMMENT_SEC_FAIL="$(make_verdict_comment 716 "$LANES_BOT_ACTOR" "2026-12-19T10:01:15Z" $'<!-- automation-review-pull-request -->\n<!-- automation-review-pull-request:v1 sha='"$HEAD"$' outcome=pass code=pass code_provenance=none security=fail security_provenance=none -->')"
CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_SEC_FAIL" \
  run_case "workflow_dispatch fails closed when security-review verdict in comment is fail" 1 pull_request "$EMPTY_RUNS" \
  "did not record a passing review"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='[]' \
  run_case "workflow_dispatch fails closed when PR has no sticky verdict comment" 1 pull_request "$EMPTY_RUNS" \
  "no trusted verdict comment on #42"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_NO_TS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch fails closed when Publish Pipeline Verdict lacks timestamps" 1 pull_request "$EMPTY_RUNS" \
  "tampered"

OLDER_DISPATCH_RUN="$(jq -c '.workflow_runs[0].id = 5 | .workflow_runs[0].html_url = "https://github.com/o/r/actions/runs/5"' <<<"$DISPATCH_RUN")"
CASE_DISPATCH_RUNS="$OLDER_DISPATCH_RUN" CASE_CHECKS_BY_SUITE='{"501":'"$FAILED_CHECKS"',"600":'"$DISPATCH_VERDICT_PASS"'}' CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "older passing workflow_dispatch never overrides newer failed pull_request run" 1 pull_request "$FAILED_RUN" \
  "conclusion='failure'"

DISPATCH_PASS_THEN_FAIL="$(jq -c '.workflow_runs += [(.workflow_runs[0] | .id = 200 | .check_suite_id = 700 | .conclusion = "failure" | .html_url = "https://github.com/o/r/actions/runs/200")]' <<<"$DISPATCH_RUN")"
DISPATCH_ARTIFACTS_SAME_PR='{"200":{"artifacts":[{"name":"automation-otel-review-42-200-1","expired":false,"workflow_run":{"id":200}}]},"100":{"artifacts":[{"name":"automation-otel-review-42-100-1","expired":false,"workflow_run":{"id":100}}]}}'
CASE_DISPATCH_RUNS="$DISPATCH_PASS_THEN_FAIL" CASE_ARTIFACTS_BY_RUN="$DISPATCH_ARTIFACTS_SAME_PR" CASE_CHECKS_BY_SUITE='{"600":'"$DISPATCH_VERDICT_PASS"',"700":'"$FAILED_CHECKS"'}' CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "older passing workflow_dispatch never overrides newer failed workflow_dispatch for same PR" 1 pull_request "$EMPTY_RUNS" \
  "completed with conclusion 'failure'"

CASE_FAIL=dispatch_runs run_case "workflow_dispatch runs read failure fails closed" 1 pull_request "$EMPTY_RUNS" \
  "could not read On Pull Request Review workflow_dispatch runs"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_FAIL=verify_trigger CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch Verify Trigger check-run read failure fails closed" 1 pull_request "$EMPTY_RUNS" \
  "could not read Verify Trigger check run"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_FAIL=comments CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" \
  run_case "workflow_dispatch PR comments read failure fails closed" 1 pull_request "$EMPTY_RUNS" \
  "could not read PR #42 comments"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS='not json' \
  run_case "workflow_dispatch malformed PR comments JSON fails closed" 1 pull_request "$EMPTY_RUNS" \
  "could not parse PR #42 comments"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS=$'[]\n{"error":"bad"}' \
  run_case "workflow_dispatch non-array paginated PR comments page fails closed" 1 pull_request "$EMPTY_RUNS" \
  "could not parse PR #42 comments"

CASE_STANDARDS="$TRUSTED_STANDARDS" CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_WRONG_SHA" \
  run_case "workflow_dispatch fails closed in merge_group when verdict comment records wrong head SHA" 1 merge_group "$EMPTY_RUNS" \
  "verdict comment on #42 does not match $HEAD"

CASE_DISPATCH_RUNS="$DISPATCH_RUN" CASE_ARTIFACTS_BY_RUN='{}' CASE_FAIL_ARTIFACT_RUN=100 CASE_CHECKS="$DISPATCH_VERDICT_PASS" CASE_VERIFY_TRIGGER_CHECKS="$DISPATCH_VERIFY_PASS" CASE_COMMENTS="$DISPATCH_COMMENT_LANES" \
  run_case "workflow_dispatch artifact read failure fails closed" 1 pull_request "$EMPTY_RUNS" \
  "could not read the review record of workflow_dispatch run"

test_harness::report
