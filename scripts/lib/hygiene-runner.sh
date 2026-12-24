# shellcheck shell=bash

hygiene_runner::_record() {
  if [[ "$2" == 0 ]]; then
    results+="$1=success"$'\n'
  else
    results+="$1=failure"$'\n'
  fi
}

hygiene_runner::run() {
  local script_dir="$1"
  shift
  local -a gates=("$@")
  local out_dir="${HYGIENE_OUTPUT_DIR:-${RUNNER_TEMP:+$RUNNER_TEMP/hygiene}}"
  if [[ -n "$out_dir" ]]; then
    mkdir -p "$out_dir" 2>/dev/null || out_dir=""
  fi

  local jobs="${HYGIENE_JOBS:-}"
  if [[ -z "$jobs" ]]; then
    jobs="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)"
    [[ "$jobs" =~ ^[1-9][0-9]*$ ]] || jobs=4
    ((jobs > 4)) && jobs=4
  elif [[ ! "$jobs" =~ ^[1-9][0-9]*$ ]]; then
    echo "hygiene-runner: HYGIENE_JOBS must be a positive integer (got '$jobs')" >&2
    return 2
  fi

  local results="" gate rc seconds
  if ((jobs == 1 || ${#gates[@]} <= 1)); then
    for gate in "${gates[@]}"; do
      echo "::group::$gate"
      rc=0
      seconds="$SECONDS"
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
      seconds=$((SECONDS - seconds))
      echo "::endgroup::"
      echo "$gate took $seconds s"
      hygiene_runner::_record "$gate" "$rc"
    done

    CHECK_RESULTS="$results" STEP_LOG_CHECKS="" bash "$script_dir/aggregate-hygiene-results.sh"
    return $?
  fi

  local work_dir
  work_dir="$(mktemp -d)" || return 2
  local installed_exit_trap=0
  if [[ -z "$(trap -p EXIT)" ]]; then
    # shellcheck disable=SC2064 # false-positive: expand $work_dir now: it is local to this function
    trap "rm -rf -- $(printf '%q' "$work_dir")" EXIT
    installed_exit_trap=1
  fi

  local use_wait_n=0
  if ((BASH_VERSINFO[0] > 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] >= 3))); then
    use_wait_n=1
  fi

  local i running=0 next_wait=0
  local -a pids=()
  for i in "${!gates[@]}"; do
    gate="${gates[$i]}"
    (
      set +e
      SECONDS=0
      (
        set -e
        run_one_gate "$gate"
      ) >"$work_dir/$i.log" 2>&1
      printf '%s %s\n' "$?" "$SECONDS" >"$work_dir/$i.result"
    ) &
    pids+=($!)
    running=$((running + 1))
    if ((running >= jobs)); then
      if ((use_wait_n)); then
        wait -n || true
      else
        wait "${pids[$next_wait]}" || true
        next_wait=$((next_wait + 1))
      fi
      running=$((running - 1))
    fi
  done
  for i in "${!pids[@]}"; do
    wait "${pids[$i]}" || true
  done

  for i in "${!gates[@]}"; do
    gate="${gates[$i]}"
    echo "::group::$gate"
    if [[ -f "$work_dir/$i.log" ]]; then
      cat "$work_dir/$i.log"
      if [[ -n "$out_dir" ]]; then
        cp "$work_dir/$i.log" "$out_dir/$gate.log"
      fi
    fi
    echo "::endgroup::"
    rc=1
    if [[ -f "$work_dir/$i.result" ]]; then
      read -r rc seconds <"$work_dir/$i.result"
      echo "$gate took $seconds s"
    fi
    hygiene_runner::_record "$gate" "$rc"
  done

  rm -rf -- "$work_dir"
  if ((installed_exit_trap)); then
    trap - EXIT
  fi

  CHECK_RESULTS="$results" STEP_LOG_CHECKS="" bash "$script_dir/aggregate-hygiene-results.sh"
}
