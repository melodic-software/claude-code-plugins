# shellcheck shell=bash

hygiene_runner::run() {
  local script_dir="$1"
  shift
  local -a gates=("$@")
  local out_dir="${HYGIENE_OUTPUT_DIR:-${RUNNER_TEMP:+$RUNNER_TEMP/hygiene}}"
  if [[ -n "$out_dir" ]]; then
    mkdir -p "$out_dir" 2>/dev/null || out_dir=""
  fi

  local results="" gate rc
  for gate in "${gates[@]}"; do
    echo "::group::$gate"
    rc=0
    if [[ -n "$out_dir" ]]; then
      (
        set -e
        run_one_gate "$gate"
      ) 2>&1 | tee "$out_dir/$gate.log"
      rc="${PIPESTATUS[0]}"
    else
      (
        set -e
        run_one_gate "$gate"
      )
      rc=$?
    fi
    echo "::endgroup::"
    if [[ "$rc" -eq 0 ]]; then
      results+="${gate}=success"$'\n'
    else
      results+="${gate}=failure"$'\n'
    fi
  done

  CHECK_RESULTS="$results" STEP_LOG_CHECKS="" bash "$script_dir/aggregate-hygiene-results.sh"
}
