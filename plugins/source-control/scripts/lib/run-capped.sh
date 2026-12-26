#!/usr/bin/env bash

validate_timeout_seconds() {
  local val="$1" name="${2:-timeout}" prog="${3:-${PROG:-}}"
  [[ "$val" =~ ^[1-9][0-9]*$ ]] && return 0
  printf '%s%s must be a positive integer\n' "${prog:+$prog: }" "$name" >&2
  return 2
}

run_capped() {
  local cap="$1" pid ticks=0 ticks_per_sec=10 poll_interval=0.1 timeout_exit=124
  shift
  set -m
  "$@" <&0 &
  pid=$!
  set +m
  while kill -0 "$pid" 2>/dev/null; do
    if ((ticks >= cap * ticks_per_sec)); then
      kill -TERM -- -"$pid" 2>/dev/null
      kill -CONT -- -"$pid" 2>/dev/null
      wait "$pid" 2>/dev/null
      return "$timeout_exit"
    fi
    sleep "$poll_interval"
    ticks=$((ticks + 1))
  done
  wait "$pid"
}

with_timeout() {
  local secs="$1"
  shift
  if command -v timeout >/dev/null 2>&1; then
    timeout "$secs" "$@" 9>&-
  elif command -v gtimeout >/dev/null 2>&1; then
    gtimeout "$secs" "$@" 9>&-
  else
    run_capped "$secs" "$@" 9>&-
  fi
}
