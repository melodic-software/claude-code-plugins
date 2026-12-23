#!/usr/bin/env bash
# test-scope: scripts/lib/pre-pr-parity.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=test-harness.sh
. "$SELF_DIR/test-harness.sh" || exit 2
# shellcheck source=standards-cache.sh
. "$SELF_DIR/standards-cache.sh" || exit 2
# shellcheck source=pre-pr-parity.sh
. "$SELF_DIR/pre-pr-parity.sh" || exit 2

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
root="$TMP/root" std="$TMP/std"
mkdir -p "$root/.github" "$std"
export STANDARDS_DIR="$std"

node() { printf '%s\n' "$*"; }

expect() {
  local name="$1" want_rc="$2" want="$3" got rc=0
  shift 3
  got="$(pre_pr_parity::dispatch "$@" 2>&1)" || rc=$?
  if ((rc == want_rc)) && [[ "$got" == "$want" ]]; then
    ok "$name"
  else
    fail "$name: rc=$rc got [$got] want rc=$want_rc [$want]"
  fi
}

expect "policy-ratchets skips when the CLI is not cached" 3 \
  "SKIP standards policy-ratchets CLI not cached locally" policy-ratchets "$root" base 1 "$TMP" a.sh
expect "max-file-lines skips when the CLI is not cached" 3 \
  "SKIP standards max-file-lines CLI not cached locally" max-file-lines "$root" base 1 "$TMP"
expect "context-budget skips when the CLI is not cached" 3 \
  "SKIP standards check-context-budget.mjs not cached locally" context-budget "$root" base 1 "$TMP"

ratchets="$std/components/policy-ratchets/check-policy-ratchets.mjs"
lines="$std/components/max-file-lines/check-max-file-lines.mjs"
mkdir -p "${ratchets%/*}" "${lines%/*}"
: >"$ratchets"
: >"$lines"

expect "policy-ratchets passes the base ref and files" 0 \
  "$ratchets --root $root --base-ref base --files a.sh b.sh" policy-ratchets "$root" base 1 "$TMP" a.sh b.sh
expect "policy-ratchets omits an empty base ref" 0 \
  "$ratchets --root $root --files a.sh" policy-ratchets "$root" "" 1 "$TMP" a.sh
expect "max-file-lines is advisory without a config" 0 \
  "$lines --root $root --mode advisory" max-file-lines "$root" "" 1 "$TMP"
: >"$root/.github/max-file-lines.json"
expect "max-file-lines enforces with a config" 0 \
  "$lines --root $root --mode enforcing --config $root/.github/max-file-lines.json --base-ref base" \
  max-file-lines "$root" base 1 "$TMP"

test_harness::report
