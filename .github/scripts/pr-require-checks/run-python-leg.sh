#!/usr/bin/env bash
set -euo pipefail

LEG="${LEG:?LEG is required}"
PLAN="${PLAN:?PLAN is required}"
RUNNER_TEMP="${RUNNER_TEMP:?RUNNER_TEMP is required}"

jq -r --arg leg "$LEG" '.[$leg] // [] | .[]' <<<"$PLAN" >"$RUNNER_TEMP/leg-suites.txt"
if [[ ! -s "$RUNNER_TEMP/leg-suites.txt" ]]; then
  echo "::error::the plan gives leg $LEG no suites; a leg exists only to run some."
  exit 1
fi

rc=0
nonce="$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
echo "Advisory nonce: $nonce"
while IFS= read -r suite; do
  workers=()
  [[ $suite == plugins/planning/surface/* || $suite == plugins/planning/shared/tests/test_share.* ]] && workers=(-n auto --dist loadscope)
  [[ $suite == plugins/session-flow/scripts/tests/test_save_point.* || $suite == plugins/session-flow/skills/audit-sessions/scripts/tests/test_collect.* ]] && workers=(-n auto --dist worksteal)
  echo "python -m pytest -q -o tmp_path_retention_policy=none ${workers[*]} -- $suite # nonce $nonce" >&2
  suite_rc=0
  python -m pytest -q -o tmp_path_retention_policy=none "${workers[@]}" -- "$suite" || suite_rc=$?
  echo "pytest exit $suite_rc -- $suite # nonce $nonce" >&2
  [[ "$suite_rc" = 0 ]] || rc=1
done <"$RUNNER_TEMP/leg-suites.txt"
exit "$rc"
