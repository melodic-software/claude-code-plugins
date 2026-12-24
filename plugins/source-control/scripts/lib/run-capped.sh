# shellcheck shell=bash

run_capped() {
  local cap="$1" pid ticks=0
  shift
  set -m
  "$@" <&0 &
  pid=$!
  set +m
  while kill -0 "$pid" 2>/dev/null; do
    if ((ticks >= cap * 10)); then
      kill -TERM -- -"$pid" 2>/dev/null
      kill -CONT -- -"$pid" 2>/dev/null
      wait "$pid" 2>/dev/null
      return 124
    fi
    sleep 0.1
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
