#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/run-python-leg.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/run-python-leg.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/bin" "$TMP/rt"
cat >"$TMP/bin/python" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$TMP/calls.log"
suite="\${!#}"
if [[ "\$suite" == *fail_suite* ]]; then
  exit 3
fi
exit 0
EOF
chmod +x "$TMP/bin/python"

out="$(PATH="$TMP/bin:$PATH" LEG=0 PLAN='{"0":[]}' RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 1 && "$out" == *"::error::the plan gives leg 0 no suites; a leg exists only to run some."* ]]; then
  ok "fails when the leg has no suites"
else
  bad "fails when the leg has no suites" "rc=$rc out=$out"
fi

: >"$TMP/calls.log"
plan='{"1":["scripts/test_a.py","plugins/planning/surface/test_round.py","plugins/session-flow/scripts/tests/test_save_point.py"]}'
out="$(PATH="$TMP/bin:$PATH" LEG=1 PLAN="$plan" RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
nonce="$(sed -n 's/^Advisory nonce: \([0-9a-f]\{16\}\)$/\1/p' <<<"$out")"
if [[ "$rc" -eq 0 && -n "$nonce" ]] &&
  grep -qxE -- '-m pytest -q -o tmp_path_retention_policy=none --basetemp=[^ ]+/w-[0-9]+/bt -- scripts/test_a\.py' "$TMP/calls.log" &&
  grep -qxF -- '-m pytest -q -o tmp_path_retention_policy=none -n auto --dist loadscope -- plugins/planning/surface/test_round.py' "$TMP/calls.log" &&
  grep -qxF -- '-m pytest -q -o tmp_path_retention_policy=none -n auto --dist worksteal -- plugins/session-flow/scripts/tests/test_save_point.py' "$TMP/calls.log" &&
  grep -qxF -- "pytest exit 0 -- scripts/test_a.py # nonce $nonce" <<<"$out" &&
  grep -qxF -- "pytest exit 0 -- plugins/planning/surface/test_round.py # nonce $nonce" <<<"$out" &&
  grep -qxF -- "pytest exit 0 -- plugins/session-flow/scripts/tests/test_save_point.py # nonce $nonce" <<<"$out"; then
  ok "runs suites with per-suite xdist modes and emits matching advisory nonce markers"
else
  bad "runs suites with per-suite xdist modes and emits matching advisory nonce markers" "rc=$rc nonce=$nonce calls=$(tr '\n' '|' <"$TMP/calls.log")"
fi

: >"$TMP/calls.log"
plan='{"0":["scripts/test_fail_suite.py","scripts/test_after.py"]}'
out="$(PATH="$TMP/bin:$PATH" LEG=0 PLAN="$plan" RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
nonce="$(sed -n 's/^Advisory nonce: \([0-9a-f]\{16\}\)$/\1/p' <<<"$out")"
if [[ "$rc" -eq 1 && -n "$nonce" ]] &&
  grep -qF 'scripts/test_after.py' "$TMP/calls.log" &&
  grep -qxF -- "pytest exit 3 -- scripts/test_fail_suite.py # nonce $nonce" <<<"$out" &&
  grep -qxF -- "pytest exit 0 -- scripts/test_after.py # nonce $nonce" <<<"$out"; then
  ok "continues remaining suites after failure and exits 1 with recorded exit code"
else
  bad "continues remaining suites after failure and exits 1 with recorded exit code" "rc=$rc out=$out"
fi

test_harness::report
