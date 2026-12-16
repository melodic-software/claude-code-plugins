#!/usr/bin/env bash
# test-scope: .github/workflows/maintenance-file-dead-links.yml
# test-scope: .github/workflows/maintenance-check-links-online*.yml
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/maintenance-file-dead-links.yml"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

callers=("$ROOT"/.github/workflows/maintenance-check-links-online*.yml)
CALLER="$ROOT/.github/workflows/maintenance-check-links-online.yml"
if ((${#callers[@]} != 1)) || [[ ! -f "$CALLER" ]]; then
  fail "expected only $CALLER, found: ${callers[*]}"
  test_harness::report
  exit 1
fi

caller_name="$(sed -n 's/^name: //p' "$CALLER")"
triggers="$(awk '/^  workflow_run:/ { on = 1; next } on && /^  [a-z]/ { exit } on' "$WORKFLOW")"
filter="$(sed -n 's/^ *workflows: \[\(.*\)\]$/\1/p' <<<"$triggers")"
if [[ -n "$caller_name" && ", $filter, " == *", $caller_name, "* && "$triggers" == *"types: [completed]"* ]]; then
  ok "workflow_run fires on completed $caller_name runs"
else
  fail "workflow_run does not name the link-check workflow '$caller_name': '$triggers'"
fi

if grep -q '^permissions: {}$' "$WORKFLOW"; then
  ok "the workflow grants nothing by default"
else
  fail "the workflow-level permissions are not {}"
fi

if grep -q 'uses: melodic-software/ci-workflows/\.github/workflows/maintenance-file-dead-links\.yml@main$' "$WORKFLOW"; then
  ok "the workflow delegates to ci-workflows maintenance-file-dead-links.yml@main"
else
  fail "the workflow does not delegate to ci-workflows maintenance-file-dead-links.yml@main"
fi

if grep -q 'artifact-name: link-check-online-dead-links$' "$WORKFLOW"; then
  ok "the caller passes the link-check-online-dead-links artifact name"
else
  fail "the caller does not pass artifact-name: link-check-online-dead-links"
fi

if grep -q 'runner: ubuntu-24\.04$' "$WORKFLOW"; then
  ok "the caller passes an explicit scalar runner"
else
  fail "the caller does not pass runner: ubuntu-24.04"
fi

job_perms="$(awk '
  /^  file-dead-links:/ { in_job = 1; next }
  in_job && /^  [a-z]/ { exit }
  in_job && /^    permissions:/ { in_perms = 1; next }
  in_perms && /^    [a-z]/ { exit }
  in_perms && /^      [a-z-]+:/ { sub(/^      /, ""); print }
' "$WORKFLOW" | sort | paste -sd ' ' -)"
if [[ "$job_perms" == "actions: read issues: write" ]]; then
  ok "file-dead-links job permissions are exactly actions: read issues: write"
else
  fail "file-dead-links job permissions drifted: '$job_perms'"
fi

test_harness::report
