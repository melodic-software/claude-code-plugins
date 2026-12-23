#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
RELEASE="$SCRIPT_DIR/worktree-review-release.sh"
VERDICTS="$XDG_STATE_HOME/worktree-reap/verdicts"

IFS=$'\t' read -r REPO _ORIGIN < <(mkrepo_with_origin) || exit 2
ROOT="$(cd "$TEST_TMPDIR" && pwd -P)/root-own"
mkdir -p "$ROOT"
for n in rel nover moved unk draft rls; do
  git -C "$REPO" worktree add -q --no-track -b "feat/own-$n" "$ROOT/wt-$n" origin/main >/dev/null 2>&1
  commit_at "$ROOT/wt-$n" "$n.txt" "$n" "$n" "$OLD_TS"
  touch -d "@$OLD_TS" "$ROOT/wt-$n/.git"
done
JUDGE="$TEST_TMPDIR/judge-keep"
cat >"$JUDGE" <<EOF
#!/usr/bin/env bash
cat >/dev/null
jq -c '.structured_output = {"verdict":"keep","keep_reason":"needs-owner","why":"PR closed unmerged","evidence":["gh pr list: 7 CLOSED"]}' \
  "$SCRIPT_DIR/fixtures/worktree-review-lane/judge-result-release.json"
EOF
chmod +x "$JUDGE"
run_reap --root "$ROOT" --dry-run --no-cache >/dev/null
CLAUDE_CONFIG_DIR="$CFG" WORKTREE_REVIEW_JUDGE="$JUDGE" WORKTREE_REAP_NOW="$((NOW_TS - 60))" \
  bash "$SCRIPT_DIR/worktree-review-lane.sh" --cap 10 >/dev/null 2>&1

sha() { if command -v sha256sum >/dev/null 2>&1; then sha256sum; else shasum -a 256; fi | cut -d ' ' -f 1; }
vfile() { printf '%s/%s.json' "$VERDICTS" "$(printf '%s' "$ROOT/wt-$1" | sha)"; }
edit_verdict() { jq -c "$2" "$(vfile "$1")" >"$(vfile "$1").tmp" && mv -- "$(vfile "$1").tmp" "$(vfile "$1")"; }
release() { WORKTREE_REAP_NOW="$NOW_TS" bash "$RELEASE" "$@" 2>&1; }
sum_of() { sha <"$(vfile "$1")"; }

assert_eq "setup: the lane kept every row as needs-owner" "keep needs-owner stranded" \
  "$(jq -r '"\(.verdict) \(.keep_reason) \(.reason)"' "$(vfile rel)")"
rm -f -- "$(vfile nover)"
commit_at "$ROOT/wt-moved" later.txt later "after the verdict" "$OLD_TS"
edit_verdict unk '.reason = "unknown-work"'
edit_verdict draft '.keep_reason = "held-draft"'
edit_verdict rls '.verdict = "release" | .keep_reason = ""'

REL_KEY="$(jq -r .key "$(vfile rel)")"
OUT="$(release "$ROOT/wt-rel" --why "owner: abandoned, PR 7 closed on purpose")"
assert_exit "release: an owner-settled keep is released" 0 "$?"
assert_contains "release: the script names the released path" "$OUT" "$ROOT/wt-rel"
assert_eq "release: the verdict is release with the key unchanged and no keep reason" "release $REL_KEY  stranded" \
  "$(jq -r '"\(.verdict) \(.key) \(.keep_reason) \(.reason)"' "$(vfile rel)")"
assert_eq "release: the owner's decision is the why" "owner: abandoned, PR 7 closed on purpose" \
  "$(jq -r .why "$(vfile rel)")"
assert_eq "release: the lane's evidence is kept and the owner's decision is appended" \
  '["gh pr list: 7 CLOSED","owner release: owner: abandoned, PR 7 closed on purpose"]' "$(jq -c .evidence "$(vfile rel)")"
assert_eq "release: the verdict is dated now" "$NOW_TS" "$(jq -r .epoch "$(vfile rel)")"
assert_dir_exists "release: the script removes nothing" "$ROOT/wt-rel"

declare -A SUM=()
for n in moved unk draft rls; do SUM[$n]="$(sum_of "$n")"; done
OUT="$(release "$ROOT/wt-nover" --why x)"
assert_exit "refuse: a path with no verdict" 1 "$?"
assert_contains "refuse: no verdict is named" "$OUT" "no review verdict"
assert_eq "refuse: no verdict file is written for it" "absent" "$([[ -e "$(vfile nover)" ]] && printf present || printf absent)"
OUT="$(release "$ROOT/wt-moved" --why x)"
assert_exit "refuse: a verdict whose key no longer matches" 1 "$?"
assert_contains "refuse: the key mismatch is named" "$OUT" "no longer matches"
assert_eq "refuse: the stale verdict is unchanged" "${SUM[moved]}" "$(sum_of moved)"
OUT="$(release "$ROOT/wt-unk" --why x)"
assert_exit "refuse: an unknown-work row" 1 "$?"
assert_contains "refuse: the unknown-work reason is named" "$OUT" "unknown-work"
assert_eq "refuse: the unknown-work verdict is unchanged" "${SUM[unk]}" "$(sum_of unk)"
OUT="$(release "$ROOT/wt-draft" --why x)"
assert_exit "refuse: a keep that is not owner-settled" 1 "$?"
assert_contains "refuse: the keep reason is named" "$OUT" "held-draft"
assert_eq "refuse: the held-draft verdict is unchanged" "${SUM[draft]}" "$(sum_of draft)"
OUT="$(release "$ROOT/wt-rls" --why x)"
assert_exit "refuse: a verdict that is not a keep" 1 "$?"
assert_contains "refuse: the verdict is named" "$OUT" "has verdict release"
assert_eq "refuse: the release verdict is unchanged" "${SUM[rls]}" "$(sum_of rls)"
OUT="$(release "$ROOT/wt-gone" --why x)"
assert_exit "refuse: a path that is not a worktree" 1 "$?"
OUT="$(release "$ROOT/wt-draft")"
assert_exit "usage: the owner's decision text is required" 2 "$?"
OUT="$(release "$ROOT/wt-draft" --why "")"
assert_exit "usage: an empty decision text is refused" 2 "$?"

RUN="$(run_reap --root "$ROOT" --no-cache)"
assert_eq "reap: the released row is removed as released" "remove released removed" "$(row "$RUN" /wt-rel)"
assert_dir_absent "reap: the released worktree is gone" "$ROOT/wt-rel"
assert_eq "reap: the refused rows stay in review" "review stranded kept|review stranded kept|review stranded kept" \
  "$(row "$RUN" /wt-nover)|$(row "$RUN" /wt-draft)|$(row "$RUN" /wt-moved)"

[[ $FAILED -eq 0 ]] || exit 1
printf 'all tests passed\n'
