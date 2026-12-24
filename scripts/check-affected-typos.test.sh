#!/usr/bin/env bash
# test-scope: scripts/check-affected.sh scripts/check-affected-gates.txt scripts/lib/run-checks-excludes.sh automation.json
# shellcheck disable=SC2016
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2

unset CI STANDARDS_DIR
tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT
repo="$tmp/repo"
mkdir -p "$repo/scripts/lib" "$tmp/bin"
git_init_test_repo "$repo" || exit 2
cp "$SELF_DIR/check-affected.sh" "$SELF_DIR/check-affected-gates.txt" "$repo/scripts/"
cp "$SELF_DIR/lib/run-checks-excludes.sh" "$repo/scripts/lib/"
: >"$repo/_typos.toml"
settings() {
  printf '{"checks": {"runChecks": {"typos": %s, "typosExclude": "%s"}}}\n' "${2:-true}" "$1" >"$repo/automation.json"
}
settings 'plugins/*/skills/*/vendor/** plugins/*/tools/*/vendor/**'
printf '#!/usr/bin/env bash\necho "typos ran: $*" >&2\nexit "${STUB_TYPOS:-0}"\n' >"$tmp/bin/typos"
chmod +x "$tmp/bin/typos"
export PATH="$tmp/bin:$PATH"
git_test_config "$repo" add -A
git_test_config "$repo" commit -q -m base
git_test_config "$repo" branch -q base
printf 'data\n' >"$repo/notes.txt"
git_test_config "$repo" add notes.txt
git_test_config "$repo" commit -q -m change

path_without() {
  local d out='' dirs
  IFS=: read -ra dirs <<<"$PATH"
  for d in "${dirs[@]}"; do
    [[ -x "$d/$1" ]] || out+="${out:+:}$d"
  done
  printf '%s' "$out"
}
run() {
  local -a envs=()
  while [[ "$1" != -- ]]; do
    envs+=("$1")
    shift
  done
  shift
  RC=0
  OUT="$(cd "$repo" && env ${envs[@]+"${envs[@]}"} bash scripts/check-affected.sh --no-fetch "$@" 2>"$tmp/err")" || RC=$?
  ERR="$(cat "$tmp/err")"
}
check() {
  if eval "$2"; then ok "$1"; else bad "$1" "rc=$RC out=$OUT err=$ERR"; fi
}

run STUB_TYPOS=2 -- --base base
check "a typos exit of 2 is a finding, not a check that could not run" \
  '[[ $RC == 1 && $ERR == *"FAIL typos"* && $ERR != *"SKIP typos"* ]]'
run STUB_TYPOS=1 -- --base base
check "a typos finding fails the typos check" '[[ $RC == 1 && $ERR == *"FAIL typos"* ]]'
check "typos gets the config, the exclusions and the changed files" \
  '[[ $ERR == *"typos ran: --config "*"/_typos.toml --force-exclude --exclude plugins/*/skills/*/vendor/**"*"-- notes.txt"* ]]'
run PATH="$(path_without typos)" -- --base base
check "a missing typos is left to CI, not a skip or a failure" \
  '[[ $ERR != *"FAIL typos"* && $ERR == *"CI only: typos (typos not installed here)"* && $ERR != *"SKIP typos"* ]]'
run CI=true -- --base base
check "in CI an unreadable standards org layer fails typos instead of falling back to the tree's config" \
  '[[ $RC == 1 && $ERR == *"FAIL typos"* && $ERR == *"standards org layer"* && $ERR != *"typos ran"* ]]'
run STUB_TYPOS=1 -- --base base
check "on a workstation the same run falls back to the tree's _typos.toml" '[[ $ERR == *"typos ran: --config "*"/_typos.toml"* ]]'
settings 'plugins/*/tools/*/vendor/** legacy/samples/**'
git_test_config "$repo" commit -q -am typos-exclude
run STUB_TYPOS=1 -- --base base
check "typos gets only the exclusions that the base and the branch both hold, as in CI" \
  '[[ $ERR == *"--force-exclude --exclude plugins/*/tools/*/vendor/** -- "* ]]'
settings ''
git_test_config "$repo" commit -q -am typos-no-globs
run STUB_TYPOS=1 -- --base base
check "with no exclusions typos reads every changed file" '[[ $ERR == *"/_typos.toml --force-exclude -- "* ]]'
settings '' false
git_test_config "$repo" commit -q -am typos-off
off="$(git_test_config "$repo" rev-parse HEAD)"
settings 'legacy/samples/**'
git_test_config "$repo" commit -q -am typos-on
run STUB_TYPOS=1 -- --base "$off"
check "a branch that switches typos on brings its own exclusions, as in CI" \
  '[[ $ERR == *"--force-exclude --exclude legacy/samples/** -- "* ]]'
git_test_config "$repo" rm -q automation.json
git_test_config "$repo" commit -q -m typos-no-settings
run -- --base base
check "a missing automation.json fails typos closed" \
  '[[ $RC == 1 && $ERR == *"FAIL typos"* && $ERR == *"HEAD has no such file"* && $ERR != *"typos ran"* ]]'

test_harness::report
