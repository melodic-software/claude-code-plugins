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
    echo "::error::cannot read a pull request number from the merge-group ref '$GITHUB_REF' to verify Review Pull Request."
    exit 1
  fi
  pr_meta=$(gh_read "repos/$GITHUB_REPOSITORY/pulls/$pr" --jq '{sha: (.head.sha // ""), repo: (.head.repo.full_name // ""), author: (.user.login // ""), changed_files: (.changed_files // -1)}') || {
    echo "::error::could not read #$pr head metadata to verify Review Pull Request; re-run this run."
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
  echo "::error::head repository '$head_repo' does not match '$GITHUB_REPOSITORY' (fork PR); refusing merge without trusted Review Pull Request verdict."
  exit 1
fi
if [[ ! $head_sha =~ ^[0-9a-f]{40}$ ]]; then
  echo "::error::head SHA '$head_sha' is not a 40-hex commit SHA; refusing fail-closed."
  exit 1
fi
MELODIC_RELEASE_BOT_ID="337859524" # magic-id: allow melodic-release[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
WEB_FLOW_BOT_ID="19864447"         # magic-id: allow GitHub platform web-flow committer user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
ai_review_exempt=false
exempt_label=""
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
  classifier="${BASE_DIR:-}/.github/scripts/pr-pipeline/dependabot-policy.mjs"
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
    cfg_path="${BASE_DIR:-}/automation.json"
    tier_json=$(printf '%s\n' "$pr_detail" "$all_commits" "$all_files" | jq -cs \
      --arg repo "$GITHUB_REPOSITORY" --arg sha "$head_sha" --arg policy "$policy_file" --arg cfg "$cfg_path" \
      'if length != 3 then error("expected PR, commits and files") else . end |
      .[0] as $pr | .[1] as $commits | .[2] as $files |
      {repository:$repo,pr:{authorLogin:($pr.user.login // ""),authorId:($pr.user.id // null),title:($pr.title // ""),body:($pr.body // ""),headSha:$sha,headRef:($pr.head.ref // "")},commits:$commits,commitsTruncated:(($commits|length)!=($pr.commits // -1)),files:$files,filesTruncated:false,policyFile:$policy,automationConfigFile:$cfg}' |
      node "$classifier") || {
      echo "::error::#$pr by dependabot[bot] failed policy tier evaluation; refusing fail-closed."
      exit 1
    }
    tier=$(jq -r '.tier // "review"' <<<"$tier_json")
    tier_reasons=$(jq -r '(.reasons // []) | join(", ")' <<<"$tier_json")
    if [[ "$tier" == auto ]]; then
      ai_review_exempt=true
      exempt_label="Dependabot auto-tier"
      echo "#$pr by dependabot[bot] verified auto-tier ($seen_files file(s) checked); AI review is not required."
    else
      echo "#$pr by dependabot[bot] classified review-tier (${tier_reasons:-policy}); requiring Review Pull Request verdict."
    fi
  else
    echo "#$pr by dependabot[bot] has no local policy checkout; requiring Review Pull Request verdict."
  fi
elif [[ "$pr_author" == "melodic-release[bot]" ]]; then
  if [[ ! $changed_files =~ ^[0-9]+$ || "$changed_files" -eq 0 ]]; then
    echo "::error::#$pr by melodic-release[bot] has invalid changed_files count '$changed_files'; refusing fail-closed."
    exit 1
  fi
  if [[ -s "$RUNNER_TEMP/pr-files.json" ]]; then
    pr_files_json=$(<"$RUNNER_TEMP/pr-files.json")
  else
    pr_files_json=$(gh_read "repos/$GITHUB_REPOSITORY/pulls/$pr/files?per_page=100" --paginate) || {
      echo "::error::could not read files of melodic-release[bot] PR #$pr; refusing fail-closed."
      exit 1
    }
  fi
  all_files=$(jq -sc 'if all(.[]; type == "array") then add // [] else error("non-array page") end' <<<"$pr_files_json") || {
    echo "::error::could not parse paginated files of melodic-release[bot] PR #$pr; refusing fail-closed."
    exit 1
  }
  seen_files=$(jq -r 'length' <<<"$all_files") || {
    echo "::error::could not count files of melodic-release[bot] PR #$pr; refusing fail-closed."
    exit 1
  }
  if [[ "$seen_files" -ne "$changed_files" ]]; then
    echo "::error::#$pr by melodic-release[bot] returned $seen_files file(s) vs changed_files=$changed_files (truncated); refusing fail-closed."
    exit 1
  fi
  pr_detail=$(gh_read "repos/$GITHUB_REPOSITORY/pulls/$pr") || {
    echo "::error::could not read melodic-release[bot] PR #$pr details; refusing fail-closed."
    exit 1
  }
  commits_pages=$(gh_read "repos/$GITHUB_REPOSITORY/pulls/$pr/commits?per_page=100" --paginate) || {
    echo "::error::could not read commits of melodic-release[bot] PR #$pr; refusing fail-closed."
    exit 1
  }
  all_commits=$(jq -sc 'if all(.[]; type == "array") then add // [] else error("non-array page") end' <<<"$commits_pages") || {
    echo "::error::could not parse paginated commits of melodic-release[bot] PR #$pr; refusing fail-closed."
    exit 1
  }
  # Linux limits each argument to 32 pages (https://man7.org/linux/man-pages/man2/execve.2.html).
  release_verified=$(printf '%s\n' "$pr_detail" "$all_commits" "$all_files" | jq -rs \
    --arg repo "$GITHUB_REPOSITORY" \
    --arg sha "$head_sha" \
    --argjson bot_id "$MELODIC_RELEASE_BOT_ID" \
    --argjson web_flow_id "$WEB_FLOW_BOT_ID" \
    --argjson changed_files "$changed_files" \
    '
    if length != 3 then error("expected PR, commits and files") else . end |
    .[1] as $commits | .[2] as $files | .[0] |
    (.user.login // "") == "melodic-release[bot]"
    and (.user.id // 0) == $bot_id
    and ((.head.ref // "") | startswith("release/"))
    and (.head.sha // "") == $sha
    and (.head.repo.full_name // "") == $repo
    and (.commits // -1) > 0
    and (($commits | length) == (.commits // -1))
    and (($commits | last | .sha // "") == $sha)
    and all($commits[];
      (.author.id // 0) == $bot_id
      and (.author.login // "") == "melodic-release[bot]"
      and ((.committer.id // 0) == $bot_id or (.committer.id // 0) == $web_flow_id)
      and (.commit.verification.verified // false) == true
      and (.commit.verification.reason // "") == "valid"
    )
    and ((.changed_files // -1) == $changed_files)
    and (($files | length) == $changed_files)
    and all($files[];
      ((.status == "modified") and (
        ((.filename // "") | test("^plugins/[^/]+/\\.claude-plugin/plugin\\.json$"))
        or ((.filename // "") | test("^(?:plugins|docs/contracts|docs/conventions)/[^/]+/CHANGELOG\\.md$"))
        or ((.filename // "") == ".claude-plugin/marketplace.json")
      ))
      or ((.status == "removed") and ((.filename // "") | test("^\\.changes/[^/]+/[^/]+\\.md$")))
    )
  ') || {
    echo "::error::could not verify melodic-release[bot] PR #$pr provenance and files; refusing fail-closed."
    exit 1
  }
  if [[ "$release_verified" == true ]]; then
    ai_review_exempt=true
    exempt_label="melodic-release[bot] release PR"
    echo "#$pr by melodic-release[bot] verified release branch ($seen_files file(s) and commit provenance checked); AI review is not required."
  else
    echo "#$pr by melodic-release[bot] failed verified release-branch provenance or file allowlist check; requiring Review Pull Request verdict."
  fi
fi
# A review counts only when its run was created after the base branch last changed.
check_review_base() {
  local created="$1" timeline
  timeline=$(gh_read "repos/$GITHUB_REPOSITORY/issues/$pr/timeline?per_page=100" --paginate) || {
    echo unreadable
    return 0
  }
  jq -rs --arg created "$created" '
    if all(.[]; length == 0) then error("no events") else . end
    | [.[][] | select(.event == "base_ref_changed" or .event == "automatic_base_change_succeeded") | .created_at | fromdateiso8601] as $changes
    | $changes == [] or ($created | fromdateiso8601) > ($changes | max)
    | if . then "current" else "earlier" end
  ' <<<"$timeline" 2>/dev/null || echo unreadable
}
# A review counts only when its run left the review record named for this pull request.
check_review_pr() {
  local run_id="$1" run_attempt="$2" artifacts
  [[ "$run_id" =~ ^[1-9][0-9]*$ && "$run_attempt" =~ ^[1-9][0-9]*$ ]] || {
    echo unreadable
    return 0
  }
  artifacts=$(gh_read "repos/$GITHUB_REPOSITORY/actions/runs/$run_id/artifacts?per_page=100" --paginate) || {
    echo unreadable
    return 0
  }
  jq -rs --arg name "automation-otel-review-$pr-$run_id-$run_attempt" --arg suffix "-$run_id-$run_attempt" --argjson run_id "$run_id" '
    [.[] | .artifacts // [] | .[] | select((.workflow_run.id // 0) == $run_id) | .name // ""] as $names
    | if any($names[]; . == $name) then "this"
      elif any($names[]; startswith("automation-otel-review-") and endswith($suffix)) then "other"
      else "missing" end
  ' <<<"$artifacts" 2>/dev/null || echo unreadable
}
runs_query="repos/$GITHUB_REPOSITORY/actions/workflows/on-pull-request-review.yml/runs?head_sha=$head_sha&per_page=100"
max_attempts=3
attempt=0
while [[ "$attempt" -lt "$max_attempts" ]]; do
  attempt=$((attempt + 1))
  runs=$(gh_read "$runs_query" --paginate) || {
    echo "::error::could not read On Pull Request Review workflow runs for $head_sha; re-run this run."
    exit 1
  }
  matched=$(jq -cs --arg sha "$head_sha" --arg repo "$GITHUB_REPOSITORY" --argjson pr "$pr" '
    [.[] | .workflow_runs // [] | .[] | select(
      .path == ".github/workflows/on-pull-request-review.yml"
      and .head_sha == $sha
      and .head_repository.full_name == $repo
      and (.event == "pull_request" or .event == "pull_request_target")
      and (((.pull_requests // []) | length == 0) or any(.pull_requests // [] | .[]; .number == $pr))
      and any(.referenced_workflows // [] | .[]; .path == "melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main" and .ref == "refs/heads/main")
    )]' <<<"$runs")
  # An exempt pull request doesn't wait for a running review, but its newest finished one still counts.
  latest=$(jq -c --argjson exempt "$ai_review_exempt" '
    sort_by(.id)
    | map(select(.conclusion != "skipped")) as $reviews
    | (if $exempt then $reviews | map(select(.status == "completed")) | last else null end)
      // ($reviews | last) // last // empty
  ' <<<"$matched")
  if [[ -n "$latest" ]]; then
    status=$(jq -r '.status // ""' <<<"$latest")
    conclusion=$(jq -r '.conclusion // ""' <<<"$latest")
    suite_id=$(jq -r '.check_suite_id // ""' <<<"$latest")
    url=$(jq -r '.html_url // ""' <<<"$latest")
    if [[ "$status" == completed && ("$conclusion" == success || "$conclusion" == failure) ]]; then
      if [[ ! $suite_id =~ ^[0-9]+$ ]]; then
        echo "::error::$head_sha: On Pull Request Review run ($url) has no valid check_suite_id; refusing merge."
        exit 1
      fi
      checks=$(gh_read "repos/$GITHUB_REPOSITORY/check-suites/$suite_id/check-runs?check_name=Review%20Pull%20Request%20%2F%20Publish%20Pipeline%20Verdict&per_page=20") || {
        echo "::error::$head_sha: could not read Publish Pipeline Verdict check run for suite $suite_id ($url); re-run this run."
        exit 1
      }
      verdict=$(jq -c '[.check_runs // [] | .[] | select(.app.slug == "github-actions" and .name == "Review Pull Request / Publish Pipeline Verdict")] | sort_by(.id) | last // empty' <<<"$checks")
      verdict_status=$(jq -r '.status // ""' <<<"$verdict")
      verdict_conclusion=$(jq -r '.conclusion // ""' <<<"$verdict")
      if [[ "$verdict_status" == completed && "$verdict_conclusion" == success ]]; then
        review_pr=$(check_review_pr "$(jq -r '.id // ""' <<<"$latest")" "$(jq -r '.run_attempt // ""' <<<"$latest")")
        if [[ "$review_pr" == other ]]; then
          echo "::error::$head_sha: On Pull Request Review run ($url) did not review #$pr; refusing merge until a review of #$pr passes."
          exit 1
        elif [[ "$review_pr" == missing ]]; then
          echo "::error::$head_sha: On Pull Request Review run ($url) left no review record; re-run that run."
          exit 1
        elif [[ "$review_pr" != this ]]; then
          echo "::error::$head_sha: could not read the review record of On Pull Request Review run ($url); re-run this run."
          exit 1
        fi
        review_base=$(check_review_base "$(jq -r '.created_at // ""' <<<"$latest")")
        if [[ "$review_base" == earlier && "$attempt" -lt "$max_attempts" ]]; then
          echo "Attempt $attempt/$max_attempts: waiting 5s for a review of #$pr's current base branch on $head_sha."
          sleep 5
          continue
        elif [[ "$review_base" == earlier ]]; then
          echo "::error::$head_sha: On Pull Request Review run ($url) started before #$pr's base branch last changed; refusing merge until a review of the current base branch passes."
          exit 1
        elif [[ "$review_base" != current ]]; then
          echo "::error::$head_sha: could not read when #$pr's base branch last changed, or when On Pull Request Review run ($url) started; re-run this run."
          exit 1
        fi
        echo "$head_sha: .github/workflows/on-pull-request-review.yml Publish Pipeline Verdict passed ($url)."
        exit 0
      fi
      echo "::error::$head_sha: On Pull Request Review run ($url) did not execute a passing 'Review Pull Request / Publish Pipeline Verdict' job (status='${verdict_status:-missing}', conclusion='${verdict_conclusion:-missing}'); refusing merge."
      exit 1
    fi
    if [[ "$status" == completed && "$conclusion" == skipped && "$ai_review_exempt" == true ]]; then
      echo "$head_sha: #$pr is verified $exempt_label; accepting skipped .github/workflows/on-pull-request-review.yml run ($url)."
      exit 0
    fi
    if [[ "$status" == completed ]]; then
      echo "::error::$head_sha: .github/workflows/on-pull-request-review.yml completed with conclusion '$conclusion' ($url); refusing merge."
      exit 1
    fi
    if [[ "$ai_review_exempt" == true ]]; then
      echo "$head_sha: #$pr is verified $exempt_label; not blocking on in-progress .github/workflows/on-pull-request-review.yml ($url)."
      exit 0
    fi
    if [[ "$attempt" -lt "$max_attempts" ]] && jq -e 'any(.[]; .status == "completed" and .conclusion != "skipped")' <<<"$matched" >/dev/null; then
      echo "Attempt $attempt/$max_attempts: waiting 5s for the $status On Pull Request Review run ($url) to start a review or end as skipped."
      sleep 5
      continue
    fi
    echo "::error::$head_sha: .github/workflows/on-pull-request-review.yml is $status ($url) and did not complete with success yet; On Pull Request Merge re-runs CI Status only when that run concludes 'success', lists this pull request and passes its verdict checks, so if CI Status is still red after the run completes, re-run CI Status on this head."
    exit 1
  elif [[ "$ai_review_exempt" == true ]]; then
    echo "$head_sha: #$pr is verified $exempt_label; exempt from On Pull Request Review AI review."
    exit 0
  elif [[ "$EVENT_NAME" == pull_request && "$attempt" -ge "$max_attempts" ]]; then
    echo "::error::$head_sha: no .github/workflows/on-pull-request-review.yml run started on this head that matches the trusted path, event, head repository, pull request and ci-workflows pin after $max_attempts reads 5s apart (a run not registered yet, a disabled workflow, or an untrusted run); refusing merge."
    exit 1
  elif [[ "$EVENT_NAME" != pull_request ]]; then
    echo "::error::$head_sha: .github/workflows/on-pull-request-review.yml did not complete with success; refusing merge."
    exit 1
  else
    echo "Attempt $attempt/$max_attempts: waiting 5s for .github/workflows/on-pull-request-review.yml run registration on $head_sha."
    sleep 5
  fi
done
echo "::error::$head_sha: .github/workflows/on-pull-request-review.yml did not complete with success; refusing merge."
exit 1
