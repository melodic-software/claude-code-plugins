#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/landed-work.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=landed-work-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/landed-work-test-fixtures.sh"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

assert_eq "path-key strips a trailing slash" "$(bash "$ENGINE" --path-key "/a/b/")" "$(bash "$ENGINE" --path-key "/a/b")"
BACKSLASH="$(printf '\134')"
assert_eq "path-key folds backslashes to slashes" \
  "$(bash "$ENGINE" --path-key "/a/b")" "$(bash "$ENGINE" --path-key "${BACKSLASH}a${BACKSLASH}b")"

case "$(uname -s 2>/dev/null || true)" in
  MINGW* | MSYS* | CYGWIN*)
    assert_eq "path-key reconciles the MSYS and Windows drive forms" \
      "$(bash "$ENGINE" --path-key "D:/repos/<repo>")" "$(bash "$ENGINE" --path-key "/d/repos/<repo>")"
    ;;
  *)
    assert_eq "path-key leaves a POSIX /d/ path alone off Windows" \
      "/d/repos/x" "$(bash "$ENGINE" --path-key "/d/repos/x")"
    ;;
esac

W="$(mkfixture)" || exit 2
WT_SQUASH="$TEST_TMPDIR/wt-squash"
git -C "$W" worktree add -q -b feat-squash "$WT_SQUASH" main >/dev/null 2>&1
commit_in "$WT_SQUASH" a.txt "alpha" "add a"
commit_in "$WT_SQUASH" b.txt "beta" "add b"
git -C "$W" merge --squash feat-squash >/dev/null 2>&1
git -C "$W" commit -qm "squash feat-squash" >/dev/null 2>&1
git -C "$W" push -q origin main >/dev/null 2>&1

OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-squash")"
assert_eq "squash: two commits are unpushed" "2" "$(col "$R" $C_UNPUSHED)"
assert_eq "squash: classified landed" "yes" "$(col "$R" $C_LANDED)"
assert_eq "squash: seen by the range patch-id, which per-commit cannot see" \
  "range-patchid" "$(col "$R" $C_METHOD)"
assert_eq "squash: risk is landed, not stranded" "landed" "$(col "$R" $C_RISK)"

commit_in "$W" a.txt "alpha
gamma" "base advances over a.txt"
git -C "$W" push -q origin main >/dev/null 2>&1

OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-squash")"
assert_eq "squash: still landed after the base advances" "yes" "$(col "$R" $C_LANDED)"
assert_eq "squash: still by range patch-id after the base advances" \
  "range-patchid" "$(col "$R" $C_METHOD)"

git -C "$W" commit -q --allow-empty -m "empty squash on the base" >/dev/null 2>&1
git -C "$W" push -q origin main >/dev/null 2>&1

OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-squash")"
assert_eq "squash: still landed past an empty base commit" "yes" "$(col "$R" $C_LANDED)"
assert_not_contains "and the base set is not reported incomplete" \
  "$(col "$R" $C_REASON)" "base-patchid-incomplete"

W="$(mkfixture)" || exit 2
WT_STRANDED="$TEST_TMPDIR/wt-stranded"
git -C "$W" worktree add -q -b feat-stranded "$WT_STRANDED" main >/dev/null 2>&1
commit_in "$WT_STRANDED" only-here.txt "unique work" "add unique work"

OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-stranded")"
assert_eq "negative control: not landed" "no" "$(col "$R" $C_LANDED)"
assert_eq "negative control: risk is STRANDED" "STRANDED" "$(col "$R" $C_RISK)"

MERGED_REFS="$TEST_TMPDIR/merged-refs.txt"
printf 'feat-stranded\n' >"$MERGED_REFS"
OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers --merged-refs-file "$MERGED_REFS")"
R="$(row "$OUT" "wt-stranded")"
assert_eq "merged head ref reclassifies landed=no as superseded" \
  "superseded" "$(col "$R" $C_RISK)"

R="$(row "$OUT" "$(basename "$W")")"
assert_eq "HEAD at origin/main proves landed by ancestry" "yes" "$(col "$R" $C_LANDED)"
assert_eq "HEAD at origin/main uses method ancestor" "ancestor" "$(col "$R" $C_METHOD)"
assert_eq "HEAD at origin/main is risk=landed" "landed" "$(col "$R" $C_RISK)"

WT_PUSHED="$TEST_TMPDIR/wt-pushed-unmerged"
git -C "$W" worktree add -q -b feat-pushed "$WT_PUSHED" main >/dev/null 2>&1
commit_in "$WT_PUSHED" pushed.txt "pushed only" "add pushed.txt"
git -C "$WT_PUSHED" push -q -u origin feat-pushed >/dev/null 2>&1
OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-pushed-unmerged")"
assert_eq "pushed unmerged branch has zero unpushed" "0" "$(col "$R" $C_UNPUSHED)"
assert_eq "pushed unmerged branch skips landed verdict" "n/a" "$(col "$R" $C_LANDED)"
assert_eq "pushed unmerged branch is ok" "ok" "$(col "$R" $C_RISK)"

W="$(mkfixture)" || exit 2
WT_DEL="$TEST_TMPDIR/wt-delete-only"
commit_in "$W" doomed.txt "keep
remove" "base adds doomed.txt"
git -C "$W" push -q origin main >/dev/null 2>&1
git -C "$W" worktree add -q -b feat-delete-only "$WT_DEL" main >/dev/null 2>&1
commit_in "$WT_DEL" doomed.txt "keep" "branch deletes a line the base still has"

OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-delete-only")"
assert_eq "a delete-only branch is NOT landed" "no" "$(col "$R" $C_LANDED)"
assert_eq "a delete-only branch is STRANDED" "STRANDED" "$(col "$R" $C_RISK)"

W="$(mkfixture)" || exit 2
WT_BEHIND="$TEST_TMPDIR/wt-behind"
git -C "$W" worktree add -q -b feat-behind "$WT_BEHIND" main >/dev/null 2>&1
commit_in "$WT_BEHIND" shared.txt "line1
line2" "branch adds shared.txt"
commit_in "$W" shared.txt "line1
line2
line3
line4" "base takes it and adds more"
git -C "$W" push -q origin main >/dev/null 2>&1

OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-behind")"
assert_eq "merely-behind is not claimed landed without proof" "no" "$(col "$R" $C_LANDED)"
assert_eq "and the method names the test that produced it" "two-dot" "$(col "$R" $C_METHOD)"

W="$(mkfixture)" || exit 2
WT_WS="$TEST_TMPDIR/wt-whitespace"
commit_in "$W" ws.txt "x" "base seeds ws.txt"
git -C "$W" push -q origin main >/dev/null 2>&1
git -C "$W" worktree add -q -b feat-whitespace "$WT_WS" main >/dev/null 2>&1
commit_in "$WT_WS" ws.txt "a b" "branch writes spaced content"
commit_in "$W" ws.txt "ab" "base writes unspaced content"
git -C "$W" push -q origin main >/dev/null 2>&1

OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-whitespace")"
assert_eq "a whitespace-only difference is not landed" "no" "$(col "$R" $C_LANDED)"

W="$(mkfixture)" || exit 2
WT_PATHS="$TEST_TMPDIR/wt-odd-paths"
git -C "$W" worktree add -q -b feat-odd-paths "$WT_PATHS" main >/dev/null 2>&1
printf 'unique content\n' >"$WT_PATHS/café.txt"
printf 'unique content\n' >"$WT_PATHS/star[1].txt"
git -C "$WT_PATHS" add -A >/dev/null 2>&1
git -C "$WT_PATHS" commit -qm "branch adds oddly-named files" >/dev/null 2>&1

OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-odd-paths")"
assert_eq "a non-ASCII path does not defeat the fallback" "no" "$(col "$R" $C_LANDED)"
assert_eq "and the row is STRANDED, not landed" "STRANDED" "$(col "$R" $C_RISK)"
assert_not_contains "the verdict is not the vacuous empty-match one" \
  "$(col "$R" $C_METHOD)" "two-dot-empty"

W="$(mkfixture)" || exit 2
WT_EMPTY="$TEST_TMPDIR/wt-empty-commit"
git -C "$W" worktree add -q -b feat-empty "$WT_EMPTY" main >/dev/null 2>&1
commit_in "$WT_EMPTY" e.txt "content" "branch adds content"
git -C "$WT_EMPTY" commit -q --allow-empty -m "marker" >/dev/null 2>&1
git -C "$W" merge --squash feat-empty >/dev/null 2>&1
git -C "$W" commit -qm "squash feat-empty" >/dev/null 2>&1
git -C "$W" push -q origin main >/dev/null 2>&1

OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-empty-commit")"
assert_eq "an empty commit makes the id set incomplete, so no verdict" "?" "$(col "$R" $C_LANDED)"
assert_contains "and the reason names the incompleteness" \
  "$(col "$R" $C_REASON)" "patchid-set-incomplete"

W="$(mkfixture)" || exit 2
git -C "$W" checkout -q -b sideA main >/dev/null 2>&1
commit_in "$W" a.txt "a" "A"
git -C "$W" checkout -q -b sideB main >/dev/null 2>&1
commit_in "$W" b.txt "b" "B"
git -C "$W" checkout -q -b crossA sideA >/dev/null 2>&1
git -C "$W" merge -q --no-edit sideB >/dev/null 2>&1
git -C "$W" checkout -q -b crossB sideB >/dev/null 2>&1
git -C "$W" merge -q --no-edit sideA >/dev/null 2>&1
git -C "$W" checkout -q main >/dev/null 2>&1
git -C "$W" branch -f main crossA >/dev/null 2>&1
git -C "$W" push -q -f origin main >/dev/null 2>&1
WT_CROSS="$TEST_TMPDIR/wt-crisscross"
git -C "$W" worktree add -q "$WT_CROSS" crossB >/dev/null 2>&1
commit_in "$WT_CROSS" unique.txt "only here" "branch-only work"

OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-crisscross")"
if [[ "$(col "$R" $C_LANDED)" == "yes" ]]; then
  fail "a criss-cross history never yields an affirmative verdict" "no or ?" "yes"
else
  pass "a criss-cross history never yields an affirmative verdict"
fi

W="$(mkfixture)" || exit 2
WT_EOL="$TEST_TMPDIR/wt-eol"
git -C "$W" worktree add -q -b feat-eol "$WT_EOL" main >/dev/null 2>&1
printf 'alpha\nbeta\n' >"$WT_EOL/eol.txt"
git -C "$WT_EOL" add eol.txt >/dev/null 2>&1
git -C "$WT_EOL" commit -qm "branch adds eol.txt with LF" >/dev/null 2>&1
printf 'alpha\r\nbeta\r\n' >"$W/eol.txt"
git -C "$W" add eol.txt >/dev/null 2>&1
git -C "$W" commit -qm "base adds eol.txt with CRLF" >/dev/null 2>&1
git -C "$W" push -q origin main >/dev/null 2>&1

OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-eol")"
assert_eq "an EOL-only difference is reported unproven, not landed" "no" "$(col "$R" $C_LANDED)"

W="$(mkfixture)" || exit 2
WT_DETACHED="$TEST_TMPDIR/wt-detached"
git -C "$W" worktree add -q --detach "$WT_DETACHED" main >/dev/null 2>&1
commit_in "$WT_DETACHED" detached-work.txt "no branch holds this" "detached commit"

OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-detached")"
assert_eq "detached HEAD is reported as such" "(detached)" "$(col "$R" $C_BRANCH)"
assert_eq "detached HEAD reports THIS worktree's own commit" "1" "$(col "$R" $C_UNPUSHED)"
assert_eq "detached HEAD with unlanded work is STRANDED" "STRANDED" "$(col "$R" $C_RISK)"

WT_PEER="$TEST_TMPDIR/wt-peer"
DETACHED_OID="$(git -C "$WT_DETACHED" rev-parse HEAD)"
git -C "$W" worktree add -q --detach "$WT_PEER" "$DETACHED_OID" >/dev/null 2>&1
OUT="$(bash "$ENGINE" --repo-dir "$W")"
R="$(row "$OUT" "wt-detached")"
assert_contains "peer worktree holding the same commits is named" \
  "$(col "$R" $C_PEERS)" "wt-peer"

HUSK="$W/husk-dir"
mkdir -p "$HUSK"
OUT="$(bash "$ENGINE" --worktree "$HUSK" --no-peers)"
R="$(row "$OUT" "husk-dir")"
assert_eq "a directory inside a repo is not a worktree root" "notgit" "$(col "$R" $C_RISK)"
assert_contains "notgit says why the naive probe is wrong" \
  "$(col "$R" $C_REASON)" "not-a-worktree-root"

case "$(uname -s 2>/dev/null || true)" in
  MINGW* | MSYS* | CYGWIN*)
    HUSK_WIN="$(bash "$ENGINE" --path-key "$HUSK")"
    OUT="$(bash "$ENGINE" --worktree "$HUSK_WIN" --no-peers)"
    R="$(row "$OUT" "husk-dir")"
    assert_eq "notgit holds in the Windows drive-form spelling too" \
      "notgit" "$(col "$R" $C_RISK)"
    ;;
  *)
    skip_case "Windows-form path pair — single path spelling on this platform"
    ;;
esac

BARE_HUB="$(mktemp -d "$TEST_TMPDIR/hubXXXXXX")/hub.bare" || exit 2
git init -q --bare -b main "$BARE_HUB" >/dev/null 2>&1
OUT="$(bash "$ENGINE" --repo-dir "$BARE_HUB" --no-peers)"
R="$(row "$OUT" "hub.bare")"
assert_eq "a bare hub is reported as bare, not UNKNOWN" "bare" "$(col "$R" $C_RISK)"
assert_eq "a bare hub has no landed verdict to give" "n/a" "$(col "$R" $C_LANDED)"

OUT="$(bash "$ENGINE" --worktree "$TEST_TMPDIR/does-not-exist" --no-peers)"
R="$(row "$OUT" "does-not-exist")"
assert_eq "an absent path is notgit, never silently omitted" "notgit" "$(col "$R" $C_RISK)"

notgit_head=""
notgit_risk=""
notgit_reason=""
# shellcheck disable=SC2034
while IFS=$'\t' read -r f_path f_branch f_head f_unpushed f_landed f_method f_base \
  f_inprogress f_staged f_unstaged f_conflicted f_untracked f_peers f_risk f_reason; do
  [[ "$f_path" == *does-not-exist* ]] || continue
  notgit_head="$f_head"
  notgit_risk="$f_risk"
  notgit_reason="$f_reason"
done < <(printf '%s\n' "$OUT" | tail -n +2)
assert_eq "a head-less row emits '-', never an empty field" "-" "$notgit_head"
assert_eq "notgit risk lands in the risk column under IFS-tab read" "notgit" "$notgit_risk"
assert_eq "notgit reason lands in the reason column under IFS-tab read" \
  "path-absent" "$notgit_reason"

BARE_HUB2="$(mktemp -d "$TEST_TMPDIR/hub2XXXXXX")/hub2.bare" || exit 2
git init -q --bare -b main "$BARE_HUB2" >/dev/null 2>&1
OUT="$(bash "$ENGINE" --repo-dir "$BARE_HUB2" --no-peers)"
bare_head=""
bare_risk=""
# shellcheck disable=SC2034  # same full-contract read as the notgit case above.
while IFS=$'\t' read -r f_path f_branch f_head f_unpushed f_landed f_method f_base \
  f_inprogress f_staged f_unstaged f_conflicted f_untracked f_peers f_risk f_reason; do
  [[ "$f_path" == *hub2.bare* ]] || continue
  bare_head="$f_head"
  bare_risk="$f_risk"
done < <(printf '%s\n' "$OUT" | tail -n +2)
assert_eq "a bare hub's head column is '-'" "-" "$bare_head"
assert_eq "bare risk lands in the risk column under IFS-tab read" "bare" "$bare_risk"

NOREMOTE="$(mktemp -d "$TEST_TMPDIR/noremoteXXXXXX")" || exit 2
git -C "$NOREMOTE" init -q -b main >/dev/null 2>&1
set_fixture_identity "$NOREMOTE"
commit_in "$NOREMOTE" seed.txt "seed" "init"
OUT="$(bash "$ENGINE" --repo-dir "$NOREMOTE" --no-peers)"
R="$(row "$OUT" "$(basename "$NOREMOTE")")"
assert_eq "no resolvable base yields ? and never no" "?" "$(col "$R" $C_LANDED)"
assert_eq "no resolvable base is UNKNOWN, which a guard treats as stranded" \
  "UNKNOWN" "$(col "$R" $C_RISK)"
assert_contains "the degradation carries a reason" "$(col "$R" $C_REASON)" "no-base-ref"

W="$(mkfixture)" || exit 2
WT_MERGE="$TEST_TMPDIR/wt-merge"
git -C "$W" worktree add -q -b feat-merge "$WT_MERGE" main >/dev/null 2>&1
commit_in "$WT_MERGE" conflict.txt "branch side" "branch edits conflict.txt"
commit_in "$W" conflict.txt "base side" "base edits conflict.txt"
git -C "$W" push -q origin main >/dev/null 2>&1
git -C "$WT_MERGE" merge origin/main >/dev/null 2>&1 || true

OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-merge")"
assert_eq "a paused merge is reported as in progress" "merge" "$(col "$R" $C_INPROGRESS)"
assert_eq "the conflicted files are counted apart from the staged tree" \
  "1" "$(col "$R" $C_CONFLICTED)"
assert_contains "the reason says the staged tree is recomputable" \
  "$(col "$R" $C_REASON)" "recomputable"
assert_contains "the reason says the operation's transient state dies with the directory" \
  "$(col "$R" $C_REASON)" "dies with the directory"

(
  LANDED_WORK_LIB=1
  export LANDED_WORK_LIB
  # shellcheck source=/dev/null
  . "$ENGINE"
  assert_row_count 3 3 || exit 1
  assert_row_count 3 2
  rc=$?
  [[ "$rc" -eq 5 ]]
) >/dev/null 2>&1
assert_exit "the row-count assertion fails with exit 5 on a short list" 0 "$?"

TRUNC_ERR="$(
  (
    LANDED_WORK_LIB=1
    export LANDED_WORK_LIB
    # shellcheck source=/dev/null
    . "$ENGINE"
    assert_row_count 3 2
  ) 2>&1 >/dev/null
)"
assert_contains "the short list says how short it was" "$TRUNC_ERR" "enumerated 3"

bash "$ENGINE" --repo-dir "$TEST_TMPDIR" --no-peers >/dev/null 2>&1
assert_exit "a non-repository scope is an environment error" 4 "$?"

bash "$ENGINE" --nonsense >/dev/null 2>&1
assert_exit "an unknown flag is a usage error" 2 "$?"

bash "$ENGINE" --help >/dev/null 2>&1
assert_exit "--help exits 0" 0 "$?"

OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
assert_eq "the header names every column" \
  "path	branch	head	unpushed	landed	method	base	inprogress	staged	unstaged	conflicted	untracked	peers	risk	reason" \
  "$(printf '%s' "$OUT" | head -n 1)"

R="$(row "$OUT" "$(basename "$W")")"
unset _p _b _h _u _l _m _base _ip _st _un _cf _ut _pe _risk _reason
IFS=$'\t' read -r _p _b _h _u _l _m _base _ip _st _un _cf _ut _pe _risk _reason <<<"$R"
assert_eq "a tab-splitting consumer lands on the risk column" "landed" "$_risk"
assert_contains "and on the reason column" "$_reason" "nothing-unpushed"
assert_not_contains "no field is empty" "	$R	" "		"

EXPECTED_ROWS="$(git -C "$W" worktree list --porcelain | grep -c '^worktree ')"
ACTUAL_ROWS="$(printf '%s\n' "$OUT" | tail -n +2 | grep -c .)"
assert_eq "one row per registered worktree" "$EXPECTED_ROWS" "$ACTUAL_ROWS"

W="$(mkfixture)" || exit 2
WT_MARKER="$TEST_TMPDIR/wt-marker"
git -C "$W" worktree add -q -b feat-marker "$WT_MARKER" main >/dev/null 2>&1
MARKER_GD="$(git -C "$WT_MARKER" rev-parse --absolute-git-dir)"
for marker in rebase-merge/:rebase rebase-apply/:rebase CHERRY_PICK_HEAD:cherry-pick REVERT_HEAD:revert; do
  marker_path="$MARKER_GD/${marker%%:*}"
  if [[ "$marker_path" == */ ]]; then mkdir "$marker_path"; else : >"$marker_path"; fi
  OUT="$(bash "$ENGINE" --worktree "$WT_MARKER" --no-peers)"
  assert_eq "${marker%%:*} is reported as ${marker#*:} in progress" "${marker#*:}" \
    "$(col "$(row "$OUT" "wt-marker")" $C_INPROGRESS)"
  rm -rf -- "${marker_path%/}"
done

W="$(mkfixture)" || exit 2
WT_BISECT="$TEST_TMPDIR/wt-bisect"
git -C "$W" worktree add -q -b feat-bisect "$WT_BISECT" main >/dev/null 2>&1
git -C "$WT_BISECT" bisect start >/dev/null 2>&1
OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-bisect")"
assert_eq "a bisect in progress is probed" "bisect" "$(col "$R" $C_INPROGRESS)"
assert_eq "a bisect in progress is risk=in-progress, never ok" \
  "in-progress" "$(col "$R" $C_RISK)"
git -C "$WT_BISECT" bisect reset >/dev/null 2>&1

W="$(mkfixture)" || exit 2
WT_OP="$TEST_TMPDIR/wt-inprog-landed"
git -C "$W" worktree add -q -b feat-inprog "$WT_OP" main >/dev/null 2>&1
commit_in "$WT_OP" ip.txt "landed content" "add ip.txt"
commit_in "$W" unrelated.txt "unrelated" "unrelated on main"
git -C "$W" push -q origin main >/dev/null 2>&1
commit_in "$W" ip.txt "landed content" "add ip.txt on main"
git -C "$W" push -q origin main >/dev/null 2>&1
commit_in "$W" extra.txt "extra" "extra on main"
git -C "$W" push -q origin main >/dev/null 2>&1
git -C "$WT_OP" fetch -q origin >/dev/null 2>&1
git -C "$WT_OP" merge --no-ff --no-commit origin/main >/dev/null 2>&1
OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-inprog-landed")"
assert_eq "fixture sanity: the unpushed commit is landed" "yes" "$(col "$R" $C_LANDED)"
assert_eq "fixture sanity: a merge is mid-flight" "merge" "$(col "$R" $C_INPROGRESS)"
assert_eq "in-progress outranks landed" "in-progress" "$(col "$R" $C_RISK)"

[[ $FAILED -eq 0 ]] || exit 1
