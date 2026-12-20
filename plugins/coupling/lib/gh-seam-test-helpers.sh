# GENERATED from lib/gh-seam-test-helpers.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

export RUNNER_TEMP="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"
unset GHX_BIN

run_under_gh_cool_down() {
  local d=$1 p
  shift
  mkdir -p "$d/state/source-control" "$d/bin"
  for p in core graphql search code_search; do
    printf '%s test\n' "$(($(date -u +%s) + 600))" >"$d/state/source-control/cooldown-$p"
  done
  # shellcheck disable=SC2016 # literal stub text
  printf '#!/bin/sh\necho "$*" >>"%s/gh-called"\n' "$d" >"$d/bin/gh"
  chmod +x "$d/bin/gh"
  (
    unset RUNNER_TEMP GH_TOKEN GITHUB_TOKEN GH_HOST GHX_STATE_DIR GHX_COOLDOWN_FILE
    XDG_STATE_HOME="$d/state" PATH="$d/bin:$PATH" "$@"
  )
}
