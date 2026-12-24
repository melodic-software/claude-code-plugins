#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/run-python-partition.sh scripts/ensure-assembled-plugins.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/run-python-partition.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/bin" "$TMP/rt"
cat >"$TMP/bin/python" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$TMP/calls.log"
suite="\${!#}"
if [[ "\$suite" == *slow_suite* ]]; then
  sleep 0.25
fi
if [[ "\$suite" == *fail_suite* ]]; then
  exit 3
fi
if [[ "\$suite" == *sigterm_suite* ]]; then
  kill -TERM \$\$
fi
exit 0
EOF
chmod +x "$TMP/bin/python"

out="$(PATH="$TMP/bin:$PATH" PARTITION=empty PLAN='{"empty":[]}' RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 1 && "$out" == *"::error::the plan gives partition empty no suites; a partition exists only to run some."* ]]; then
  ok "fails when the partition has no suites"
else
  bad "fails when the partition has no suites" "rc=$rc out=$out"
fi

: >"$TMP/calls.log"
plan='{"planning":["scripts/test_a.py","plugins/planning/surface/test_round.py","plugins/session-flow/scripts/tests/test_save_point.py","plugins/planning/shared/tests/test_server.py","plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_postmerge.py","plugins/evals/skills/plugin-eval/scripts/test_run_validity.py","plugins/planning/shared/tests/test_tunnel.py","plugins/session-flow/scripts/harness/test_resume_cases.py"]}'
out="$(USE_ASSEMBLED_PLUGINS=0 PATH="$TMP/bin:$PATH" PARTITION=planning PLAN="$plan" RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
nonce="$(sed -n 's/^Advisory nonce: \([0-9a-f]\{16\}\)$/\1/p' <<<"$out")"
if [[ "$rc" -eq 0 && -n "$nonce" ]] &&
  grep -qxE -- '-m pytest -q -o tmp_path_retention_policy=none --basetemp=[^ ]+/w-[0-9]+/bt -- scripts/test_a\.py' "$TMP/calls.log" &&
  grep -qxE -- '-m pytest -q -o tmp_path_retention_policy=none --basetemp=[^ ]+/w-[0-9]+/bt -- plugins/session-flow/scripts/harness/test_resume_cases\.py' "$TMP/calls.log" &&
  grep -qxF -- '-m pytest -q -o tmp_path_retention_policy=none -n auto --dist loadscope -- plugins/planning/surface/test_round.py' "$TMP/calls.log" &&
  grep -qxF -- '-m pytest -q -o tmp_path_retention_policy=none -n auto --dist worksteal -- plugins/session-flow/scripts/tests/test_save_point.py' "$TMP/calls.log" &&
  grep -qxF -- '-m pytest -q -o tmp_path_retention_policy=none -n 2 --dist loadscope -- plugins/planning/shared/tests/test_server.py' "$TMP/calls.log" &&
  grep -qxF -- '-m pytest -q -o tmp_path_retention_policy=none -n 2 --dist loadscope -- plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_postmerge.py' "$TMP/calls.log" &&
  grep -qxF -- '-m pytest -q -o tmp_path_retention_policy=none -n 2 --dist loadscope -- plugins/evals/skills/plugin-eval/scripts/test_run_validity.py' "$TMP/calls.log" &&
  grep -qxF -- '-m pytest -q -o tmp_path_retention_policy=none -n 2 --dist loadscope -- plugins/planning/shared/tests/test_tunnel.py' "$TMP/calls.log" &&
  grep -qxF -- "pytest exit 0 -- scripts/test_a.py # nonce $nonce" <<<"$out" &&
  grep -qxF -- "pytest exit 0 -- plugins/session-flow/scripts/harness/test_resume_cases.py # nonce $nonce" <<<"$out"; then
  ok "runs suites with per-suite xdist modes (-n 2 loadscope for verified suites, pool for test_resume_cases.py) and emits nonce markers"
else
  bad "runs suites with per-suite xdist modes" "rc=$rc nonce=$nonce calls=$(tr '\n' '|' <"$TMP/calls.log")"
fi

: >"$TMP/calls.log"
plan='{"evals":["plugins/evals/long-tasks/tests/test_long_tasks.py"]}'
out="$(USE_ASSEMBLED_PLUGINS=0 PATH="$TMP/bin:$PATH" PARTITION=evals PLAN="$plan" RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
nonce="$(sed -n 's/^Advisory nonce: \([0-9a-f]\{16\}\)$/\1/p' <<<"$out")"
if [[ "$rc" -eq 0 && -n "$nonce" ]] &&
  grep -qxF -- '-m pytest -q -o tmp_path_retention_policy=none -- plugins/evals/long-tasks/tests/test_long_tasks.py' "$TMP/calls.log" &&
  grep -qxF -- "python -m pytest -q -o tmp_path_retention_policy=none -- plugins/evals/long-tasks/tests/test_long_tasks.py # nonce $nonce" <<<"$out" &&
  grep -qxF -- "pytest exit 0 -- plugins/evals/long-tasks/tests/test_long_tasks.py # nonce $nonce" <<<"$out"; then
  ok "runs the long-tasks suite alone in the foreground with no xdist flags"
else
  bad "runs the long-tasks suite alone in the foreground with no xdist flags" "rc=$rc out=$out"
fi

: >"$TMP/calls.log"
plan='{"source-control":["scripts/test_slow_suite.py","scripts/test_fail_suite.py","scripts/test_after.py"]}'
out="$(PATH="$TMP/bin:$PATH" PARTITION=source-control PLAN="$plan" RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
nonce="$(sed -n 's/^Advisory nonce: \([0-9a-f]\{16\}\)$/\1/p' <<<"$out")"
if [[ "$rc" -eq 1 && -n "$nonce" ]] &&
  grep -qF 'scripts/test_after.py' "$TMP/calls.log" &&
  grep -qxF -- "pytest exit 3 -- scripts/test_fail_suite.py # nonce $nonce" <<<"$out" &&
  grep -qxF -- "pytest exit 0 -- scripts/test_after.py # nonce $nonce" <<<"$out" &&
  grep -qxF -- "pytest exit 0 -- scripts/test_slow_suite.py # nonce $nonce" <<<"$out"; then
  ok "reaps out-of-order with wait -n -p under set -euo pipefail and records exact exit code"
else
  bad "reaps out-of-order with wait -n -p" "rc=$rc out=$out"
fi

: >"$TMP/calls.log"
plan='{"source-control":["scripts/test_sigterm_suite.py","scripts/test_slow_suite.py","scripts/test_after.py","scripts/test_queued.py"]}'
out="$(PATH="$TMP/bin:$PATH" PYTHON_WORKERS=2 PARTITION=source-control PLAN="$plan" RUNNER_TEMP="$TMP/rt" bash "$SCRIPT" 2>&1)"
rc=$?
nonce="$(sed -n 's/^Advisory nonce: \([0-9a-f]\{16\}\)$/\1/p' <<<"$out")"
if [[ "$rc" -eq 1 && -n "$nonce" ]] &&
  grep -qF 'scripts/test_queued.py' "$TMP/calls.log" &&
  grep -qxE -- "pytest exit 143 -- scripts/test_sigterm_suite\.py # nonce $nonce" <<<"$out" &&
  grep -qxF -- "pytest exit 0 -- scripts/test_queued.py # nonce $nonce" <<<"$out"; then
  ok "reaps a signal-terminated suite and continues running remaining queued suites"
else
  bad "reaps a signal-terminated suite and continues running remaining queued suites" "rc=$rc out=$out"
fi

test_harness::report
