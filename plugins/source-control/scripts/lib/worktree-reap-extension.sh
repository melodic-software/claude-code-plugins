#!/usr/bin/env bash
reap_extension="${WORKTREE_REAP_EXTENSION:-}"

reap_extension_check() {
  local out rc=0
  [[ -n "$reap_extension" ]] || return 0
  out="$(bash "$reap_extension" check "$1" </dev/null)" || rc=$?
  out="${out%%$'\n'*}"
  if ((rc != 0)) && ! { ((rc == 1)) && [[ "$out" =~ ^[a-z]+(-[a-z]+)*$'\t' ]]; }; then
    out="extension-failed"$'\t'"$out"
  fi
  printf '%s' "$out"
  ((rc == 0))
}

reap_extension_removed() {
  [[ -n "$reap_extension" ]] || return 0
  bash "$reap_extension" removed "$1" "$2" </dev/null 2>&1 | sed 's/^/    /'
}

reap_extension_finish() {
  [[ -n "$reap_extension" ]] || return 0
  bash "$reap_extension" finish "$@" </dev/null 2>&1 | sed 's/^/  /'
}
