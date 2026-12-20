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

max_workers="${PYTHON_WORKERS:-2}"
[[ "$max_workers" =~ ^[1-9][0-9]*$ ]] || max_workers=2

xdist_suites=()
solo_suites=()
parallel_suites=()
while IFS= read -r suite; do
  [[ -n "$suite" ]] || continue
  if [[ $suite == plugins/planning/surface/* || $suite == plugins/planning/shared/tests/test_share.* || $suite == plugins/session-flow/scripts/tests/test_save_point.* || $suite == plugins/session-flow/skills/audit-sessions/scripts/tests/test_collect.* ]]; then
    xdist_suites+=("$suite")
  elif [[ $suite == plugins/evals/long-tasks/tests/test_long_tasks.py ]]; then
    solo_suites+=("$suite")
  else
    parallel_suites+=("$suite")
  fi
done <"$RUNNER_TEMP/leg-suites.txt"

for suite in "${xdist_suites[@]}"; do
  workers=(-n auto --dist loadscope)
  [[ $suite == plugins/session-flow/scripts/tests/test_save_point.* || $suite == plugins/session-flow/skills/audit-sessions/scripts/tests/test_collect.* ]] && workers=(-n auto --dist worksteal)
  echo "python -m pytest -q -o tmp_path_retention_policy=none ${workers[*]} -- $suite # nonce $nonce" >&2
  suite_rc=0
  python -m pytest -q -o tmp_path_retention_policy=none "${workers[@]}" -- "$suite" || suite_rc=$?
  echo "pytest exit $suite_rc -- $suite # nonce $nonce" >&2
  [[ "$suite_rc" = 0 ]] || rc=1
done

for suite in "${solo_suites[@]}"; do
  echo "python -m pytest -q -o tmp_path_retention_policy=none -- $suite # nonce $nonce" >&2
  suite_rc=0
  python -m pytest -q -o tmp_path_retention_policy=none -- "$suite" || suite_rc=$?
  echo "pytest exit $suite_rc -- $suite # nonce $nonce" >&2
  [[ "$suite_rc" = 0 ]] || rc=1
done

if ((${#parallel_suites[@]} > 0)); then
  log_dir="$(mktemp -d "${PY_LEG_TMP_ROOT:-/tmp}/py-leg.XXXXXX")"
  declare -a pids=()
  declare -a logs=()
  declare -a names=()
  declare -a tmps=()

  reap_one() {
    local idx="$1"
    local suite_rc=0
    wait "${pids[$idx]}" || suite_rc=$?
    cat "${logs[$idx]}"
    echo "pytest exit $suite_rc -- ${names[$idx]} # nonce $nonce" >&2
    rm -rf "${tmps[$idx]}"
    [[ "$suite_rc" = 0 ]] || rc=1
  }

  active=0
  next_reap=0
  idx=0
  for suite in "${parallel_suites[@]}"; do
    log_file="$log_dir/$idx.log"
    worker_tmp="$log_dir/w-$idx"
    mkdir -p "$worker_tmp/sys"
    echo "python -m pytest -q -o tmp_path_retention_policy=none --basetemp=$worker_tmp/bt -- $suite # nonce $nonce" >&2
    TMPDIR="$worker_tmp/sys" python -m pytest -q -o tmp_path_retention_policy=none --basetemp="$worker_tmp/bt" -- "$suite" >"$log_file" 2>&1 &
    pids[idx]=$!
    logs[idx]="$log_file"
    names[idx]="$suite"
    tmps[idx]="$worker_tmp"
    idx=$((idx + 1))
    active=$((active + 1))
    if ((active >= max_workers)); then
      reap_one "$next_reap"
      next_reap=$((next_reap + 1))
      active=$((active - 1))
    fi
  done

  while ((next_reap < idx)); do
    reap_one "$next_reap"
    next_reap=$((next_reap + 1))
  done
  rm -rf "$log_dir"
fi
exit "$rc"
