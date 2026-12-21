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

MELODIC_RELEASE_BOT_ID="337859524"        # magic-id: allow melodic-release[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
MELODIC_STANDARDS_SYNC_BOT_ID="300666570" # magic-id: allow melodic-standards-sync[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
WEB_FLOW_BOT_ID="19864447"                # magic-id: allow GitHub platform web-flow committer user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
MELODIC_LANES_BOT_ID="337595936"          # magic-id: allow melodic-automation-lanes[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
lanes_app_id="${LANES_APP_ID:-$MELODIC_LANES_BOT_ID}"
[[ "$lanes_app_id" =~ ^[1-9][0-9]*$ ]] || lanes_app_id=0

verify_single_pr() {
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
  ai_review_exempt=false
  exempt_label=""
  if [[ "$pr_author" == "dependabot[bot]" ]]; then
    if [[ ! $changed_files =~ ^[0-9]+$ || "$changed_files" -eq 0 ]]; then
      echo "::error::#$pr by dependabot[bot] has invalid changed_files count '$changed_files'; refusing fail-closed."
      exit 1
    fi
    if [[ ("$EVENT_NAME" != merge_group || "$pr" == "${own_pr:-$pr}") && -s "$RUNNER_TEMP/pr-files.json" ]]; then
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
    if [[ ("$EVENT_NAME" != merge_group || "$pr" == "${own_pr:-$pr}") && -s "$RUNNER_TEMP/pr-files.json" ]]; then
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
  elif [[ "$pr_author" == "melodic-standards-sync[bot]" ]]; then
    if [[ ! $changed_files =~ ^[0-9]+$ || "$changed_files" -eq 0 ]]; then
      echo "::error::#$pr by melodic-standards-sync[bot] has invalid changed_files count '$changed_files'; refusing fail-closed."
      exit 1
    fi
    files_pages=$(gh_read "repos/$GITHUB_REPOSITORY/pulls/$pr/files?per_page=100" --paginate) || {
      echo "::error::could not read files of melodic-standards-sync[bot] PR #$pr; refusing fail-closed."
      exit 1
    }
    all_files=$(jq -sc 'if all(.[]; type == "array") then add // [] else error("non-array page") end' <<<"$files_pages") || {
      echo "::error::could not parse paginated files of melodic-standards-sync[bot] PR #$pr; refusing fail-closed."
      exit 1
    }
    seen_files=$(jq -r 'length' <<<"$all_files") || {
      echo "::error::could not count files of melodic-standards-sync[bot] PR #$pr; refusing fail-closed."
      exit 1
    }
    if [[ "$seen_files" -ne "$changed_files" ]]; then
      echo "::error::#$pr by melodic-standards-sync[bot] returned $seen_files file(s) vs changed_files=$changed_files (truncated); refusing fail-closed."
      exit 1
    fi
    pr_detail=$(gh_read "repos/$GITHUB_REPOSITORY/pulls/$pr") || {
      echo "::error::could not read melodic-standards-sync[bot] PR #$pr details; refusing fail-closed."
      exit 1
    }
    commits_pages=$(gh_read "repos/$GITHUB_REPOSITORY/pulls/$pr/commits?per_page=100" --paginate) || {
      echo "::error::could not read commits of melodic-standards-sync[bot] PR #$pr; refusing fail-closed."
      exit 1
    }
    all_commits=$(jq -sc 'if all(.[]; type == "array") then add // [] else error("non-array page") end' <<<"$commits_pages") || {
      echo "::error::could not parse paginated commits of melodic-standards-sync[bot] PR #$pr; refusing fail-closed."
      exit 1
    }
    sync_verified=$(printf '%s\n' "$pr_detail" "$all_commits" "$all_files" | jq -rs \
      --arg repo "$GITHUB_REPOSITORY" \
      --arg sha "$head_sha" \
      --argjson bot_id "$MELODIC_STANDARDS_SYNC_BOT_ID" \
      --argjson web_flow_id "$WEB_FLOW_BOT_ID" \
      --argjson changed_files "$changed_files" \
      '
    if length != 3 then error("expected PR, commits and files") else . end |
    .[1] as $commits | .[2] as $files | .[0] |
    (.user.login // "") == "melodic-standards-sync[bot]"
    and (.user.id // 0) == $bot_id
    and (.head.ref // "") == "chore/standards-sync"
    and (.head.sha // "") == $sha
    and (.head.repo.full_name // "") == $repo
    and (.commits // -1) > 0
    and (($commits | length) == (.commits // -1))
    and (($commits | last | .sha // "") == $sha)
    and all($commits[];
      (.author.id // 0) == $bot_id
      and (.author.login // "") == "melodic-standards-sync[bot]"
      and ((.committer.id // 0) == $bot_id or (.committer.id // 0) == $web_flow_id)
      and (.commit.verification.verified // false) == true
      and (.commit.verification.reason // "") == "valid"
    )
    and ((.changed_files // -1) == $changed_files)
    and (($files | length) == $changed_files)
    and all($files[];
      ((.filename // "") | test("^(\\.github/workflows/actions\\.lock|\\.github/workflows/maintenance-scan-codeql\\.yml|\\.github/workflows/pr-automerge-dependabot(?:-hosted)?\\.yml|\\.github/standards/.+|docs/(?:adr|contracts|conventions)/.+|\\.(?:editorconfig|gitattributes|node-version|shellcheckrc|golangci\\.yml|markdownlint-cli2\\.jsonc)|ruff\\.toml)$"))
    )
  ') || {
      echo "::error::could not verify melodic-standards-sync[bot] PR #$pr provenance and files; refusing fail-closed."
      exit 1
    }
    if [[ "$sync_verified" == true ]]; then
      ai_review_exempt=true
      exempt_label="melodic-standards-sync[bot] sync PR"
      echo "#$pr by melodic-standards-sync[bot] verified chore/standards-sync branch, commit provenance, and allowlisted files ($seen_files file(s) checked); AI review is not required."
    else
      echo "#$pr by melodic-standards-sync[bot] failed verified chore/standards-sync provenance or file allowlist check; requiring Review Pull Request verdict."
    fi
  fi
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
        recorded=$(verdict_recorded_base "$telemetry" "$run_id" "$run_attempt" "$pr" "$GITHUB_REPOSITORY")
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
  dispatch_runs_query="repos/$GITHUB_REPOSITORY/actions/workflows/on-pull-request-review.yml/runs?event=workflow_dispatch&branch=main&per_page=100"
  read_suite_verdict() {
    local suite="$1" run_url="$2" suite_checks
    suite_checks=$(gh_read "repos/$GITHUB_REPOSITORY/check-suites/$suite/check-runs?check_name=Review%20Pull%20Request%20%2F%20Publish%20Pipeline%20Verdict&per_page=20") || {
      echo "::error::$head_sha: could not read Publish Pipeline Verdict check run for suite $suite ($run_url); re-run this run."
      exit 1
    }
    suite_verdict=$(jq -c '[.check_runs // [] | .[] | select(.app.slug == "github-actions" and .name == "Review Pull Request / Publish Pipeline Verdict")] | sort_by(.id) | last // empty' <<<"$suite_checks")
  }
  read_suite_verify_trigger() {
    local suite="$1" run_url="$2" suite_checks
    suite_checks=$(gh_read "repos/$GITHUB_REPOSITORY/check-suites/$suite/check-runs?check_name=Verify%20Trigger%20%2F%20Verify%20Trigger&per_page=20") || {
      echo "::error::$head_sha: could not read Verify Trigger check run for suite $suite ($run_url); re-run this run."
      exit 1
    }
    suite_verify_trigger=$(jq -c '[.check_runs // [] | .[] | select(.app.slug == "github-actions" and .name == "Verify Trigger / Verify Trigger")] | sort_by(.id) | last // empty' <<<"$suite_checks")
  }
  if ! declare -F download_run_artifact >/dev/null; then
    download_run_artifact() {
      local run_id="$1" artifact_name="$2" dest_dir="$3"
      gh run download "$run_id" -R "$GITHUB_REPOSITORY" -n "$artifact_name" -D "$dest_dir" >/dev/null 2>&1
    }
  fi
  inspect_dispatch_artifacts() {
    local run_id="$1" run_attempt="$2" artifacts
    [[ "$run_id" =~ ^[1-9][0-9]*$ && "$run_attempt" =~ ^[1-9][0-9]*$ ]] || {
      printf 'unreadable\tmissing\tmissing\tincomplete\n'
      return 0
    }
    artifacts=$(gh_read "repos/$GITHUB_REPOSITORY/actions/runs/$run_id/artifacts?per_page=100" --paginate) || {
      printf 'unreadable\tmissing\tmissing\tincomplete\n'
      return 0
    }
    jq -rs \
      --arg otel_name "automation-otel-review-$pr-$run_id-$run_attempt" \
      --arg otel_suffix "-$run_id-$run_attempt" \
      --arg ctx_name "automation-pr-context-$pr-$run_attempt" \
      --arg ctx_suffix "-$run_attempt" \
      --argjson run_id "$run_id" '
    if length == 0 or any(.[]; type != "object" or (.artifacts | type) != "array") then
      "unreadable\tmissing\tmissing\tincomplete"
    else
      [.[] | .artifacts[] | select((.workflow_run.id // 0) == $run_id)] as $arts
      | ($arts | map(.name // "")) as $names
      | (if any($names[]; startswith("automation-otel-review-") and endswith($otel_suffix) and . != $otel_name) then "other"
         elif any($names[]; . == $otel_name) then "this"
         elif any($names[]; startswith("automation-pr-context-") and endswith($ctx_suffix) and . != $ctx_name) then "other"
         elif any($names[]; . == $ctx_name) then "this"
         else "missing" end) as $review_pr
      | (if any($arts[]; (.name // "") == $otel_name and .expired == false) then "fresh"
         elif any($arts[]; (.name // "") == $otel_name) then "expired"
         else "missing" end) as $otel_state
      | (if any($names[]; startswith("automation-pr-context-") and endswith($ctx_suffix) and . != $ctx_name) then "other"
         elif any($arts[]; (.name // "") == $ctx_name and .expired == false) then "fresh"
         elif any($arts[]; (.name // "") == $ctx_name) then "expired"
         else "missing" end) as $ctx_state
      | (if any($names[]; startswith("automation-otel-code-review-")) and any($names[]; startswith("automation-otel-security-review-")) then "both"
         else "incomplete" end) as $lanes_state
      | "\($review_pr)\t\($otel_state)\t\($ctx_state)\t\($lanes_state)"
    end
  ' <<<"$artifacts" 2>/dev/null || printf 'unreadable\tmissing\tmissing\tincomplete\n'
  }
  verify_dispatch_artifacts() {
    local run_id="$1" run_attempt="$2" tmp_dir ctx_status otel_ok rc
    tmp_dir=$(mktemp -d) || {
      echo download_error
      return 0
    }
    set +e
    download_run_artifact "$run_id" "automation-pr-context-$pr-$run_attempt" "$tmp_dir/ctx"
    rc=$?
    set -e
    if [[ "$rc" -ne 0 ]]; then
      rm -rf "$tmp_dir"
      echo ctx_download_error
      return 0
    fi
    if [[ ! -s "$tmp_dir/ctx/partition-summary.json" ]]; then
      rm -rf "$tmp_dir"
      echo ctx_malformed
      return 0
    fi
    ctx_status=$(jq -r --argjson pr "$pr" --arg sha "$head_sha" '
    if type != "object" then "ctx_malformed"
    elif (.pr_number // null) != $pr then "ctx_wrong_pr"
    elif (.head_sha // "") != $sha then "ctx_wrong_sha"
    else "ok" end
  ' "$tmp_dir/ctx/partition-summary.json" 2>/dev/null || echo ctx_malformed)
    if [[ "$ctx_status" != ok ]]; then
      rm -rf "$tmp_dir"
      echo "$ctx_status"
      return 0
    fi
    set +e
    download_run_artifact "$run_id" "automation-otel-review-$pr-$run_id-$run_attempt" "$tmp_dir/otel"
    rc=$?
    set -e
    if [[ "$rc" -ne 0 ]]; then
      rm -rf "$tmp_dir"
      echo otel_download_error
      return 0
    fi
    if [[ ! -s "$tmp_dir/otel/telemetry.jsonl" ]]; then
      rm -rf "$tmp_dir"
      echo otel_not_pass
      return 0
    fi
    otel_ok=$(jq -rs --arg run_id "$run_id" --arg attempt "$run_attempt" --arg pr "$pr" --arg repo "$GITHUB_REPOSITORY" '
    (any(.[];
      .schemaVersion == 1
      and .eventType == "stage.completed"
      and .stage == "review"
      and .status == "completed"
      and (.repository // "") == $repo
      and (.workItemRef == null or ((.workItemRef.id // "") | tostring) == $pr)
      and ((.runRef.id // "") | tostring) == $run_id
      and ((.runRef.attempt // "") | tostring) == $attempt
      and .dispatchMetadata.capability == "pull-request-review"
      and .dispatchMetadata.outcome == "success"
      and .dispatchMetadata.entityKind == "pr"
      and ((.dispatchMetadata.entityId // "") | tostring) == $pr
      and ((.dispatchMetadata.runId // "") | tostring) == $run_id
      and ((.dispatchMetadata.runAttempt // "") | tostring) == $attempt)
    and any(.[];
      (.resourceSpans[0].scopeSpans[0].spans[0].attributes // []) as $attrs
      | (($attrs[] | select(.key == "automation.stage") | .value.stringValue) == "review")
      and (($attrs[] | select(.key == "automation.capability") | .value.stringValue) == "pull-request-review")
      and (($attrs[] | select(.key == "automation.status") | .value.stringValue) == "pass")
      and (($attrs[] | select(.key == "cicd.pipeline.run.id") | .value.stringValue) == $run_id)
      and ([$attrs[] | select(.key == "automation.entity.kind") | .value.stringValue] as $ekinds
        | ($ekinds | length) == 0 or (($ekinds | length) == 1 and $ekinds[0] == "pr"))
      and ([$attrs[] | select(.key == "automation.entity.id") | .value.stringValue] as $eids
        | ($eids | length) == 0 or (($eids | length) == 1 and $eids[0] == $pr))
      and ((.resourceSpans[0].scopeSpans[0].spans[0].status.code // 0) == 1)))
    | tostring
  ' "$tmp_dir/otel/telemetry.jsonl" 2>/dev/null || echo false)
    if [[ "$otel_ok" == true && -s "$tmp_dir/otel/rollup.jsonl" ]]; then
      otel_ok=$(jq -rs --argjson exempt "$ai_review_exempt" '
      any(.[];
        type == "object"
        and ((.runsTotal // 0) | type) == "number"
        and ($exempt or (.runsTotal >= 2))
        and (.passCount // -1) == (.runsTotal // 0)
        and (.failCount // -1) == 0
        and (.skipCount // -1) == 0
        and (.holdCount // -1) == 0)
      | tostring
    ' "$tmp_dir/otel/rollup.jsonl" 2>/dev/null || echo false)
    fi
    rm -rf "$tmp_dir"
    if [[ "$otel_ok" == true ]]; then
      echo valid
    else
      echo otel_not_pass
    fi
  }
  check_dispatch_verdict_comment() {
    local started_at="$1" completed_at="$2" comments
    comments=$(gh_read "repos/$GITHUB_REPOSITORY/issues/$pr/comments?per_page=100" --paginate) || {
      echo read_error
      return 0
    }
    jq -rs \
      --arg sha "$head_sha" \
      --arg started_at "$started_at" \
      --arg completed_at "$completed_at" \
      --argjson lanes_app_id "$lanes_app_id" \
      --argjson exempt "$ai_review_exempt" '
    def iso: test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$");
    if length == 0 or any(.[]; type != "array") then "unreadable"
    else
      [.[] | .[] | select(
        type == "object"
        and (.user.type // "") == "Bot"
        and (.user.login // "") == "melodic-automation-lanes[bot]"
        and (.user.id // 0) == $lanes_app_id
        and $lanes_app_id > 0
        and (((.body // "") | split("\n") | .[0] // "" | sub("\r$"; "")) == "<!-- automation-review-pull-request -->")
      )] | sort_by(.id // 0) | last // null
      | if . == null then "missing"
        else
          ((.body // "") | split("\n") | map(sub("\r$"; ""))) as $lines
          | ($lines[1] // "" | capture("^<!-- automation-review-pull-request:v1 (?<raw>[^\r\n]+) -->$") // null) as $m
          | if $m == null then "tampered"
            else
              ($m.raw | [splits("[ \t]+")] | map(select(length > 0))) as $tokens
              | if ($tokens | length) == 0 or any($tokens[]; test("^[A-Za-z0-9_-]+=[^[:space:]<>]+$") | not) then "tampered"
                else
                  ($tokens | map(split("=") | {key: .[0], value: (.[1:] | join("="))})) as $pairs
                  | if (($pairs | map(.key) | length) != ($pairs | map(.key) | unique | length)) then "tampered"
                    else
                      ($pairs | from_entries) as $meta
                      | if ($meta.sha // "") != $sha then "wrong_sha"
                        elif ($meta.outcome // "") != "pass" then "not_pass"
                        elif ((
                          $exempt
                          or ($meta.code // "") == "pass"
                          or (($meta.code // "") == "skip" and (($meta.code_provenance // "") == "automation-off-deterministic" or ($meta.code_provenance // "") == "degraded-deterministic"))
                        ) and (
                          $exempt
                          or ($meta.security // "") == "pass"
                          or (($meta.security // "") == "skip" and (($meta.security_provenance // "") == "automation-off-deterministic" or ($meta.security_provenance // "") == "degraded-deterministic"))
                        )) | not then "not_pass"
                        elif (($started_at | iso) and ($completed_at | iso) and ((.updated_at // "") | iso)) | not then "tampered"
                        else
                          ($started_at | fromdateiso8601) as $start
                          | ($completed_at | fromdateiso8601) as $end
                          | (.updated_at | fromdateiso8601) as $updated
                          | if $end < $start then "tampered"
                            elif $updated < ($start - 5) then "stale"
                            elif $updated > ($end + 5) then "tampered"
                            else "valid" end
                        end
                    end
                end
            end
        end
    end
  ' <<<"$comments" 2>/dev/null || echo unreadable
  }
  try_workflow_dispatch_verdict() {
    local min_id="${1:-0}" trusted_file trusted_humans="" d_runs d_candidates d_run
    local d_id d_attempt d_status d_conclusion d_suite_id d_url d_review_pr d_otel_state d_ctx_state d_lanes_state d_actor_ok
    local d_vt_status d_vt_conclusion d_v_status d_v_conclusion d_v_started d_v_completed
    local artifact_status comment_status dispatch_refusal=""
    [[ "$min_id" =~ ^[0-9]+$ ]] || min_id=0
    trusted_file="${STANDARDS_DIR:-}/components/trusted-actors/trusted-actors.json"
    d_runs=$(gh_read "$dispatch_runs_query" --paginate) || {
      echo "::error::$head_sha: could not read On Pull Request Review workflow_dispatch runs for $head_sha; re-run this run."
      exit 1
    }
    d_candidates=$(jq -sc --arg repo "$GITHUB_REPOSITORY" --argjson min_id "$min_id" '
    if length == 0 or any(.[]; type != "object" or (.workflow_runs | type) != "array") then error("invalid workflow_runs")
    else
      [.[] | .workflow_runs[] | select(
        .path == ".github/workflows/on-pull-request-review.yml"
        and .event == "workflow_dispatch"
        and .head_branch == "main"
        and .head_repository.full_name == $repo
        and ((.id | type) == "number")
        and (.id > $min_id)
        and any(.referenced_workflows // [] | .[]; .path == "melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main" and .ref == "refs/heads/main")
        and any(.referenced_workflows // [] | .[]; .path == "melodic-software/ci-workflows/.github/workflows/verify-trigger.yml@main" and .ref == "refs/heads/main")
      )] | sort_by(.id) | reverse | .[]
    end
  ' <<<"$d_runs") || {
      echo "::error::$head_sha: could not parse On Pull Request Review workflow_dispatch runs for $head_sha; re-run this run."
      exit 1
    }
    while IFS= read -r d_run; do
      [[ -n "$d_run" ]] || continue
      d_id=$(jq -r '.id // ""' <<<"$d_run")
      d_attempt=$(jq -r '.run_attempt // ""' <<<"$d_run")
      d_status=$(jq -r '.status // ""' <<<"$d_run")
      d_conclusion=$(jq -r '.conclusion // ""' <<<"$d_run")
      d_suite_id=$(jq -r '.check_suite_id // ""' <<<"$d_run")
      d_url=$(jq -r '.html_url // ""' <<<"$d_run")
      IFS=$'\t' read -r d_review_pr d_otel_state d_ctx_state d_lanes_state < <(inspect_dispatch_artifacts "$d_id" "$d_attempt")
      if [[ "$d_review_pr" == other || "$d_review_pr" == missing ]]; then
        continue
      elif [[ "$d_review_pr" != this ]]; then
        echo "::error::$head_sha: could not read the review record of workflow_dispatch run ($d_url); re-run this run."
        exit 1
      fi
      if [[ "$d_ctx_state" == other ]]; then
        dispatch_refusal="workflow_dispatch run ($d_url) holds the context record of another pull request"
        break
      fi
      if [[ "$d_status" != completed ]]; then
        dispatch_refusal="workflow_dispatch run ($d_url) is ${d_status:-not completed}"
        break
      fi
      if [[ "$d_conclusion" != success ]]; then
        dispatch_refusal="workflow_dispatch run ($d_url) completed with conclusion '${d_conclusion:-unknown}'"
        break
      fi
      if [[ ! $d_suite_id =~ ^[0-9]+$ ]]; then
        dispatch_refusal="workflow_dispatch run ($d_url) has no valid check_suite_id"
        break
      fi
      if [[ -z "${STANDARDS_DIR:-}" || ! -s "$trusted_file" ]]; then
        dispatch_refusal="trusted-actors.json is unavailable to verify workflow_dispatch actor"
        break
      fi
      trusted_humans=$(jq -ec '[.actors[] | select(.kind == "human" and (.id | type) == "number") | .id] | select(length > 0)' "$trusted_file" 2>/dev/null) || {
        echo "::error::$head_sha: could not read trusted-actors.json to verify workflow_dispatch actor; re-run this run."
        exit 1
      }
      d_actor_ok=$(jq -r --argjson humans "$trusted_humans" '
      (.actor.type // "") == "User"
      and ((.actor.id | type) == "number") and .actor.id > 0
      and (.triggering_actor.type // "") == "User"
      and ((.triggering_actor.id | type) == "number") and .triggering_actor.id > 0
      and (.actor.id as $a | any($humans[]; . == $a))
      and (.triggering_actor.id as $t | any($humans[]; . == $t))
    ' <<<"$d_run" 2>/dev/null || echo false)
      if [[ "$d_actor_ok" != true ]]; then
        dispatch_refusal="workflow_dispatch run ($d_url) was triggered by an untrusted actor"
        break
      fi
      read_suite_verify_trigger "$d_suite_id" "$d_url"
      d_vt_status=$(jq -r '.status // ""' <<<"$suite_verify_trigger")
      d_vt_conclusion=$(jq -r '.conclusion // ""' <<<"$suite_verify_trigger")
      if [[ "$d_vt_status" != completed || "$d_vt_conclusion" != success ]]; then
        dispatch_refusal="workflow_dispatch run ($d_url) did not execute a passing 'Verify Trigger / Verify Trigger' job (status='${d_vt_status:-missing}', conclusion='${d_vt_conclusion:-missing}')"
        break
      fi
      read_suite_verdict "$d_suite_id" "$d_url"
      d_v_status=$(jq -r '.status // ""' <<<"$suite_verdict")
      d_v_conclusion=$(jq -r '.conclusion // ""' <<<"$suite_verdict")
      if [[ "$d_v_status" != completed || "$d_v_conclusion" != success ]]; then
        dispatch_refusal="workflow_dispatch run ($d_url) did not execute a passing 'Review Pull Request / Publish Pipeline Verdict' job (status='${d_v_status:-missing}', conclusion='${d_v_conclusion:-missing}')"
        break
      fi
      if [[ "$d_ctx_state" == fresh && "$d_otel_state" == fresh ]]; then
        if [[ "$ai_review_exempt" != true && "$d_lanes_state" != both ]]; then
          dispatch_refusal="workflow_dispatch run ($d_url) did not run both code-review and security-review stages"
          break
        fi
        artifact_status=$(verify_dispatch_artifacts "$d_id" "$d_attempt")
        case "$artifact_status" in
          valid)
            echo "$head_sha: .github/workflows/on-pull-request-review.yml workflow_dispatch Publish Pipeline Verdict passed ($d_url)."
            exit 0
            ;;
          ctx_download_error | otel_download_error | download_error)
            echo "::error::$head_sha: could not download review artifacts for workflow_dispatch run ($d_url); re-run this run."
            exit 1
            ;;
          ctx_wrong_pr)
            dispatch_refusal="workflow_dispatch run ($d_url) context artifact does not match #$pr"
            ;;
          ctx_wrong_sha)
            dispatch_refusal="workflow_dispatch run ($d_url) context artifact does not match $head_sha"
            ;;
          otel_not_pass)
            dispatch_refusal="workflow_dispatch run ($d_url) review telemetry artifact did not record a passing outcome for #$pr"
            ;;
          *)
            dispatch_refusal="workflow_dispatch run ($d_url) context artifact partition-summary.json is malformed"
            ;;
        esac
        break
      fi
      d_v_started=$(jq -r '.started_at // ""' <<<"$suite_verdict")
      d_v_completed=$(jq -r '.completed_at // ""' <<<"$suite_verdict")
      comment_status=$(check_dispatch_verdict_comment "$d_v_started" "$d_v_completed")
      case "$comment_status" in
        valid)
          echo "$head_sha: .github/workflows/on-pull-request-review.yml workflow_dispatch Publish Pipeline Verdict passed ($d_url)."
          exit 0
          ;;
        read_error)
          echo "::error::$head_sha: could not read PR #$pr comments to verify workflow_dispatch verdict ($d_url); re-run this run."
          exit 1
          ;;
        unreadable)
          echo "::error::$head_sha: could not parse PR #$pr comments to verify workflow_dispatch verdict ($d_url); re-run this run."
          exit 1
          ;;
        missing)
          dispatch_refusal="workflow_dispatch run ($d_url) has no trusted verdict comment on #$pr"
          ;;
        wrong_sha)
          dispatch_refusal="workflow_dispatch run ($d_url) verdict comment on #$pr does not match $head_sha"
          ;;
        not_pass)
          dispatch_refusal="workflow_dispatch run ($d_url) verdict comment on #$pr did not record a passing review"
          ;;
        stale)
          dispatch_refusal="workflow_dispatch run ($d_url) verdict comment on #$pr is stale (predates Publish Pipeline Verdict)"
          ;;
        *)
          dispatch_refusal="workflow_dispatch run ($d_url) verdict comment on #$pr is malformed or tampered"
          ;;
      esac
      break
    done <<<"$d_candidates"
    if [[ -n "$dispatch_refusal" ]]; then
      echo "::error::$head_sha: $dispatch_refusal; refusing merge."
      exit 1
    fi
    return 0
  }
  max_attempts=1
  if [[ "$EVENT_NAME" == pull_request && "$ai_review_exempt" != true ]]; then
    max_attempts=3
  fi
  attempt=0
  dispatch_checked=false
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
      latest_id=$(jq -r '.id // 0' <<<"$latest")
      review_run="$latest"
      latest_url="$url"
      if [[ "$status" == completed && ("$conclusion" == success || "$conclusion" == failure || "$conclusion" == cancelled) ]]; then
        if [[ ! $suite_id =~ ^[0-9]+$ ]]; then
          try_workflow_dispatch_verdict "$latest_id"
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
        in_progress_status=""
        blocking_pr_id=0
        if [[ -n "$verdict" || "$conclusion" == failure ]]; then
          blocking_pr_id="$latest_id"
        fi
        if [[ "$conclusion" == cancelled ]]; then
          if [[ -n "$verdict" ]]; then
            try_workflow_dispatch_verdict "$latest_id"
            echo "::error::$head_sha: .github/workflows/on-pull-request-review.yml completed with conclusion '$conclusion' ($latest_url); refusing merge."
            exit 1
          fi
          older_refusal=".github/workflows/on-pull-request-review.yml completed with conclusion '$conclusion' ($latest_url)"
        fi
        if [[ -z "$verdict" && ("$conclusion" == success || "$conclusion" == cancelled) ]]; then
          while IFS= read -r older; do
            older_status=$(jq -r '.status // ""' <<<"$older")
            older_conclusion=$(jq -r '.conclusion // ""' <<<"$older")
            older_suite_id=$(jq -r '.check_suite_id // ""' <<<"$older")
            older_url=$(jq -r '.html_url // ""' <<<"$older")
            older_id=$(jq -r '.id // 0' <<<"$older")
            if [[ "$older_status" == completed && "$older_conclusion" == cancelled ]]; then
              [[ -n "$older_refusal" ]] || older_refusal=".github/workflows/on-pull-request-review.yml completed with conclusion '$older_conclusion' ($older_url)"
              if [[ ! $older_suite_id =~ ^[0-9]+$ ]]; then
                url="$older_url"
                blocking_pr_id="$older_id"
                break
              fi
              read_suite_verdict "$older_suite_id" "$older_url"
              if [[ -n "$suite_verdict" ]]; then
                url="$older_url"
                blocking_pr_id="$older_id"
                break
              fi
              continue
            fi
            if [[ "$older_status" != completed ]]; then
              in_progress_status="$older_status"
              url="$older_url"
              blocking_pr_id="$older_id"
              break
            fi
            if [[ "$older_conclusion" != success && "$older_conclusion" != failure ]]; then
              [[ -n "$older_refusal" ]] || older_refusal=".github/workflows/on-pull-request-review.yml completed with conclusion '$older_conclusion' ($older_url)"
              url="$older_url"
              blocking_pr_id="$older_id"
              break
            fi
            if [[ ! $older_suite_id =~ ^[0-9]+$ ]]; then
              [[ -n "$older_refusal" ]] || older_refusal="On Pull Request Review run ($older_url) has no valid check_suite_id"
              url="$older_url"
              blocking_pr_id="$older_id"
              break
            fi
            read_suite_verdict "$older_suite_id" "$older_url"
            older_verdict="$suite_verdict"
            if [[ -n "$older_verdict" || "$older_conclusion" != success ]]; then
              verdict="$older_verdict"
              url="$older_url"
              review_run="$older"
              blocking_pr_id="$older_id"
              [[ -n "$older_verdict" || -n "$older_refusal" ]] || older_refusal=".github/workflows/on-pull-request-review.yml completed with conclusion '$older_conclusion' ($older_url)"
              break
            fi
          done < <(jq -c --argjson id "$latest_id" '[.[] | select(.conclusion != "skipped" and .id < $id)] | sort_by(.id) | reverse | .[]' <<<"$matched")
        fi
        verdict_status=$(jq -r '.status // ""' <<<"$verdict")
        verdict_conclusion=$(jq -r '.conclusion // ""' <<<"$verdict")
        if [[ "$verdict_status" == completed && "$verdict_conclusion" == success ]]; then
          review_run_id=$(jq -r '.id // ""' <<<"$review_run")
          review_pr=$(check_review_pr "$review_run_id" "$(jq -r '.run_attempt // ""' <<<"$review_run")")
          if [[ "$review_pr" == other ]]; then
            try_workflow_dispatch_verdict "$review_run_id"
            echo "::error::$head_sha: On Pull Request Review run ($url) holds the review record of another pull request; refusing merge until a review of #$pr alone passes."
            exit 1
          elif [[ "$review_pr" == missing && "$ai_review_exempt" == true ]]; then
            echo "$head_sha: #$pr is verified $exempt_label; accepting On Pull Request Review run ($url) without a review record."
            exit 0
          elif [[ "$review_pr" == missing ]]; then
            try_workflow_dispatch_verdict "$review_run_id"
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
          try_workflow_dispatch_verdict "$blocking_pr_id"
          echo "::error::$head_sha: .github/workflows/on-pull-request-review.yml completed with conclusion '$conclusion' ($latest_url); refusing merge."
          exit 1
        fi
        if [[ "$ai_review_exempt" == true && "$conclusion" == success && -z "$verdict" ]]; then
          if [[ -n "$older_refusal" ]]; then
            try_workflow_dispatch_verdict "$blocking_pr_id"
            echo "::error::$head_sha: $older_refusal; refusing merge."
            exit 1
          fi
          echo "$head_sha: #$pr is verified $exempt_label; accepting .github/workflows/on-pull-request-review.yml run without Publish Pipeline Verdict ($latest_url)."
          exit 0
        fi
        try_workflow_dispatch_verdict "$blocking_pr_id"
        if [[ -n "$in_progress_status" ]]; then
          echo "::error::$head_sha: .github/workflows/on-pull-request-review.yml is $in_progress_status ($url) and did not complete with success yet; On Pull Request Merge re-runs CI Status only when that run concludes 'success', lists this pull request and passes its verdict checks, so if CI Status is still red after the run completes, re-run CI Status on this head."
          exit 1
        fi
        echo "::error::$head_sha: On Pull Request Review run ($url) did not execute a passing 'Review Pull Request / Publish Pipeline Verdict' job (status='${verdict_status:-missing}', conclusion='${verdict_conclusion:-missing}'); refusing merge."
        exit 1
      fi
      if [[ "$status" == completed && "$conclusion" == skipped && "$ai_review_exempt" == true ]]; then
        echo "$head_sha: #$pr is verified $exempt_label; accepting skipped .github/workflows/on-pull-request-review.yml run ($url)."
        exit 0
      fi
      if [[ "$status" == completed ]]; then
        try_workflow_dispatch_verdict "$latest_id"
        echo "::error::$head_sha: .github/workflows/on-pull-request-review.yml completed with conclusion '$conclusion' ($url); refusing merge."
        exit 1
      fi
      if [[ "$ai_review_exempt" == true ]]; then
        echo "$head_sha: #$pr is verified $exempt_label; not blocking on in-progress .github/workflows/on-pull-request-review.yml ($url)."
        exit 0
      fi
      try_workflow_dispatch_verdict "$latest_id"
      echo "::error::$head_sha: .github/workflows/on-pull-request-review.yml is $status ($url) and did not complete with success yet; On Pull Request Merge re-runs CI Status only when that run concludes 'success', lists this pull request and passes its verdict checks, so if CI Status is still red after the run completes, re-run CI Status on this head."
      exit 1
    elif [[ "$ai_review_exempt" == true ]]; then
      echo "$head_sha: #$pr is verified $exempt_label; exempt from On Pull Request Review AI review."
      exit 0
    elif [[ "$dispatch_checked" != true ]]; then
      dispatch_checked=true
      try_workflow_dispatch_verdict 0
    fi
    if [[ "$EVENT_NAME" == pull_request && "$attempt" -ge "$max_attempts" ]]; then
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
}

if [[ "$EVENT_NAME" == merge_group ]]; then
  merge_group_ref_pattern='^(refs/heads/)?gh-readonly-queue/(.+)/pr-([0-9]+)-[0-9a-f]{40}$'
  if [[ ! "$GITHUB_REF" =~ $merge_group_ref_pattern ]]; then
    echo "::error::cannot read a pull request number from the merge-group ref '$GITHUB_REF' to verify Review Pull Request."
    exit 1
  fi
  merge_group_branch="${BASH_REMATCH[2]}"
  own_pr="${BASH_REMATCH[3]}"
  # shellcheck disable=SC2016 # GraphQL variables, not shell
  queue_raw=$(gh_read graphql -f query='query($o:String!,$r:String!,$b:String!){repository(owner:$o,name:$r){mergeQueue(branch:$b){entries(first:100){totalCount nodes{position pullRequest{number}}}}}}' \
    -F o="${GITHUB_REPOSITORY%%/*}" -F r="${GITHUB_REPOSITORY#*/}" -F b="$merge_group_branch") || {
    echo "::error::could not read the merge queue of '$merge_group_branch' for #$own_pr to verify Review Pull Request; re-run this run."
    exit 1
  }
  queue_entries=$(jq -r --argjson own "$own_pr" '
    if ((.errors // []) | length) != 0 then error("graphql errors") else . end
    | .data.repository.mergeQueue.entries
    | select(type == "object"
        and (.totalCount | type) == "number" and ((.totalCount | floor) == .totalCount) and (.totalCount >= 0)
        and (.nodes | type) == "array"
        and .totalCount == (.nodes | length)
        and all(.nodes[]; type == "object"
          and (.position | type) == "number" and ((.position | floor) == .position) and (.position >= 1)
          and (.pullRequest | type) == "object"
          and (.pullRequest.number | type) == "number" and ((.pullRequest.number | floor) == .pullRequest.number) and (.pullRequest.number >= 1)))
    | .nodes as $entries
    | [$entries[] | select(.pullRequest.number == $own)]
    | select(length == 1)
    | .[0].position as $own_pos
    | [$entries[] | select(.position <= $own_pos)] | sort_by([.position, .pullRequest.number])
    | .[] | "\(.position)\t\(.pullRequest.number)\t\($own_pos)"
  ' <<<"$queue_raw" 2>/dev/null) || queue_entries=""
  if [[ -z "$queue_entries" ]]; then
    echo "::error::could not validate the merge queue of '$merge_group_branch' for #$own_pr to verify Review Pull Request (queue unreadable, truncated, malformed, or #$own_pr not uniquely present); refusing fail-closed."
    exit 1
  fi
  while IFS=$'\t' read -r pos pr own_pos; do
    [[ -n "$pr" ]] || continue
    if ! pr_meta=$(gh_read "repos/$GITHUB_REPOSITORY/pulls/$pr" --jq '{sha: (.head.sha // ""), repo: (.head.repo.full_name // ""), author: (.user.login // ""), changed_files: (.changed_files // -1)}'); then
      echo "::error::could not read #$pr head metadata to verify Review Pull Request; re-run this run."
      [[ "$pr" == "$own_pr" ]] || echo "::error::merge-queue position $pos (upstream PR #$pr, ahead of #$own_pr at position $own_pos) failed Review Pull Request verdict check; refusing merge group."
      exit 1
    fi
    head_sha=$(jq -r '.sha // ""' <<<"$pr_meta")
    head_repo=$(jq -r '.repo // ""' <<<"$pr_meta")
    pr_author=$(jq -r '.author // ""' <<<"$pr_meta")
    changed_files=$(jq -r '.changed_files // -1' <<<"$pr_meta")
    set +e
    (
      set -eo pipefail
      verify_single_pr
    )
    rc=$?
    set -e
    if [[ "$rc" -ne 0 ]]; then
      [[ "$pr" == "$own_pr" ]] || echo "::error::merge-queue position $pos (upstream PR #$pr, ahead of #$own_pr at position $own_pos) failed Review Pull Request verdict check; refusing merge group."
      exit 1
    fi
  done <<<"$queue_entries"
  exit 0
fi
pr="$PR_NUMBER"
head_sha="$PR_HEAD_SHA"
head_repo="$PR_HEAD_REPO"
pr_author="$PR_AUTHOR"
changed_files="$PR_CHANGED_FILES"
verify_single_pr
