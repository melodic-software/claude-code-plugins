#!/usr/bin/env bash
set -eo pipefail

: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}"
: "${RUNNER_TEMP:?RUNNER_TEMP is required}"
# shellcheck source=/dev/null
declare -F gh_read >/dev/null || . "$RUNNER_TEMP/gh-read.sh"
EVENT_NAME="${EVENT_NAME:-}"
GITHUB_REF="${GITHUB_REF:-}"
PR_NUMBER="${PR_NUMBER:-}"
PR_HEAD_SHA="${PR_HEAD_SHA:-}"
PR_HEAD_REPO="${PR_HEAD_REPO:-}"
PR_AUTHOR="${PR_AUTHOR:-}"
PR_CHANGED_FILES="${PR_CHANGED_FILES:-}"

if [[ "$EVENT_NAME" == merge_group ]]; then
  pr=$(sed -nE 's#^(refs/heads/)?gh-readonly-queue/.+/pr-([0-9]+)-[0-9a-f]{40}$#\2#p' <<<"$GITHUB_REF")
  if [[ -z "$pr" ]]; then
    echo "::error::cannot read a pull request number from the merge-group ref '$GITHUB_REF' to verify Factory PR Pipeline."
    exit 1
  fi
  pr_meta=$(gh_read "repos/$GITHUB_REPOSITORY/pulls/$pr" --jq '{sha: (.head.sha // ""), repo: (.head.repo.full_name // ""), author: (.user.login // ""), changed_files: (.changed_files // -1)}') || {
    echo "::error::could not read #$pr head metadata to verify Factory PR Pipeline; re-run this run."
    exit 1
  }
  head_sha=$(jq -r '.sha // ""' <<<"$pr_meta")
  head_repo=$(jq -r '.repo // ""' <<<"$pr_meta")
  pr_author=$(jq -r '.author // ""' <<<"$pr_meta")
  changed_files=$(jq -r '.changed_files // -1' <<<"$pr_meta")
else
  pr="$PR_NUMBER"
  head_sha="$PR_HEAD_SHA"
  head_repo="$PR_HEAD_REPO"
  pr_author="$PR_AUTHOR"
  changed_files="$PR_CHANGED_FILES"
fi
if [[ ! $pr =~ ^[0-9]+$ ]]; then
  echo "::error::pull request number '$pr' is not numeric; refusing fail-closed."
  exit 1
fi
if [[ "$head_repo" != "$GITHUB_REPOSITORY" ]]; then
  echo "::error::head repository '$head_repo' does not match '$GITHUB_REPOSITORY' (fork PR); refusing merge without trusted Factory PR Pipeline verdict."
  exit 1
fi
if [[ ! $head_sha =~ ^[0-9a-f]{40}$ ]]; then
  echo "::error::head SHA '$head_sha' is not a 40-hex commit SHA; refusing fail-closed."
  exit 1
fi
dependabot_auto=false
if [[ "$pr_author" == "dependabot[bot]" ]]; then
  if [[ ! $changed_files =~ ^[0-9]+$ || "$changed_files" -eq 0 ]]; then
    echo "::error::#$pr by dependabot[bot] has invalid changed_files count '$changed_files'; refusing fail-closed."
    exit 1
  fi
  if [[ -s "$RUNNER_TEMP/pr-files.json" ]]; then
    pr_files_json=$(<"$RUNNER_TEMP/pr-files.json")
  else
    pr_files_json=$(gh_read "repos/$GITHUB_REPOSITORY/pulls/$pr/files?per_page=100" --paginate) || {
      echo "::error::could not read files of Dependabot PR #$pr; refusing fail-closed."
      exit 1
    }
  fi
  all_files=$(jq -sc 'if all(.[]; type == "array") then add // [] else error("non-array page") end' <<<"$pr_files_json") || {
    echo "::error::could not parse paginated files of Dependabot PR #$pr; refusing fail-closed."
    exit 1
  }
  seen_files=$(jq -r 'length' <<<"$all_files") || {
    echo "::error::could not count files of Dependabot PR #$pr; refusing fail-closed."
    exit 1
  }
  if [[ "$seen_files" -ne "$changed_files" ]]; then
    echo "::error::#$pr by dependabot[bot] returned $seen_files file(s) vs changed_files=$changed_files (truncated); refusing fail-closed."
    exit 1
  fi
  classifier="${BASE_DIR:-}/.github/scripts/factory-pr-pipeline/dependabot-policy.mjs"
  policy_file="${STANDARDS_DIR:-}/components/dependabot-policy/policy.json"
  if [[ -s "$classifier" && -s "$policy_file" ]]; then
    pr_detail=$(gh_read "repos/$GITHUB_REPOSITORY/pulls/$pr") || {
      echo "::error::could not read Dependabot PR #$pr details; refusing fail-closed."
      exit 1
    }
    commits_pages=$(gh_read "repos/$GITHUB_REPOSITORY/pulls/$pr/commits?per_page=100" --paginate) || {
      echo "::error::could not read commits of Dependabot PR #$pr; refusing fail-closed."
      exit 1
    }
    all_commits=$(jq -sc 'if all(.[]; type == "array") then add // [] else error("non-array page") end' <<<"$commits_pages") || {
      echo "::error::could not parse commits of Dependabot PR #$pr; refusing fail-closed."
      exit 1
    }
    tier_json=$(jq -cn --arg repo "$GITHUB_REPOSITORY" --arg sha "$head_sha" --arg policy "$policy_file" --arg cfg "${BASE_DIR:-}/.factory.json" \
      --argjson pr "$pr_detail" --argjson commits "$all_commits" --argjson files "$all_files" \
      '{repository:$repo,pr:{authorLogin:($pr.user.login // ""),authorId:($pr.user.id // null),title:($pr.title // ""),body:($pr.body // ""),headSha:$sha,headRef:($pr.head.ref // "")},commits:$commits,commitsTruncated:(($commits|length)!=($pr.commits // -1)),files:$files,filesTruncated:false,policyFile:$policy,factoryConfigFile:$cfg}' |
      node "$classifier") || {
      echo "::error::#$pr by dependabot[bot] failed policy tier evaluation; refusing fail-closed."
      exit 1
    }
    tier=$(jq -r '.tier // "review"' <<<"$tier_json")
    tier_reasons=$(jq -r '(.reasons // []) | join(", ")' <<<"$tier_json")
    if [[ "$tier" == auto ]]; then
      dependabot_auto=true
      echo "#$pr by dependabot[bot] verified auto-tier ($seen_files file(s) checked); AI review is not required."
    else
      echo "#$pr by dependabot[bot] classified review-tier (${tier_reasons:-policy}); requiring Factory PR Pipeline verdict."
    fi
  else
    echo "#$pr by dependabot[bot] has no local policy checkout; requiring Factory PR Pipeline verdict."
  fi
fi
runs_query="repos/$GITHUB_REPOSITORY/actions/workflows/factory-pr-pipeline.yml/runs?head_sha=$head_sha&per_page=20"
max_attempts=1
if [[ "$EVENT_NAME" == pull_request && "$dependabot_auto" != true ]]; then
  max_attempts=3
fi
attempt=0
while [[ "$attempt" -lt "$max_attempts" ]]; do
  attempt=$((attempt + 1))
  runs=$(gh_read "$runs_query") || {
    echo "::error::could not read Factory PR Pipeline workflow runs for $head_sha; re-run this run."
    exit 1
  }
  matched=$(jq -c --arg sha "$head_sha" --arg repo "$GITHUB_REPOSITORY" --argjson pr "$pr" '
    [.workflow_runs // [] | .[] | select(
      .path == ".github/workflows/factory-pr-pipeline.yml"
      and .head_sha == $sha
      and .head_repository.full_name == $repo
      and (.event == "pull_request" or .event == "pull_request_target")
      and (((.pull_requests // []) | length == 0) or any(.pull_requests // [] | .[]; .number == $pr))
      and any(.referenced_workflows // [] | .[]; .path == "melodic-software/ci-workflows/.github/workflows/factory-pr-pipeline.yml@main" and .ref == "refs/heads/main")
    )]' <<<"$runs")
  latest=$(jq -c '([.[] | select(.conclusion != "skipped")] | sort_by(.id) | last) // (sort_by(.id) | last) // empty' <<<"$matched")
  if [[ -n "$latest" ]]; then
    status=$(jq -r '.status // ""' <<<"$latest")
    conclusion=$(jq -r '.conclusion // ""' <<<"$latest")
    suite_id=$(jq -r '.check_suite_id // ""' <<<"$latest")
    url=$(jq -r '.html_url // ""' <<<"$latest")
    if [[ "$status" == completed && ("$conclusion" == success || "$conclusion" == failure) ]]; then
      if [[ ! $suite_id =~ ^[0-9]+$ ]]; then
        echo "::error::$head_sha: Factory PR Pipeline run ($url) has no valid check_suite_id; refusing merge."
        exit 1
      fi
      checks=$(gh_read "repos/$GITHUB_REPOSITORY/check-suites/$suite_id/check-runs?check_name=PR%20Pipeline%20%2F%20Publish%20Pipeline%20Verdict&per_page=20") || {
        echo "::error::$head_sha: could not read Publish Pipeline Verdict check run for suite $suite_id ($url); re-run this run."
        exit 1
      }
      verdict=$(jq -c '[.check_runs // [] | .[] | select(.app.slug == "github-actions")] | sort_by(.id) | last // empty' <<<"$checks")
      verdict_status=$(jq -r '.status // ""' <<<"$verdict")
      verdict_conclusion=$(jq -r '.conclusion // ""' <<<"$verdict")
      if [[ "$verdict_status" == completed && "$verdict_conclusion" == success ]]; then
        echo "$head_sha: .github/workflows/factory-pr-pipeline.yml Publish Pipeline Verdict passed ($url)."
        exit 0
      fi
      echo "::error::$head_sha: Factory PR Pipeline run ($url) did not execute a passing 'PR Pipeline / Publish Pipeline Verdict' job (status='${verdict_status:-missing}', conclusion='${verdict_conclusion:-missing}'); refusing merge."
      exit 1
    fi
    if [[ "$status" == completed && "$conclusion" == skipped && "$dependabot_auto" == true ]]; then
      echo "$head_sha: #$pr is verified Dependabot auto-tier; accepting skipped .github/workflows/factory-pr-pipeline.yml run ($url)."
      exit 0
    fi
    if [[ "$status" == completed ]]; then
      echo "::error::$head_sha: .github/workflows/factory-pr-pipeline.yml completed with conclusion '$conclusion' ($url); refusing merge."
      exit 1
    fi
    if [[ "$dependabot_auto" == true ]]; then
      echo "$head_sha: #$pr is verified Dependabot auto-tier; not blocking on in-progress .github/workflows/factory-pr-pipeline.yml ($url)."
      exit 0
    fi
    echo "::error::$head_sha: .github/workflows/factory-pr-pipeline.yml is $status ($url) and did not complete with success yet; Factory PR Pipeline Merge re-runs CI Status only when that run concludes 'success', lists this pull request and passes its verdict checks, so if CI Status is still red after the run completes, re-run CI Status on this head."
    exit 1
  elif [[ "$dependabot_auto" == true ]]; then
    echo "$head_sha: #$pr is verified Dependabot auto-tier; exempt from Factory PR Pipeline AI review."
    exit 0
  elif [[ "$EVENT_NAME" == pull_request && "$attempt" -ge "$max_attempts" ]]; then
    echo "::error::$head_sha: no .github/workflows/factory-pr-pipeline.yml run started on this head that matches the trusted path, event, head repository, pull request and ci-workflows pin after $max_attempts reads 5s apart (a run not registered yet, a disabled workflow, or an untrusted run); refusing merge."
    exit 1
  elif [[ "$EVENT_NAME" != pull_request ]]; then
    echo "::error::$head_sha: .github/workflows/factory-pr-pipeline.yml did not complete with success; refusing merge."
    exit 1
  else
    echo "Attempt $attempt/$max_attempts: waiting 5s for .github/workflows/factory-pr-pipeline.yml run registration on $head_sha."
    sleep 5
  fi
done
echo "::error::$head_sha: .github/workflows/factory-pr-pipeline.yml did not complete with success; refusing merge."
exit 1
