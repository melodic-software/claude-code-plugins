#!/usr/bin/env bash
set -eo pipefail

: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}"
: "${RUNNER_TEMP:?RUNNER_TEMP is required}"
# shellcheck source=/dev/null
declare -F gh_read >/dev/null || . "$RUNNER_TEMP/gh-read.sh"
lib_verdict="${BASH_SOURCE[0]%/*}/../.github/scripts/pr-pipeline/lib-verdict.sh"
if [[ ! -f "$lib_verdict" ]]; then
  echo "::error::$lib_verdict is not in this run's checkout, which predates CI Status's base check; start a new CI Status run (push, or close and reopen the pull request) instead of re-running this one."
  exit 1
fi
# shellcheck source=../.github/scripts/pr-pipeline/lib-verdict.sh
. "$lib_verdict"
EVENT_NAME="${EVENT_NAME:-}"
GITHUB_REF="${GITHUB_REF:-}"
PR_NUMBER="${PR_NUMBER:-}"
PR_HEAD_SHA="${PR_HEAD_SHA:-}"
PR_HEAD_REPO="${PR_HEAD_REPO:-}"
PR_AUTHOR="${PR_AUTHOR:-}"
PR_CHANGED_FILES="${PR_CHANGED_FILES:-}"
EVENT_BASE_REF="${EVENT_BASE_REF:-}"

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
    and (
      if (.head.ref // "") == "release/dependabot-fragments" then
        all($files[];
          (.status == "added")
          and ((.filename // "") | test("^\\.changes/[^/]+/dependabot-[0-9]+-[0-9a-f]{8}\\.md$"))
        )
      else
        all($files[];
          ((.status == "modified") and (
            ((.filename // "") | test("^plugins/[^/]+/\\.claude-plugin/plugin\\.json$"))
            or ((.filename // "") | test("^(?:plugins|docs/contracts|docs/conventions)/[^/]+/CHANGELOG\\.md$"))
            or ((.filename // "") == ".claude-plugin/marketplace.json")
          ))
          or ((.status == "removed") and ((.filename // "") | test("^\\.changes/[^/]+/[^/]+\\.md$")))
        )
      end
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
<<<<<<< HEAD
expected_base=""
require_review_base() {
  local run_json="$1" run_url="$2" run_id run_attempt event_base telemetry recorded problem="" remedy
  remedy="If #$pr has no 'do-not-merge' hold, start a review of the current base on this head by closing and reopening #$pr or by adding and then removing that label; a held pull request is reviewed once its hold is lifted under the hold rules. Then re-run CI Status. Re-running that review repeats the base it already reviewed, and a dispatched review does not count here."
  event_base="${EVENT_BASE_REF#refs/heads/}"
  if [[ "$EVENT_NAME" == merge_group ]]; then
    expected_base="$event_base"
  else
    expected_base=$(gh_read "repos/$GITHUB_REPOSITORY/pulls/$pr" --jq '.base.ref // ""') || expected_base=""
  fi
  run_id=$(jq -r '.id // ""' <<<"$run_json")
  run_attempt=$(jq -r '.run_attempt // 1' <<<"$run_json")
  if [[ -z "$expected_base" ]]; then
    problem="could not be checked against #$pr's base branch, which this run could not read"
    remedy="Re-run CI Status."
  elif [[ "$event_base" != "$expected_base" ]]; then
    problem="could not be checked: this CI Status run is for base branch '$event_base', and #$pr's base branch is now '$expected_base'"
    remedy="Re-run the newest CI Status run of #$pr."
  fi
  if [[ -z "$problem" ]]; then
    telemetry=$(verdict_telemetry "$GITHUB_REPOSITORY" "$run_id" "$run_attempt" "$pr")
    if [[ -z "$telemetry" ]]; then
      problem="has no readable telemetry naming the base branch it reviewed"
      remedy="Re-run CI Status. If the telemetry stays unreadable: $remedy"
    else
      recorded=$(verdict_recorded_base "$telemetry" "$run_id" "$run_attempt" "$pr")
      case "$recorded" in
        "$expected_base") return 0 ;;
        "") problem="does not record the base branch it reviewed" ;;
        "~several") problem="records more than one base branch" ;;
        *) problem="reviewed #$pr against '$recorded', and its base branch is now '$expected_base'" ;;
      esac
    fi
  fi
  echo "::error::$head_sha: On Pull Request Review run ($run_url) $problem; refusing merge. $remedy"
  exit 1
}
runs_query="repos/$GITHUB_REPOSITORY/actions/workflows/on-pull-request-review.yml/runs?head_sha=$head_sha&per_page=20"
||||||| e9603169f4f
runs_query="repos/$GITHUB_REPOSITORY/actions/workflows/on-pull-request-review.yml/runs?head_sha=$head_sha&per_page=20"
=======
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
    if length == 0 or any(.[]; type != "object" or (.artifacts | type) != "array") then "unreadable"
    else [.[] | .artifacts[] | select((.workflow_run.id // 0) == $run_id) | .name // ""] as $names
    | if any($names[]; startswith("automation-otel-review-") and endswith($suffix) and . != $name) then "other"
      elif any($names[]; . == $name) then "this"
      else "missing" end end
  ' <<<"$artifacts" 2>/dev/null || echo unreadable
}
runs_query="repos/$GITHUB_REPOSITORY/actions/workflows/on-pull-request-review.yml/runs?head_sha=$head_sha&per_page=100"
read_suite_verdict() {
  local suite="$1" run_url="$2" suite_checks
  suite_checks=$(gh_read "repos/$GITHUB_REPOSITORY/check-suites/$suite/check-runs?check_name=Review%20Pull%20Request%20%2F%20Publish%20Pipeline%20Verdict&per_page=20") || {
    echo "::error::$head_sha: could not read Publish Pipeline Verdict check run for suite $suite ($run_url); re-run this run."
    exit 1
  }
  suite_verdict=$(jq -c '[.check_runs // [] | .[] | select(.app.slug == "github-actions" and .name == "Review Pull Request / Publish Pipeline Verdict")] | sort_by(.id) | last // empty' <<<"$suite_checks")
}
>>>>>>> origin/main
max_attempts=1
if [[ "$EVENT_NAME" == pull_request && "$ai_review_exempt" != true ]]; then
  max_attempts=3
fi
attempt=0
while [[ "$attempt" -lt "$max_attempts" ]]; do
  attempt=$((attempt + 1))
  runs=$(gh_read "$runs_query") || {
    echo "::error::could not read On Pull Request Review workflow runs for $head_sha; re-run this run."
    exit 1
  }
  matched=$(jq -c --arg sha "$head_sha" --arg repo "$GITHUB_REPOSITORY" --argjson pr "$pr" '
    [.workflow_runs // [] | .[] | select(
      .path == ".github/workflows/on-pull-request-review.yml"
      and .head_sha == $sha
      and .head_repository.full_name == $repo
      and (.event == "pull_request" or .event == "pull_request_target")
      and (((.pull_requests // []) | length == 0) or any(.pull_requests // [] | .[]; .number == $pr))
      and any(.referenced_workflows // [] | .[]; .path == "melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main" and .ref == "refs/heads/main")
    )]' <<<"$runs")
  latest=$(jq -c --argjson exempt "$ai_review_exempt" '
    sort_by(.id)
    | map(select(.conclusion != "skipped")) as $reviews
    | (if $exempt then $reviews | map(select(.status == "completed")) | last else null end)
      // ($reviews | last) // last // empty' <<<"$matched")
  if [[ -n "$latest" ]]; then
    status=$(jq -r '.status // ""' <<<"$latest")
    conclusion=$(jq -r '.conclusion // ""' <<<"$latest")
    suite_id=$(jq -r '.check_suite_id // ""' <<<"$latest")
    url=$(jq -r '.html_url // ""' <<<"$latest")
    review_run="$latest"
    latest_url="$url"
    if [[ "$status" == completed && ("$conclusion" == success || "$conclusion" == failure || "$conclusion" == cancelled) ]]; then
      if [[ ! $suite_id =~ ^[0-9]+$ ]]; then
        if [[ "$conclusion" == cancelled ]]; then
          echo "::error::$head_sha: .github/workflows/on-pull-request-review.yml completed with conclusion '$conclusion' ($url); refusing merge."
        else
          echo "::error::$head_sha: On Pull Request Review run ($url) has no valid check_suite_id; refusing merge."
        fi
        exit 1
      fi
      read_suite_verdict "$suite_id" "$url"
      verdict="$suite_verdict"
      older_refusal=""
      if [[ "$conclusion" == cancelled ]]; then
        if [[ -n "$verdict" ]]; then
          echo "::error::$head_sha: .github/workflows/on-pull-request-review.yml completed with conclusion '$conclusion' ($latest_url); refusing merge."
          exit 1
        fi
        older_refusal=".github/workflows/on-pull-request-review.yml completed with conclusion '$conclusion' ($latest_url)"
      fi
      if [[ -z "$verdict" && ("$conclusion" == success || "$conclusion" == cancelled) ]]; then
        latest_id=$(jq -r '.id' <<<"$latest")
        while IFS= read -r older; do
          older_status=$(jq -r '.status // ""' <<<"$older")
          older_conclusion=$(jq -r '.conclusion // ""' <<<"$older")
          older_suite_id=$(jq -r '.check_suite_id // ""' <<<"$older")
          older_url=$(jq -r '.html_url // ""' <<<"$older")
          if [[ "$older_status" == completed && "$older_conclusion" == cancelled ]]; then
            [[ -n "$older_refusal" ]] || older_refusal=".github/workflows/on-pull-request-review.yml completed with conclusion '$older_conclusion' ($older_url)"
            if [[ ! $older_suite_id =~ ^[0-9]+$ ]]; then
              url="$older_url"
              break
            fi
            read_suite_verdict "$older_suite_id" "$older_url"
            if [[ -n "$suite_verdict" ]]; then
              url="$older_url"
              break
            fi
            continue
          fi
          if [[ "$older_status" == completed && "$older_conclusion" != success && "$older_conclusion" != failure ]]; then
            [[ -n "$older_refusal" ]] || older_refusal=".github/workflows/on-pull-request-review.yml completed with conclusion '$older_conclusion' ($older_url)"
          elif [[ "$older_status" == completed && ! $older_suite_id =~ ^[0-9]+$ ]]; then
            [[ -n "$older_refusal" ]] || older_refusal="On Pull Request Review run ($older_url) has no valid check_suite_id"
          fi
          if [[ "$older_status" != completed || ("$older_conclusion" != success && "$older_conclusion" != failure) || ! $older_suite_id =~ ^[0-9]+$ ]]; then
            url="$older_url"
            break
          fi
          read_suite_verdict "$older_suite_id" "$older_url"
          older_verdict="$suite_verdict"
          if [[ -n "$older_verdict" || "$older_conclusion" != success ]]; then
            verdict="$older_verdict"
            url="$older_url"
            review_run="$older"
            [[ -n "$older_verdict" || -n "$older_refusal" ]] || older_refusal=".github/workflows/on-pull-request-review.yml completed with conclusion '$older_conclusion' ($older_url)"
            break
          fi
        done < <(jq -c --argjson id "$latest_id" '[.[] | select(.conclusion != "skipped" and .id < $id)] | sort_by(.id) | reverse | .[]' <<<"$matched")
      fi
      verdict_status=$(jq -r '.status // ""' <<<"$verdict")
      verdict_conclusion=$(jq -r '.conclusion // ""' <<<"$verdict")
      if [[ "$verdict_status" == completed && "$verdict_conclusion" == success ]]; then
        review_pr=$(check_review_pr "$(jq -r '.id // ""' <<<"$review_run")" "$(jq -r '.run_attempt // ""' <<<"$review_run")")
        if [[ "$review_pr" == other ]]; then
          echo "::error::$head_sha: On Pull Request Review run ($url) holds the review record of another pull request; refusing merge until a review of #$pr alone passes."
          exit 1
        elif [[ "$review_pr" == missing && "$ai_review_exempt" == true ]]; then
          echo "$head_sha: #$pr is verified $exempt_label; accepting On Pull Request Review run ($url) without a review record."
          exit 0
        elif [[ "$review_pr" == missing ]]; then
          echo "::error::$head_sha: On Pull Request Review run ($url) left no review record; re-run its Publish Pipeline Verdict job. If its record has aged out, a new review run replaces it."
          exit 1
        elif [[ "$review_pr" != this ]]; then
          echo "::error::$head_sha: could not read the review record of On Pull Request Review run ($url); re-run this run."
          exit 1
        fi
        require_review_base "$review_run" "$url"
        echo "$head_sha: .github/workflows/on-pull-request-review.yml Publish Pipeline Verdict passed ($url) for base branch '$expected_base'."
        exit 0
      fi
      if [[ "$conclusion" == cancelled && -z "$verdict" ]]; then
        echo "::error::$head_sha: .github/workflows/on-pull-request-review.yml completed with conclusion '$conclusion' ($latest_url); refusing merge."
        exit 1
      fi
      if [[ "$ai_review_exempt" == true && "$conclusion" == success && -z "$verdict" ]]; then
        if [[ -n "$older_refusal" ]]; then
          echo "::error::$head_sha: $older_refusal; refusing merge."
          exit 1
        fi
        echo "$head_sha: #$pr is verified $exempt_label; accepting .github/workflows/on-pull-request-review.yml run without Publish Pipeline Verdict ($latest_url)."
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
