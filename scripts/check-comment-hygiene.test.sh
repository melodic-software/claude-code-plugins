#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2

SCRIPT="$SELF_DIR/check-comment-hygiene.sh"

if ! command -v curl >/dev/null 2>&1; then
  ok "SKIP every case (curl not installed)"
  test_harness::report
  exit
fi

tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT
repo="$tmp/repo"
mkdir -p "$repo/.github/workflows" "$repo/vendor" "$repo/src"
git_init_test_repo "$repo" || exit 2

pin_a=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
pin_b=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
action_dir="$tmp/raw/$pin_a/.github/actions/check-comment-markers"
mkdir -p "$action_dir"
export CHECK_COMMENT_HYGIENE_RAW_BASE="file://$tmp/raw"

settings() {
  printf '%s\n' \
    'jobs:' \
    '  pr-run-checks:' \
    "    uses: melodic-software/ci-workflows/.github/workflows/run-checks.yml@$1" >"$repo/.github/workflows/_pr-run-checks.yml"
  printf '{"checks": {"runChecks": {"commentHygiene": %s, "commentHygieneExclude": "%s"}}}\n' "${3:-true}" "$2" >"$repo/automation.json"
}

printf '%s\n' \
  'name: fixture' \
  'inputs:' \
  '  extensions:' \
  '    description: >-' \
  '      Globs.' \
  '    default: >-' \
  '      *.sh *.py' \
  '      *.ts' \
  '  exclude:' \
  "    default: ''" \
  'runs:' \
  '  using: composite' >"$action_dir/action.yml"

cat >"$action_dir/comment-hygiene-patterns.sh" <<'LIB'
chp::scan_text() {
  local content="$1" n=0 line found=0
  while IFS= read -r line; do
    n=$((n + 1))
    if [[ "$line" =~ ^[[:space:]]*(//|#) && "$line" == *BANNED* ]]; then
      printf '%s:marker:BANNED\n' "$n"
      found=1
    fi
  done <<<"$content"
  return "$found"
}
LIB

settings "$pin_a" ':(exclude)vendor/** :(exclude)src/bad.sh :(exclude)src/**'
git_test_config "$repo" add -A
git_test_config "$repo" commit -q -m wide
git_test_config "$repo" branch -q wide
settings "$pin_a" ':(exclude)vendor/**'
printf 'echo ok\n' >"$repo/src/clean.sh"
printf 'echo one\n# BANNED here\n' >"$repo/src/bad.sh"
printf 'x = 1\n# BANNED too\n' >"$repo/src/bad.py"
printf '# BANNED heading\n' >"$repo/src/notes.md"
printf '# BANNED vendored\n' >"$repo/vendor/lib.sh"
git_test_config "$repo" add -A
git_test_config "$repo" commit -q -m base
git_test_config "$repo" branch -q base

run() {
  local -a envs=()
  while [[ "$1" != -- ]]; do
    envs+=("$1")
    shift
  done
  shift
  RC=0
  OUT="$(cd "${RUN_DIR:-$repo}" && env ${envs[@]+"${envs[@]}"} bash "$SCRIPT" "$@" 2>"$tmp/err")" || RC=$?
  ERR="$(cat "$tmp/err")"
}

check() {
  local name="$1" cond="$2"
  if eval "$cond"; then ok "$name"; else bad "$name" "rc=$RC out=$OUT err=$ERR"; fi
}

run -- base src/clean.sh
check "a clean code file passes with the statement on stdout" \
  '[[ $RC == 0 && $OUT == *"clean over 1 files (ci-workflows aaaaaaaaaaaa)"* && -z $ERR ]]'

run -- base src/clean.sh src/bad.sh src/bad.py
check "a banned comment fails with each file:line on stderr" \
  '[[ $RC == 1 && $ERR == *"src/bad.sh:2:marker:BANNED"* && $ERR == *"src/bad.py:2:marker:BANNED"* && $ERR == *"violations in 2 of 3 files"* && -z $OUT ]]'

run -- base src/notes.md
check "a file outside the action's extensions is not scanned" \
  '[[ $RC == 0 && $OUT == *"none of the 1 files is a code file"* ]]'

run -- base vendor/lib.sh
check "a file commentHygieneExclude names is not scanned" \
  '[[ $RC == 0 && $OUT == *"none of the 1 files is a code file"* ]]'

run -- base src/missing.sh
check "a named file that does not exist exits 2, never a silent pass" \
  '[[ $RC == 2 && $ERR == *"no such file in "*": src/missing.sh"* && -z $OUT ]]'

ln -s bad.sh "$repo/src/link.sh" 2>/dev/null
if [[ -L "$repo/src/link.sh" ]]; then
  run -- base src/link.sh
  check "a symlink is not scanned, as git grep skips it in CI" \
    '[[ $RC == 0 && $OUT == *"none of the 1 files"* ]]'
else
  ok "SKIP the symlink case (ln -s made no symlink here)"
fi
rm -f "$repo/src/link.sh"

RUN_DIR="$tmp" run CHECK_DATA_ROOT="$repo" -- base src/bad.sh
check "CHECK_DATA_ROOT names the tree whose files are read" \
  '[[ $RC == 1 && $ERR == *"src/bad.sh:2:marker:BANNED"* ]]'

settings "$pin_b" ':(exclude)vendor/** :(exclude)src/bad.sh'
git_test_config "$repo" commit -q -am "move the pin and exclude more"
run -- base src/bad.sh
check "the pin comes from <pin-rev>, and an exclusion that only the branch adds does not count, as in CI" \
  '[[ $RC == 1 && $ERR == *"src/bad.sh:2:marker:BANNED"* ]]'
run -- wide src/bad.sh src/bad.py
check "an exclusion that the base and the branch both hold counts, and one that the branch removed does not" \
  '[[ $RC == 1 && $ERR == *"src/bad.py:2:marker:BANNED"* && $ERR != *"src/bad.sh:"* ]]'
run -- HEAD src/bad.py
check "a failed fetch exits 2 with the reason as its last line" \
  '[[ $RC == 2 && $(tail -n 1 <<<"$ERR") == *"fetch of .github/actions/check-comment-markers/action.yml at ci-workflows bbbbbbbbbbbb failed"* ]]'

settings "$pin_a" ':(exclude)src'
git_test_config "$repo" commit -q -am "exclude a directory"
run -- HEAD src/bad.py
check "an exclusion naming a directory removes what lies under it" \
  '[[ $RC == 0 && $OUT == *"none of the 1 files"* ]]'

settings "$pin_a" '' false
git_test_config "$repo" commit -q -am "check off"
off="$(git_test_config "$repo" rev-parse HEAD)"
settings "$pin_a" ':(exclude)src/bad.py'
git_test_config "$repo" commit -q -am "switch the check on"
run -- "$off" src/bad.py src/bad.sh
check "a branch that switches the check on brings its own exclusions, as in CI" \
  '[[ $RC == 1 && $ERR == *"src/bad.sh:2:marker:BANNED"* && $ERR != *"src/bad.py:"* ]]'

settings "$pin_a" ':!src/**'
git_test_config "$repo" commit -q -am "other pathspec magic"
run -- HEAD src/bad.py
check "a pathspec form it does not read exits 2 rather than scanning too much" \
  '[[ $RC == 2 && $ERR == *"unsupported pathspec"*"Fix: write it as"*"Not a fix:"* ]]'

git_test_config "$repo" rm -q automation.json
git_test_config "$repo" commit -q -m "no settings"
run -- base src/bad.py
check "a HEAD without automation.json exits 2 and names the fix" \
  '[[ $RC == 2 && $ERR == *"HEAD has no such file"* && $ERR == *"Fix: restore the file. Not a fix:"* ]]'

printf 'jobs: {}\n' >"$repo/.github/workflows/_pr-run-checks.yml"
git_test_config "$repo" commit -q -am "no pin"
run -- HEAD src/bad.py
check "no pinned uses line exits 2" '[[ $RC == 2 && $ERR == *"no run-checks.yml uses line"*"Fix: restore that line"*"Not a fix:"* ]]'
git_test_config "$repo" reset -q --hard base

printf 'name: fixture\n' >"$tmp/action.yml"
cp "$action_dir/action.yml" "$tmp/action.yml.keep"
cp "$tmp/action.yml" "$action_dir/action.yml"
run -- base src/bad.py
check "an action.yml with no extensions default exits 2" '[[ $RC == 2 && $ERR == *"no extensions default"* ]]'
cp "$tmp/action.yml.keep" "$action_dir/action.yml"

cp "$action_dir/comment-hygiene-patterns.sh" "$tmp/lib.keep"
printf 'true\n' >"$action_dir/comment-hygiene-patterns.sh"
run -- base src/bad.py
check "a library with no chp::scan_text exits 2" '[[ $RC == 2 && $ERR == *"defines no chp::scan_text"* ]]'
printf '%s\n' 'chp::scan_text() { [[ "$1" != *BANNED* ]] || echo "2:marker:BANNED"; return 0; }' \
  >"$action_dir/comment-hygiene-patterns.sh"
run -- base src/clean.sh src/bad.py
check "a hit printed with return 0 is still a violation" \
  '[[ $RC == 1 && $ERR == *"src/bad.py:2:marker:BANNED"* && $ERR == *"violations in 1 of 2 files"* ]]'
cp "$tmp/lib.keep" "$action_dir/comment-hygiene-patterns.sh"

run -- base
check "no files is a pass" '[[ $RC == 0 && $OUT == *"none of the 0 files"* ]]'
run --
check "no pin-rev is a usage error" '[[ $RC == 2 && $ERR == *"usage:"* ]]'
run -- no-such-rev src/bad.py
check "an unreadable pin-rev exits 2" '[[ $RC == 2 && $ERR == *"cannot read .github/workflows/_pr-run-checks.yml at no-such-rev"* ]]'

mkdir -p "$tmp/raw/v1/.github/actions/check-comment-markers"
cp "$action_dir/action.yml" "$action_dir/comment-hygiene-patterns.sh" "$tmp/raw/v1/.github/actions/check-comment-markers/"
settings v1 ':(exclude)vendor/**'
git_test_config "$repo" commit -q -am "pin v1"
run -- HEAD src/bad.py
check "v1 pin fetches from v1 raw path and fails on banned comment" \
  '[[ $RC == 1 && $ERR == *"src/bad.py:2:marker:BANNED"* ]]'
settings v1.2.3 ':(exclude)vendor/**'
git_test_config "$repo" commit -q -am "pin v1.2.3"
run -- HEAD src/bad.py
check "v1.2.3 pin is rejected instead of matching v1 prefix" \
  '[[ $RC == 2 && $ERR == *"no run-checks.yml uses line"* ]]'
git_test_config "$repo" reset -q --hard base

test_harness::report
