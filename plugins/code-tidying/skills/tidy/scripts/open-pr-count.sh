#!/usr/bin/env bash
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/code-tidying/lib/gh.sh
. "${SCRIPT_DIR%/*/*/*}/lib/gh.sh"
# shellcheck source=/dev/null
[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${SCRIPT_DIR%/*/*/*/*/*}/.github/actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token
IFS=$'\t' read -r THROTTLE_LIMIT LIMIT_SOURCE < <(bash "$SCRIPT_DIR/tidy-setting.sh" tidy_max_open)
LIST_LIMIT=1000

usage() {
  cat <<EOF
open-pr-count.sh — count open chore/tidy-* PRs (backlog-throttle facts).

Throttle active when count >= the tidy_max_open setting (now ${THROTTLE_LIMIT},
${LIMIT_SOURCE}) and gh exit 0, or when the open-PR listing reaches its
${LIST_LIMIT}-PR limit.

Usage:
  open-pr-count.sh [--help]

Exit: 0 gh ok; 1 gh failed (count unknown).
EOF
}

emit_unknown() {
  printf 'Open tidy PR count: unknown\n'
  printf 'Throttle active: unknown\n'
  printf 'Detail: %s\n' "$1"
}

case "${1:-}" in
  -h | --help)
    usage
    exit 0
    ;;
  *) ;;
esac

printf 'Throttle limit: %s, %s\n' "$THROTTLE_LIMIT" "$LIMIT_SOURCE"

if ! gh_present; then
  emit_unknown "gh not installed"
  exit 1
fi

counts="$(gh pr list --state open --limit "$LIST_LIMIT" --json headRefName \
  --jq '"\(length) \(map(select(.headRefName | startswith("chore/tidy-"))) | length)"' 2>/dev/null | tr -d '\r')"
if [[ ! "$counts" =~ ^[0-9]+\ [0-9]+$ ]]; then
  emit_unknown "gh pr list failed"
  exit 1
fi
listed="${counts% *}"
count="${counts#* }"

if [[ "$listed" -ge "$LIST_LIMIT" ]]; then
  printf 'Open tidy PR count: %s or more\n' "$count"
  printf 'Throttle active: yes\n'
  printf 'Detail: the open-PR listing reached its %s-PR limit; the count may be higher\n' "$LIST_LIMIT"
  exit 0
fi

printf 'Open tidy PR count: %s\n' "$count"
if [[ "$count" -ge "$THROTTLE_LIMIT" ]]; then
  printf 'Throttle active: yes\n'
  printf 'Detail: backlog >= %s\n' "$THROTTLE_LIMIT"
else
  printf 'Throttle active: no\n'
  printf 'Detail: backlog below %s\n' "$THROTTLE_LIMIT"
fi
exit 0
