#!/usr/bin/env bash

reap_log_check_path() {
  local links
  if [[ ! -L "$1" && ! -L "$2" ]]; then
    [[ -e "$2" ]] || return 0
    # portability-ok: GNU stat -c and BSD stat -f both report the hard link count
    [[ -f "$2" ]] && links=$(stat -c %h -- "$2" 2>/dev/null || stat -f %l -- "$2") && [[ "$links" == 1 ]] && return 0
  fi
  printf '%s: refusing unsafe log path %s\n' "$3" "$2" >&2
  exit 2
}

reap_log_open() {
  local state_dir=$1 log=$2 default_log=$3 dry_run=$4 prog=$5 log_bytes
  mkdir -p -- "$state_dir" || exit 2
  if $default_log; then reap_log_check_path "$state_dir" "$log.lock" "$prog"; fi
  exec 9>>"$log.lock" || exit 2
  if ! lock_fd9; then
    printf '%s another reap run holds %s; exiting\n' "$(date -Is)" "$log.lock"
    exit 0
  fi
  if $default_log; then
    reap_log_check_path "$state_dir" "$log" "$prog"
    if ! $dry_run && [[ -f "$log" ]]; then
      log_bytes=$(wc -c <"$log") || {
        printf '%s: cannot read log size: %s\n' "$prog" "$log" >&2
        exit 2
      }
      if ((log_bytes >= 1048576)); then
        reap_log_check_path "$state_dir" "$log.1" "$prog"
        mv -f -- "$log" "$log.1" || exit 2
      fi
    fi
    (umask 077 && : >>"$log") || exit 2
  fi
  exec > >(tee -a -- "$log") 2>&1
}
