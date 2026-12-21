#!/usr/bin/env bash
set -euo pipefail

if ((BASH_VERSINFO[0] < 5 || (BASH_VERSINFO[0] == 5 && BASH_VERSINFO[1] < 1))); then
  echo "::error::run-python-partition.sh requires Bash 5.1+ for wait -n -p (found ${BASH_VERSION:-unknown})" >&2
  exit 2
fi

PARTITION="${PARTITION:-${LEG:-}}"
: "${PARTITION:?PARTITION is required}"
PLAN="${PLAN:?PLAN is required}"
RUNNER_TEMP="${RUNNER_TEMP:?RUNNER_TEMP is required}"

jq -r --arg partition "$PARTITION" '.[$partition] // [] | .[]' <<<"$PLAN" >"$RUNNER_TEMP/partition-suites.txt"
if [[ ! -s "$RUNNER_TEMP/partition-suites.txt" ]]; then
  echo "::error::the plan gives partition $PARTITION no suites; a partition exists only to run some."
  exit 1
fi

rc=0
nonce="$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
echo "Advisory nonce: $nonce"

max_workers="${PYTHON_WORKERS:-3}"
[[ "$max_workers" =~ ^[1-9][0-9]*$ ]] || max_workers=3

xdist_suites=()
solo_suites=()
parallel_suites=()
while IFS= read -r suite; do
  [[ -n "$suite" ]] || continue
  case "$suite" in
    plugins/planning/surface/* | plugins/planning/shared/tests/test_share.* | plugins/session-flow/scripts/tests/test_save_point.* | plugins/session-flow/skills/audit-sessions/scripts/tests/test_collect.* | plugins/planning/shared/tests/test_server.py | plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_postmerge.py | plugins/evals/skills/plugin-eval/scripts/test_run_validity.py | plugins/planning/shared/tests/test_tunnel.py)
      xdist_suites+=("$suite")
      ;;
    plugins/evals/long-tasks/tests/test_long_tasks.py)
      solo_suites+=("$suite")
      ;;
    *)
      parallel_suites+=("$suite")
      ;;
  esac
done <"$RUNNER_TEMP/partition-suites.txt"

for suite in "${xdist_suites[@]}"; do
  case "$suite" in
    plugins/session-flow/scripts/tests/test_save_point.* | plugins/session-flow/skills/audit-sessions/scripts/tests/test_collect.*)
      workers=(-n auto --dist worksteal)
      ;;
    plugins/planning/shared/tests/test_server.py | plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_postmerge.py | plugins/evals/skills/plugin-eval/scripts/test_run_validity.py | plugins/planning/shared/tests/test_tunnel.py)
      workers=(-n 2 --dist loadscope)
      ;;
    *)
      workers=(-n auto --dist loadscope)
      ;;
  esac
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
  log_dir="$(mktemp -d "${PY_PARTITION_TMP_ROOT:-${PY_LEG_TMP_ROOT:-/tmp}}/py-partition.XXXXXX")"
  declare -A pid_to_idx=()
  declare -a logs=()
  declare -a names=()
  declare -a tmps=()
  declare -a active_pids=()

  reap_any() {
    local pid="" suite_rc=0 idx="" next_pids=() p p_rc=0
    wait -n -p pid "${active_pids[@]}" || suite_rc=$?
    if [[ -z "${pid:-}" || -z "${pid_to_idx[$pid]+x}" ]]; then
      echo "::warning::wait -n -p returned no tracked pid; waiting on active workers individually" >&2
      rc=1
      for p in "${active_pids[@]}"; do
        p_rc=0
        wait "$p" || p_rc=$?
        idx="${pid_to_idx[$p]}"
        unset 'pid_to_idx[$p]'
        cat "${logs[$idx]}"
        echo "pytest exit $p_rc -- ${names[$idx]} # nonce $nonce" >&2
        rm -rf "${tmps[$idx]}"
        [[ "$p_rc" = 0 ]] || rc=1
      done
      active_pids=()
      return 0
    fi
    idx="${pid_to_idx[$pid]}"
    unset 'pid_to_idx[$pid]'
    for p in "${active_pids[@]}"; do
      [[ "$p" == "$pid" ]] || next_pids+=("$p")
    done
    active_pids=("${next_pids[@]}")
    cat "${logs[$idx]}"
    echo "pytest exit $suite_rc -- ${names[$idx]} # nonce $nonce" >&2
    rm -rf "${tmps[$idx]}"
    [[ "$suite_rc" = 0 ]] || rc=1
  }

  idx=0
  for suite in "${parallel_suites[@]}"; do
    log_file="$log_dir/$idx.log"
    worker_tmp="$log_dir/w-$idx"
    mkdir -p "$worker_tmp/sys"
    echo "python -m pytest -q -o tmp_path_retention_policy=none --basetemp=$worker_tmp/bt -- $suite # nonce $nonce" >&2
    TMPDIR="$worker_tmp/sys" python -m pytest -q -o tmp_path_retention_policy=none --basetemp="$worker_tmp/bt" -- "$suite" >"$log_file" 2>&1 &
    child_pid=$!
    pid_to_idx["$child_pid"]="$idx"
    active_pids+=("$child_pid")
    logs[idx]="$log_file"
    names[idx]="$suite"
    tmps[idx]="$worker_tmp"
    idx=$((idx + 1))
    if ((${#active_pids[@]} >= max_workers)); then
      reap_any
    fi
  done

  while ((${#active_pids[@]} > 0)); do
    reap_any
  done
  rm -rf "$log_dir"
fi
exit "$rc"
