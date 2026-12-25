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
mkdir -p "$root" "$std"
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
  "SKIP standards policy-ratchets CLI not cached locally" policy-ratchets "$root" base a.sh
expect "max-file-lines skips when the CLI is not cached" 3 \
  "SKIP standards max-file-lines CLI not cached locally" max-file-lines "$root" base

ratchets="$std/components/policy-ratchets/check-policy-ratchets.mjs"
lines="$std/components/max-file-lines/check-max-file-lines.mjs"
mkdir -p "${ratchets%/*}" "${lines%/*}"
: >"$ratchets"
: >"$lines"

expect "policy-ratchets passes the base ref and files" 0 \
  "$ratchets --root $root --base-ref base --files a.sh b.sh" policy-ratchets "$root" base a.sh b.sh
expect "policy-ratchets omits an empty base ref" 0 \
  "$ratchets --root $root --files a.sh" policy-ratchets "$root" "" a.sh
expect "max-file-lines omits an empty base ref" 0 \
  "$lines --root $root --mode enforcing" max-file-lines "$root" ""
expect "max-file-lines enforces against the base ref" 0 \
  "$lines --root $root --mode enforcing --base-ref base" \
  max-file-lines "$root" base

mkdir -p "$root/scripts"
cat >"$root/scripts/check-fixture-git-isolation.sh" <<'SH'
#!/usr/bin/env bash
printf 'fgi:%s\n' "$*"
SH
chmod +x "$root/scripts/check-fixture-git-isolation.sh"
expect "fixture-git-isolation runs incremental --paths when full_mode=0" 0 \
  "fgi:--paths a.test.sh b.test.sh" \
  fixture-git-isolation "$root" base 0 a.test.sh b.test.sh
expect "fixture-git-isolation runs full --check when full_mode=1" 0 \
  "fgi:--check" \
  fixture-git-isolation "$root" base 1 a.test.sh

cat >"$root/scripts/check-silent-revert.sh" <<'SH'
#!/usr/bin/env bash
printf 'sr:%s\n' "$*"
SH
chmod +x "$root/scripts/check-silent-revert.sh"
expect "silent-revert invokes check-silent-revert.sh over mb..HEAD" 0 \
  "sr:base..HEAD" \
  silent-revert "$root" base

expect "graphql-operations skips cleanly when CI_WORKFLOWS_DIR is missing" 3 \
  "SKIP ci-workflows check-graphql-operations not found locally (set CI_WORKFLOWS_DIR)" \
  graphql-operations "$root" base "$root"

test_harness::report
