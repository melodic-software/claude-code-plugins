# shellcheck shell=bash
ci_gh_read::install() {
  local workflow="$1" dir="$2" budget_file="" root helper_file
  root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
  helper_file="$root/.github/scripts/pr-require-checks/ci-gh-read.sh"
  [[ -f "$helper_file" ]] || return 1
  if [[ ${3:-} == budget ]]; then
    budget_file="$root/.github/actions/log-api-budget/api-budget.bash"
    [[ -f "$budget_file" ]] || return 1
  fi
  local job_seconds margin
  job_seconds=$(sed -nE 's/^      GH_READ_JOB_SECONDS: ([0-9]+)$/\1/p' "$workflow")
  margin=$(sed -nE 's/^      GH_READ_MARGIN_SECONDS: ([0-9]+)$/\1/p' "$workflow")
  [[ -n "$job_seconds" && -n "$margin" ]] || return 1
  # shellcheck source=.github/scripts/pr-require-checks/ci-gh-read.sh
  . "$helper_file"
  ci_gh_read_install_runner "$dir" "$job_seconds" "$margin" "$helper_file" "$budget_file" && [[ -s "$dir/gh-read.sh" ]]
}

ci_gh_read::reset() {
  rm -rf "${1:?}/pr-reads" "${1:?}/api-budget"
  echo "$2" >"$1/gh-read.deadline"
}
