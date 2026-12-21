# shellcheck shell=bash
# shellcheck disable=SC2034 # shared fixture variables are read by sourcing verdict test suites

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'scripts/lib/ci-require-automation-verdict-test-lib.sh is sourced-only\n' >&2
  exit 2
fi

ROOT="${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
WORKFLOW="$ROOT/.github/workflows/pr-require-checks.yml"

# shellcheck source=test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"
# shellcheck source=ci-step.sh
. "$ROOT/scripts/lib/ci-step.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

NAME='Require review pull request verdict on this head'
step="$(ci_step::read "$WORKFLOW" "$NAME" "$TMP_ROOT/body.sh")" || ci_step::abort "$WORKFLOW" "$NAME"

mkdir -p "$TMP_ROOT/standards/components/dependabot-policy" "$TMP_ROOT/standards/components/trusted-actors"
TEST_OWNER_ACTOR_ID=153232337 # magic-id: allow test fixture trusted actor ID
TEST_BOT_ACTOR_ID=337595936   # magic-id: allow test fixture trusted actor ID
cat >"$TMP_ROOT/standards/components/trusted-actors/trusted-actors.json" <<EOF
{
  "version": 1,
  "actors": [
    { "id": ${TEST_OWNER_ACTOR_ID}, "login": "kyle-sexton", "kind": "human" },
    { "id": ${TEST_BOT_ACTOR_ID}, "login": "melodic-automation-lanes[bot]", "kind": "bot" }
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
    graphql)
      [[ "${STUB_FAIL:-}" != queue ]] || return 1
      if [[ -n "${STUB_QUEUE:-}" ]]; then
        printf '%s\n' "$STUB_QUEUE"
      else
        local q_pr="${PR_NUMBER:-42}"
        if [[ "${EVENT_NAME:-}" == merge_group && "${GITHUB_REF:-}" =~ /pr-([0-9]+)-[0-9a-f]{40}$ ]]; then
          q_pr="${BASH_REMATCH[1]}"
        fi
        jq -nc --argjson n "$q_pr" '{data:{repository:{mergeQueue:{entries:{totalCount:1,nodes:[{position:1,pullRequest:{number:$n}}]}}}}}'
      fi
      ;;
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
      local req_pr="${endpoint#*pulls/}"
      req_pr="${req_pr%%/*}"
      if [[ "${2:-}" == --jq && -n "${STUB_PULLS_BY_PR:-}" ]] && jq -e --arg p "$req_pr" 'has($p)' <<<"$STUB_PULLS_BY_PR" >/dev/null 2>&1; then
        jq -c --arg p "$req_pr" '.[$p]' <<<"$STUB_PULLS_BY_PR" | jq -rc "$3"
      elif [[ "${2:-}" == --jq ]]; then
        jq -c --arg sha "${STUB_PULL_SHA:-}" --arg repo "${STUB_PULL_REPO:-}" --arg author "${STUB_PULL_AUTHOR:-}" --argjson changed "${STUB_PULL_CHANGED:-1}" --arg base "${STUB_PULL_BASE#refs/heads/}" \
          '.head.sha = $sha | .head.repo.full_name = $repo | .user.login = $author | .changed_files = $changed | if $base == "" then del(.base.ref) else .base.ref = $base end' "$STUB_PULL" | jq -rc "$3"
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
        local req_sha=""
        if [[ "$endpoint" =~ head_sha=([0-9a-f]{40}) ]]; then
          req_sha="${BASH_REMATCH[1]}"
        fi
        if [[ -n "$req_sha" && -n "${STUB_RUNS_BY_SHA:-}" ]] && jq -e --arg s "$req_sha" 'has($s)' <<<"$STUB_RUNS_BY_SHA" >/dev/null 2>&1; then
          jq -c --arg s "$req_sha" '.[$s]' <<<"$STUB_RUNS_BY_SHA"
        else
          printf '%s\n' "$STUB_RUNS"
        fi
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
      local all_runs="$STUB_RUNS"$'\n'"$d_runs"
      if [[ -n "${STUB_RUNS_BY_SHA:-}" ]]; then
        all_runs+=$'\n'"$(jq -c '.[]' <<<"$STUB_RUNS_BY_SHA")"
      fi
      local art_pr="${STUB_ARTIFACT_PR:-}"
      if [[ -z "$art_pr" && -n "${STUB_RUN_PR_MAP:-}" ]]; then
        art_pr="$(jq -r --arg rid "$run_id" '.[$rid] // empty' <<<"$STUB_RUN_PR_MAP")"
      fi
      [[ -n "$art_pr" ]] || art_pr="$pr"
      jq -sc --argjson id "$run_id" --arg pr "$art_pr" '
        {artifacts: [first(.[] | .workflow_runs // [] | .[] | select(.id == $id and .run_attempt != null))
          | {name: "automation-otel-review-\($pr)-\($id)-\(.run_attempt)", expired: false, workflow_run: {id: $id}}]}
      ' <<<"$all_runs"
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
    if [[ -n "${STUB_RUN_PR_MAP:-}" ]]; then
      mapped="$(jq -r --arg r "$run" '.[$r] // empty' <<<"$STUB_RUN_PR_MAP")"
      [[ -z "$mapped" ]] || pr="$mapped"
    fi
    jq -nc --argjson run "$run" --arg pr "$pr" '{artifacts: [range(1; 6) as $a | {id: ($run * 10 + $a), name: "automation-otel-review-\($pr)-\($run)-\($a)", expired: false, workflow_run: {id: $run}}]}'
    ;;
  repos/*/actions/artifacts/*/zip)
    [[ "${STUB_FAIL:-}" != telemetry ]] || exit 1
    id="${1#*actions/artifacts/}"
    id="${id%%/*}"
    run=$((id / 10))
    attempt=$((id % 10))
    if [[ -n "${STUB_RUN_PR_MAP:-}" ]]; then
      mapped="$(jq -r --arg r "$run" '.[$r] // empty' <<<"$STUB_RUN_PR_MAP")"
      [[ -z "$mapped" ]] || pr="$mapped"
    fi
    dir="$(mktemp -d)"
    bases="${STUB_RECORDED_BASE-main}"
    by_run="$(jq -r --arg run "$run" '.[$run] // empty' <<<"${STUB_BASE_BY_RUN:-{\}}")"
    [[ -z "$by_run" ]] || bases="$by_run"
    repo_slug="${1#repos/}"
    repo_slug="${repo_slug%%/actions/*}"
    jq -c --arg run "$run" --argjson attempt "$attempt" --arg pr "$pr" --arg repo "$repo_slug" --arg bases "$bases" '
      if .eventType == "stage.completed" and .stage == "review" then
        .repository = $repo
        | (.runRef.id, .dispatchMetadata.runId) = $run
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

HEAD="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
BASE="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
REF="refs/heads/gh-readonly-queue/main/pr-42-$BASE"
GOOD_CHECKS='{"check_runs":[{"id":900,"name":"Review Pull Request / Publish Pipeline Verdict","app":{"slug":"github-actions"},"status":"completed","conclusion":"success"}]}'
FAILED_CHECKS="$(jq -c '.check_runs[0].conclusion = "failure"' "$CAPTURED_REVIEW_VERDICT_FILE")"
REF_WF='[{"path":"melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main","ref":"refs/heads/main"}]'
PRS='[{"number":42}]'

DEP_PR_AUTO='{"user":{"login":"dependabot[bot]","id":49699333},"title":"chore(deps): Bump mermaid from 12.4.0 to 12.4.1","body":"","head":{"ref":"dependabot/npm_and_yarn/mermaid-12.4.1"},"commits":1,"changed_files":1}'
DEP_COMMITS_AUTO='[{"sha":"'"$HEAD"'","author":{"id":49699333,"login":"dependabot[bot]"},"committer":{"id":19864447},"commit":{"message":"chore(deps): Bump mermaid from 12.4.0 to 12.4.1\n\nBumps [mermaid](https://example.invalid/mermaid) from 12.4.0 to 12.4.1.\n\n---\nupdated-dependencies:\n- dependency-name: mermaid\n  dependency-version: 12.4.1\n  update-type: version-update:semver-patch\n...","verification":{"verified":true,"reason":"valid"}}}]'
RELEASE_PR_VALID='{"user":{"login":"melodic-release[bot]","id":337859524},"head":{"ref":"release/plugins","sha":"'"$HEAD"'","repo":{"full_name":"o/r"}},"commits":1,"changed_files":3}'
RELEASE_COMMITS_VALID='[{"sha":"'"$HEAD"'","author":{"id":337859524,"login":"melodic-release[bot]"},"committer":{"id":19864447,"login":"web-flow"},"commit":{"verification":{"verified":true,"reason":"valid"}}}]'
RELEASE_FILES_VALID='[{"filename":".changes/user-interface/fix-a.md","status":"removed"},{"filename":"plugins/user-interface/.claude-plugin/plugin.json","status":"modified"},{"filename":"plugins/user-interface/CHANGELOG.md","status":"modified"}]'

GOOD_RUN='{"workflow_runs":[{"id":10,"check_suite_id":500,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"o/r"},"event":"pull_request","pull_requests":'"$PRS"',"referenced_workflows":'"$REF_WF"',"status":"completed","conclusion":"success","html_url":"https://github.com/o/r/actions/runs/10"}]}'
FAILED_RUN='{"workflow_runs":[{"id":11,"check_suite_id":501,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"o/r"},"event":"pull_request","pull_requests":'"$PRS"',"referenced_workflows":'"$REF_WF"',"status":"completed","conclusion":"failure","html_url":"https://github.com/o/r/actions/runs/11"}]}'
PENDING_RUN='{"workflow_runs":[{"id":14,"check_suite_id":504,"run_attempt":1,"path":".github/workflows/on-pull-request-review.yml","head_sha":"'"$HEAD"'","head_repository":{"full_name":"o/r"},"event":"pull_request","pull_requests":'"$PRS"',"referenced_workflows":'"$REF_WF"',"status":"in_progress","conclusion":null,"html_url":"https://github.com/o/r/actions/runs/14"}]}'
CAPTURED_RERUN_AS_REVIEW="$(jq -c '.workflow_runs[0] |= (.path = ".github/workflows/on-pull-request-review.yml" | .referenced_workflows = [{"path":"melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main","ref":"refs/heads/main"}])' "$CAPTURED_RERUN_FILE")"
CANCELLED_RUN="$(jq -c --arg sha "$HEAD" '.workflow_runs |= [.[0] | .head_sha = $sha | .head_repository.full_name = "o/r" | .conclusion = "cancelled" | .pull_requests = [{"number": 42}]]' <<<"$CAPTURED_RERUN_AS_REVIEW")"

run_case() {
  local label="$1" want_rc="$2" event="$3" runs_json="$4"
  local out rc
  : >"$TMP_ROOT/log"
  : >"$TMP_ROOT/sleep.log"
  rm -f "$TMP_ROOT/pr-files.json"
  if [[ ${CASE_LARGE_FILES:-} == true ]]; then
    local large_patch_bytes=$((2200 * 1000))
    if ! jq -c --argjson n "$large_patch_bytes" '.[0].patch = ("x" * $n) | .[:1], .[1:]' <<<"${CASE_FILES-[]}" >"$TMP_ROOT/pr-files.json" ||
      [[ $(wc -c <"$TMP_ROOT/pr-files.json") -lt $large_patch_bytes ]]; then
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
    STUB_FAIL="${CASE_FAIL:-}" STUB_RUNS="$runs_json" STUB_DISPATCH_RUNS="${CASE_DISPATCH_RUNS:-}" \
    STUB_CHECKS="${CASE_CHECKS-$GOOD_CHECKS}" STUB_VERIFY_TRIGGER_CHECKS="${CASE_VERIFY_TRIGGER_CHECKS:-}" \
    STUB_CHECKS_BY_SUITE="${CASE_CHECKS_BY_SUITE:-}" STUB_FAIL_SUITE="${CASE_FAIL_SUITE:-}" \
    STUB_ARTIFACTS="${CASE_ARTIFACTS:-}" STUB_ARTIFACTS_BY_RUN="${CASE_ARTIFACTS_BY_RUN:-}" \
    STUB_FAIL_ARTIFACT_RUN="${CASE_FAIL_ARTIFACT_RUN:-}" STUB_ARTIFACT_PR="${CASE_ARTIFACT_PR:-}" \
    STUB_COMMENTS="${CASE_COMMENTS:-[]}" LANES_APP_ID="${CASE_LANES_APP_ID:-}" \
    STUB_CTX_SUMMARY="${CASE_CTX_SUMMARY:-}" STUB_OTEL_TELEMETRY="${CASE_OTEL_TELEMETRY:-}" \
    STUB_OTEL_ROLLUP="${CASE_OTEL_ROLLUP:-}" STUB_FAIL_DOWNLOAD="${CASE_FAIL_DOWNLOAD:-}" \
    STUB_QUEUE="${CASE_QUEUE:-}" STUB_PULLS_BY_PR="${CASE_PULLS_BY_PR:-}" \
    STUB_RUNS_BY_SHA="${CASE_RUNS_BY_SHA:-}" STUB_RUN_PR_MAP="${CASE_RUN_PR_MAP:-}" \
    bash -e "$TMP_ROOT/body.sh" 2>&1)" && rc=0 || rc=$?
  if [[ "$rc" -ne "$want_rc" ]]; then
    fail "$label: expected rc=$want_rc got rc=$rc out='$out'"
  elif [[ -n "${5:-}" && "$out" != *"$5"* ]]; then
    fail "$label: output lacks '$5': '$out'"
  else
    ok "$label"
  fi
}
