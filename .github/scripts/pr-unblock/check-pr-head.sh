#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2249,SC2310 # the step env sets PR_NUMBER, APP_SENDER_ID and PULL_FILE, and the runner GITHUB_OUTPUT; activity is checked above the second case; read_pr_fields failing in a condition fails the step
set -e
# shellcheck source=/dev/null
{ . .base/.github/actions/log-api-budget/api-budget.bash 2>/dev/null && api_budget_wrap_gh github-token; } || true
# shellcheck source=SCRIPTDIR/read-pr-head.bash
. .base/.github/scripts/pr-unblock/read-pr-head.bash

activity=${1:-}
case $activity in
  resolve-conflicts | sync-shared-copies | fix-test-scope | address-feedback | review-dependency) ;;
  *)
    echo "::error::check-pr-head.sh: unknown activity '$activity'"
    exit 2
    ;;
esac

if ! [[ $PR_NUMBER =~ ^[1-9][0-9]{0,9}$ ]]; then
  echo "::error::the pr-number input is not a PR number"
  exit 1
fi
if [[ $activity == sync-shared-copies ]] && ! [[ $APP_SENDER_ID =~ ^[1-9][0-9]*$ ]]; then
  echo "::error::the AUTOMATION_LANES_APP_SENDER_ID variable must hold the lanes App bot's numeric user id"
  exit 1
fi

need_sha() {
  if ! [[ ${sha:-} =~ ^[0-9a-f]{40}$ ]]; then
    echo "::error::the PR names no head SHA"
    exit 1
  fi
}
need_same_repo() {
  if [[ ${head_repo:-} != "$GITHUB_REPOSITORY" ]]; then
    echo "::error::the PR's head is not in this repository"
    exit 1
  fi
}
need_base() {
  if [[ -z ${base:-} || -z ${DEFAULT_BRANCH:-} ]]; then
    echo "::error::the PR's base or the default branch is unknown"
    exit 1
  fi
}

case $activity in
  resolve-conflicts)
    read_pr_fields "$PR_NUMBER" '.head.sha, .base.ref, .head.repo.full_name' || exit 1
    { read -r sha && read -r base && read -r head_repo; } <<<"$pr_fields" || true
    need_sha
    need_same_repo
    need_base
    echo "sha=$sha" >>"$GITHUB_OUTPUT"
    if [[ $base == "$DEFAULT_BRANCH" ]]; then
      echo "default-base=true" >>"$GITHUB_OUTPUT"
    else
      echo "::notice::the PR's base is not the default branch; resolve-conflicts merges only the default branch"
      echo "default-base=false" >>"$GITHUB_OUTPUT"
    fi
    ;;
  sync-shared-copies)
    read_pr_fields "$PR_NUMBER" '.head.sha, .base.ref, .head.repo.full_name, .user.id' || exit 1
    { read -r sha && read -r base && read -r head_repo && read -r author; } <<<"$pr_fields" || true
    need_sha
    need_same_repo
    need_base
    echo "sha=$sha" >>"$GITHUB_OUTPUT"
    if [[ $base != "$DEFAULT_BRANCH" ]]; then
      echo "::notice::the PR's base is not the default branch; sync-shared-copies merges only the default branch"
      echo "applicable=false" >>"$GITHUB_OUTPUT"
    elif [[ ${author:-} != "$APP_SENDER_ID" ]]; then
      echo "::notice::the lanes App did not open the PR; sync-shared-copies works only lane pull requests"
      echo "applicable=false" >>"$GITHUB_OUTPUT"
    else
      echo "applicable=true" >>"$GITHUB_OUTPUT"
    fi
    ;;
  fix-test-scope)
    read_pr_fields "$PR_NUMBER" '.head.sha, .base.ref, .head.repo.full_name, .user.login' || exit 1
    { read -r sha && read -r base && read -r head_repo && read -r author; } <<<"$pr_fields" || true
    need_sha
    echo "sha=$sha" >>"$GITHUB_OUTPUT"
    if [[ ${head_repo:-} != "$GITHUB_REPOSITORY" || ${base:-} != "$DEFAULT_BRANCH" || ${author:-} == 'dependabot[bot]' ]]; then
      echo "::notice::fix-test-scope works only same-repository pull requests into the default branch that Dependabot did not open"
      echo "applicable=false" >>"$GITHUB_OUTPUT"
    else
      echo "applicable=true" >>"$GITHUB_OUTPUT"
    fi
    ;;
  address-feedback)
    read_pr_fields "$PR_NUMBER" '.' || exit 1
    printf '%s\n' "$pr_fields" >"$PULL_FILE"
    { read -r sha && read -r head_repo; } <<<"$(jq -r '.head.sha // "", .head.repo.full_name // ""' "$PULL_FILE")" || true
    need_sha
    need_same_repo
    echo "sha=$sha" >>"$GITHUB_OUTPUT"
    ;;
  review-dependency)
    read_pr_fields "$PR_NUMBER" '.head.sha, .head.repo.full_name' || exit 1
    { read -r sha && read -r head_repo; } <<<"$pr_fields" || true
    need_sha
    need_same_repo
    echo "sha=$sha" >>"$GITHUB_OUTPUT"
    ;;
esac
