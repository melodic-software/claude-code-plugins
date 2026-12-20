#!/usr/bin/env bash
# test-scope: .github/workflows/pr-require-checks.yml .github/actions/pr-require-checks/*/action.yml .github/scripts/pr-require-checks/resolve-queued-pr.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKFLOW="${1:-$ROOT/.github/workflows/pr-require-checks.yml}"
WORKFLOWS=("$WORKFLOW")
if [[ -z "${1:-}" ]]; then
  for child in "$ROOT"/.github/actions/pr-require-checks/*/action.yml; do
    [[ -f "$child" ]] && WORKFLOWS+=("$child")
  done
fi
PLUGINS_WORKFLOW="$WORKFLOW"
PLUGINS_ACTION="${1:-$ROOT/.github/actions/pr-require-checks/check-plugins/action.yml}"
[[ -f "$PLUGINS_ACTION" ]] || PLUGINS_ACTION="$WORKFLOW"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

job_of() {
  local target="${2:-$WORKFLOW}"
  awk -v job="  $1:" '$0 == job { on = 1; print; next } on && /^  [A-Za-z0-9_-]+:$/ { exit } on { print }' "$target"
}

permissions_of() {
  awk '/^    permissions:$/ { on = 1; next } on && /^      [a-z-]+: [a-z]+$/ { sub(/^ +/, ""); print; next } on { exit }' <<<"$1"
}

mark_lanes="$(job_of mark-lanes)"
if [[ -z "$mark_lanes" ]]; then
  fail "the workflow has no mark-lanes job"
elif grep -qE '^ +(- )?uses: ' <<<"$mark_lanes"; then
  fail "mark-lanes, which holds statuses: write, checks out or runs an action"
else
  ok "mark-lanes runs no checkout and no action, so no pull request code runs beside its write token"
fi
if [[ "$(permissions_of "$mark_lanes")" == "statuses: write" ]]; then
  ok "mark-lanes holds statuses: write and nothing else"
else
  fail "mark-lanes permissions are not exactly statuses: write: $(permissions_of "$mark_lanes" | paste -sd, -)"
fi
# shellcheck disable=SC2016 # workflow expression to match, not shell
if grep -qxF "        if: github.event_name == 'pull_request' && github.event.pull_request.head.repo.id == github.repository_id" <<<"$mark_lanes"; then
  ok "mark-lanes writes the in-flight status only for a same-repository head, matched by id"
else
  fail "mark-lanes' status write lost its same-repository-by-id condition"
fi

ci_status="$(job_of ci-status)"
# shellcheck disable=SC2016 # workflow expression to match, not shell
if grep -qxF '    if: ${{ !cancelled() }}' <<<"$ci_status"; then
  ok "ci-status runs whenever the run is not cancelled, so a failed or skipped lane reaches the aggregate"
else
  fail "ci-status lost its job-level if: \${{ !cancelled() }}"
fi

plugins="$(job_of check-plugins "$PLUGINS_WORKFLOW")"
if [[ "$(permissions_of "$plugins" | paste -sd, -)" == "contents: read,pull-requests: read" ]]; then
  ok "check-plugins, which runs the managed-files guard, holds read-only contents and pull-requests"
else
  fail "check-plugins permissions changed: $(permissions_of "$plugins" | paste -sd, -)"
fi
order="$(awk '
  /^      - name: / { step++ }
  /^        uses: melodic-software\/ci-workflows\/\.github\/actions\/check-managed-files@/ && !guard { guard = step }
  /^        (run|shell): / && !code { code = step }
  /^        uses: (\.\/|\$\/)/ && !code { code = step }
  END { print guard + 0, code + 0 }
' <<<"$plugins")"
read -r guard_step code_step <<<"$order"
if ((guard_step > 0 && code_step > guard_step)); then
  ok "check-plugins runs the managed-files guard (step $guard_step) before its first repository-code step ($code_step)"
else
  fail "check-plugins must run the managed-files guard before any repository-code step: guard step $guard_step, first code step $code_step"
fi

missing="$(awk '
  FNR == 1 { if (open) print prevfile ":" at; open = 0; prevfile = FILENAME }
  /^ +(- )?uses: actions\/checkout@/ { if (open) print FILENAME ":" at; open = 1; at = FNR; indent = match($0, /[^ -]/); next }
  open && /persist-credentials: false$/ { open = 0; next }
  open && /^ *- / && match($0, /[^ -]/) <= indent { print FILENAME ":" at; open = 0 }
  END { if (open) print prevfile ":" at }
' "${WORKFLOWS[@]}" | paste -sd, -)"
total="$(grep -chE '^ +(- )?uses: actions/checkout@' "${WORKFLOWS[@]}" | awk '{ s += $1 } END { print s + 0 }')"
if ((total == 0)); then
  fail "the workflow has no actions/checkout step"
elif [[ -z "$missing" ]]; then
  ok "all $total actions/checkout steps set persist-credentials: false, so no later step inherits the job token in .git/config"
else
  fail "actions/checkout without persist-credentials: false at line(s) $missing"
fi

# shellcheck disable=SC2016 # jq program to match, not shell
queued_pr_script="$ROOT/.github/scripts/pr-require-checks/resolve-queued-pr.sh"
if grep -qF "bash .github/scripts/pr-require-checks/resolve-queued-pr.sh" "$PLUGINS_ACTION" &&
  grep -qF "head_ref=\"\$(jq -r --arg repo \"\$GITHUB_REPOSITORY\" 'if .head.repo.full_name == \$repo then .head.ref else \"\" end' <<<\"\$pr\")\"" "$queued_pr_script"; then
  ok "a queued pull request's head branch counts only from this repository, never a fork's same-named branch"
else
  fail "the queued pull request's head_ref read lost its same-repository filter"
fi

test_harness::report
