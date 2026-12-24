#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"
# shellcheck source=batch-common.sh
source "$SCRIPT_DIR/batch-common.sh"

PATH_TMPDIR="$(mktemp -d)" || exit 2
TEST_TMPDIR="$(test_native_path "$PATH_TMPDIR")"
trap 'rm -rf "$TEST_TMPDIR"' EXIT
FAILED=0

got="$(batch_normalize_input 'D:\work\acme\keepme')" # portability-ok: a Windows drive path fixture, not a GNU grep \w class — the backslashes are the input this case normalizes
assert_contains "backslash path normalized to forward slashes" "$got" 'D:/work/acme/keepme'
backslash=$'\134'
assert_not_contains "no backslash remains" "$got" "$backslash"

got="$(batch_normalize_input $'D:/work/acme/keepme\r')"
assert_eq "trailing CR stripped" 'D:/work/acme/keepme' "$got"

got="$(batch_normalize_input 'D:/work/acme/keepme/')"
assert_eq "trailing slash collapsed" 'D:/work/acme/keepme' "$got"

git_test_init "$TEST_TMPDIR/repoA"
git_test_init "$TEST_TMPDIR/repoB"

mkdir -p "$TEST_TMPDIR/repoA/sub"
batch_resolve_repos "$TEST_TMPDIR/repoA" "$TEST_TMPDIR/repoA/sub" "$TEST_TMPDIR/repoB"
assert_eq "duplicate repo (named two ways) deduped to 2 unique tops" 2 "${#BATCH_TOPS[@]}"

mkdir -p "$TEST_TMPDIR/plaindir"
batch_resolve_repos "$TEST_TMPDIR/repoA" "$TEST_TMPDIR/plaindir" "$TEST_TMPDIR/nope"
assert_eq "one valid repo resolved" 1 "${#BATCH_TOPS[@]}"
assert_eq "two invalid inputs recorded" 2 "${#BATCH_INVALID[@]}"
reasons="$(printf '%s\n' "${BATCH_INVALID_REASONS[@]}")"
assert_contains "plain dir reported not-a-git-repo" "$reasons" "not-a-git-repo"
assert_contains "missing path reported not-a-directory" "$reasons" "not-a-directory"

git -C "$TEST_TMPDIR/repoA" commit --allow-empty -m init >/dev/null 2>&1
git -C "$TEST_TMPDIR/repoA" worktree add "$TEST_TMPDIR/repoA-wt" -b wt >/dev/null 2>&1
batch_reset_gitdirs
batch_add_gitdir "$TEST_TMPDIR/repoA"
rc_main=$?
batch_add_gitdir "$TEST_TMPDIR/repoA-wt"
rc_wt=$?
assert_exit "main clone is a new common dir (rc 0)" 0 "$rc_main"
assert_exit "linked worktree dedups to the same common dir (rc 2)" 2 "$rc_wt"
assert_eq "worktree + main clone collapse to one shared object store" 1 "${#BATCH_GITDIR_KEYS[@]}"

git -C "$TEST_TMPDIR/repoB" commit --allow-empty -m init >/dev/null 2>&1
batch_add_gitdir "$TEST_TMPDIR/repoB"
assert_eq "independent repo is a distinct common dir" 2 "${#BATCH_GITDIR_KEYS[@]}"

read_lines() {
  LINES=()
  rc=0
  batch_read_lines_into LINES "$1" || rc=$?
}

printf 'a\r\n\nb\n' >"$TEST_TMPDIR/lines.txt"
read_lines "$TEST_TMPDIR/lines.txt"
assert_exit "CR-stripped file is success (rc 0)" 0 "$rc"
if [[ "${#LINES[@]}" -eq 2 && "${LINES[0]}" == a && "${LINES[1]}" == b ]]; then
  pass "read_lines_into strips CR and empties"
else
  fail "read_lines_into strips CR and empties" "a,b" "${LINES[*]}"
fi

expect_single_a() {
  local rc_label="$1" case_label="$2"
  assert_exit "$rc_label" 0 "$rc"
  if [[ "${#LINES[@]}" -eq 1 && "${LINES[0]}" == a ]]; then
    pass "$case_label"
  else
    fail "$case_label" "a" "${LINES[*]}"
  fi
}

: >"$TEST_TMPDIR/empty.txt"
read_lines "$TEST_TMPDIR/empty.txt"
assert_exit "empty file is success (rc 0)" 0 "$rc"
assert_eq "empty file appends nothing" 0 "${#LINES[@]}"

printf 'a\n\n' >"$TEST_TMPDIR/trail.txt"
read_lines "$TEST_TMPDIR/trail.txt"
expect_single_a "trailing blank line is success (rc 0)" "trailing blank keeps the preceding entry"

printf 'a' >"$TEST_TMPDIR/noeol.txt"
read_lines "$TEST_TMPDIR/noeol.txt"
expect_single_a "unterminated final line is success (rc 0)" "unterminated final line is kept"

read_lines - < <(printf 'a\n\n')
expect_single_a "stdin trailing blank is success (rc 0)" "stdin trailing blank keeps the preceding entry"

read_lines "$TEST_TMPDIR/no-such-list.txt"
assert_exit "missing named source returns 1" 1 "$rc"
assert_eq "missing source appends nothing" 0 "${#LINES[@]}"

mkdir -p "$TEST_TMPDIR/not-a-file"
read_lines "$TEST_TMPDIR/not-a-file"
assert_exit "directory (non-regular) returns 1" 1 "$rc"

UNREAD="$TEST_TMPDIR/unreadable.txt"
printf 'a\n' >"$UNREAD"
chmod 000 "$UNREAD" 2>/dev/null || true
if [[ -r "$UNREAD" ]]; then
  skip_case "unopenable regular file: chmod 000 not enforced on this filesystem (CAP_DAC_OVERRIDE); missing/non-regular cases already cover rc 1"
else
  read_lines "$UNREAD"
  assert_exit "unopenable regular file returns 1" 1 "$rc"
fi
chmod 644 "$UNREAD" 2>/dev/null || true

printf 'keep\n' >"$TEST_TMPDIR/lowfd.txt"
if (ulimit -n 10) >/dev/null 2>&1; then
  rc=0
  out="$(
    bash -c '
      ulimit -n 10 || exit 125
      # shellcheck source=batch-common.sh
      source "$1"
      LINES=()
      batch_read_lines_into LINES "$2" || exit $?
      printf "%s\n" "${LINES[0]}"
    ' bash "$SCRIPT_DIR/batch-common.sh" "$TEST_TMPDIR/lowfd.txt"
  )" || rc=$?
  if [[ $rc -eq 125 ]]; then
    skip_case "ulimit -n 10 refused on this host"
  else
    assert_exit "named source opens under ulimit -n 10" 0 "$rc"
    assert_eq "low-fd read yields the line" keep "$out"
  fi
else
  skip_case "cannot lower ulimit -n on this host"
fi

for r in good bad last; do
  git init -q "$TEST_TMPDIR/fleet-$r"
done
cat >"$TEST_TMPDIR/stub-audit.sh" <<'STUB'
#!/usr/bin/env bash
echo "audited $(basename "$PWD")"
[[ "$(basename "$PWD")" == fleet-bad ]] && exit 3
exit 0
STUB
batch_resolve_repos "$TEST_TMPDIR/fleet-good" "$TEST_TMPDIR/fleet-bad" "$TEST_TMPDIR/fleet-last"
fleet_out="$(batch_run_fleet "$TEST_TMPDIR/stub-audit.sh" 2>/dev/null)"
assert_contains "fleet: an audited repo is a Repo block with the child's output" "$fleet_out" "Repo: $TEST_TMPDIR/fleet-good
audited fleet-good
---"
assert_contains "fleet: a failing child is reported" "$fleet_out" "Repo: $TEST_TMPDIR/fleet-bad
Outcome: failed
Reason: audit exited 3"
assert_contains "fleet: the repo after the failure is still audited" "$fleet_out" "audited fleet-last"
assert_contains "fleet: summary counts the failure" "$fleet_out" "FleetSummary: repos=3 audited=2 skipped=0 duplicate=0 blocked=0 failed=1"
rc=0
batch_run_fleet "$TEST_TMPDIR/stub-audit.sh" >/dev/null 2>&1 || rc=$?
assert_exit "fleet: exit status stays 0 despite a failing child" 0 "$rc"

git init -q "$TEST_TMPDIR/rk"
key_for() {
  git -C "$TEST_TMPDIR/rk" remote remove origin 2>/dev/null
  git -C "$TEST_TMPDIR/rk" remote add origin "$1"
  batch_remote_key "$TEST_TMPDIR/rk"
}
gh_https="$(key_for https://github.com/Foo/Bar)"
gh_scp="$(key_for git@GitHub.com:foo/BAR.git)"
if [[ "$gh_https" == github.com/foo/bar && "$gh_scp" == "$gh_https" ]]; then
  pass "remote key: github.com URL forms differing only in case agree"
else
  fail "remote key: github.com URL forms differing only in case agree" github.com/foo/bar "$gh_https / $gh_scp"
fi
other_key="$(key_for https://Example.com/Foo/Bar)"
assert_eq "remote key: another host keeps its path case" 'example.com/Foo/Bar' "$other_key"

for r in ca cb cc; do
  git init -q "$TEST_TMPDIR/clone-$r"
  git -C "$TEST_TMPDIR/clone-$r" remote add origin https://example.com/o/r.git
done
BATCH_SKIP_INPUTS=()
batch_resolve_repos "$TEST_TMPDIR/clone-ca" "$TEST_TMPDIR/clone-cb" "$TEST_TMPDIR/clone-cc"
batch_dedupe_clones
if [[ "${#BATCH_TOPS[@]}" -eq 1 && "${BATCH_TOPS[0]}" == "$TEST_TMPDIR/clone-ca" && "${#BATCH_DUPS[@]}" -eq 2 ]]; then
  pass "dedupe without a skip list keeps the first clone"
else
  fail "dedupe without a skip list keeps the first clone" "1 kept, 2 dups" "${#BATCH_TOPS[@]} kept, ${#BATCH_DUPS[@]} dups"
fi
BATCH_SKIP_INPUTS=("$TEST_TMPDIR/clone-ca")
batch_resolve_repos "$TEST_TMPDIR/clone-ca" "$TEST_TMPDIR/clone-cb" "$TEST_TMPDIR/clone-cc"
batch_dedupe_clones
if [[ "${#BATCH_TOPS[@]}" -eq 2 && "${BATCH_TOPS[0]}" == "$TEST_TMPDIR/clone-ca" && "${BATCH_TOPS[1]}" == "$TEST_TMPDIR/clone-cb" &&
  "${#BATCH_DUPS[@]}" -eq 1 && "${BATCH_DUPS[0]}" == "$TEST_TMPDIR/clone-cc" && "${BATCH_DUP_OF[0]}" == "$TEST_TMPDIR/clone-cb" ]]; then
  pass "dedupe with the first clone skip-listed keeps the next clone; the skipped one stays for the skip check"
else
  fail "dedupe with the first clone skip-listed keeps the next clone" "tops ca cb; cc dup of cb" "tops ${BATCH_TOPS[*]}; dups ${BATCH_DUPS[*]} of ${BATCH_DUP_OF[*]}"
fi
BATCH_SKIP_INPUTS=()

STUB_BIN="$PATH_TMPDIR/stub-bin"
mkdir -p "$STUB_BIN"
cat >"$STUB_BIN/cygpath" <<'STUB'
#!/usr/bin/env bash
p="${!#}"
case "$p" in
/tmp/*) printf 'D:/Work/Temp/%s\n' "${p#/tmp/}" ;;
*) printf '%s\n' "$p" ;;
esac
STUB
chmod +x "$STUB_BIN/cygpath"
stubbed_skip_matches() {
  (
    _CLEAN_OS="$1"
    PATH="$STUB_BIN:$PATH"
    if clean_skip_matches "$(clean_path_key 'D:/Work/Temp/x')" "$2"; then echo match; else echo no-match; fi
  )
}
windows_skip_matches() { stubbed_skip_matches MINGW64_NT-10.0 "$1"; }
assert_eq "Windows: an MSYS-form skip entry matches the drive-form repo key" match "$(windows_skip_matches /tmp/x)"
assert_eq "Windows: an MSYS-form skip entry for another path does not match" no-match "$(windows_skip_matches /tmp/y)"
assert_eq "Windows: a bare repo-name skip entry still matches" match "$(windows_skip_matches x)"
assert_eq "Linux: a cygpath on PATH does not convert the skip entry" no-match "$(stubbed_skip_matches Linux /tmp/x)"

batch_resolve_repos "$TEST_TMPDIR/clone-ca" "$TEST_TMPDIR/clone-cb" "$TEST_TMPDIR/fleet-good"
batch_dedupe_clones
fleet_out="$(batch_run_fleet "$TEST_TMPDIR/stub-audit.sh" 2>/dev/null)"
assert_contains "fleet: a dropped clone is a skipped block" "$fleet_out" "Repo: $TEST_TMPDIR/clone-cb
Outcome: skipped
Reason: skipped duplicate of $TEST_TMPDIR/clone-ca"
assert_contains "fleet: summary counts the clone duplicate" "$fleet_out" "FleetSummary: repos=3 audited=2 skipped=0 duplicate=1 blocked=0 failed=0"

BATCH_REPO_INPUTS=()
BATCH_SKIP_INPUTS=()
batch_take_selection_arg --repo a b --skip x
assert_exit "--repo consumes the flag plus every non-flag word" 0 "$?"
if [[ "$BATCH_ARG_SHIFT" -eq 3 && "${BATCH_REPO_INPUTS[*]}" == "a b" ]]; then
  pass "--repo stops at the next flag"
else
  fail "--repo stops at the next flag" "3 / a b" "$BATCH_ARG_SHIFT / ${BATCH_REPO_INPUTS[*]}"
fi
batch_take_selection_arg --skip x
if [[ "$BATCH_ARG_SHIFT" -eq 2 && "${BATCH_SKIP_INPUTS[*]}" == "x" ]]; then
  pass "--skip consumes one value"
else
  fail "--skip consumes one value" "2 / x" "$BATCH_ARG_SHIFT / ${BATCH_SKIP_INPUTS[*]}"
fi
rc=0
batch_take_selection_arg --repo --skip x || rc=$?
assert_exit "--repo with no directory fails" 1 "$rc"
rc=0
batch_take_selection_arg --skip-from "$TEST_TMPDIR/no-such-file" || rc=$?
assert_exit "--skip-from with a missing file fails" 1 "$rc"

printf '%s\n' $'one\tOPEN\t9\tnew' $'one\tMERGED\t4\told' $'two\tCLOSED\t5\told' $'two\tMERGED\t7\tnew' \
  $'three\tMERGED\t9\tnew' $'three\tOPEN\t4\told' $'four\tOPEN\t4\told' $'four\tMERGED\t9\tnew' \
  $'five\tOPEN\t8\tnew' $'five\tOPEN\t3\told' >"$TEST_TMPDIR/pr-map"
clean_load_pr_map "$TEST_TMPDIR/pr-map"
assert_exit "the newest pull request of a branch wins in either row order" "OPEN 9 new, MERGED 7 new" \
  "${PR_STATE[one]} ${PR_NUM[one]} ${PR_REFOID[one]}, ${PR_STATE[two]} ${PR_NUM[two]} ${PR_REFOID[two]}"
assert_exit "an open pull request wins over a newer merged one in either row order" "OPEN 4 old, OPEN 4 old, OPEN 8 new" \
  "${PR_STATE[three]} ${PR_NUM[three]} ${PR_REFOID[three]}, ${PR_STATE[four]} ${PR_NUM[four]} ${PR_REFOID[four]}, ${PR_STATE[five]} ${PR_NUM[five]} ${PR_REFOID[five]}"

: >"$TEST_TMPDIR/repoA/.git/MERGE_HEAD"
old_git="$(
  git() {
    local a args=()
    for a in "$@"; do
      if [[ "$a" == --path-format=* ]]; then printf '%s\n' "$a"; else args+=("$a"); fi
    done
    command git "${args[@]}"
  }
  op_paths=()
  clean_load_operations "$TEST_TMPDIR/repoA" op_paths
  printf '%s\n' "${op_paths[*]}"
  clean_git_common_dir_abs "$TEST_TMPDIR/repoB"
)"
rm -f "$TEST_TMPDIR/repoA/.git/MERGE_HEAD"
assert_exit "a git without rev-parse --path-format still finds the operation and the git dir" \
  "$TEST_TMPDIR/repoA/.git/MERGE_HEAD"$'\n'"$TEST_TMPDIR/repoB/.git" "$old_git"

[[ $FAILED -eq 0 ]] || exit 1
echo "batch-common.test.sh: all passed"
