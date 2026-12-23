#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/worktree-reap.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
IFS=$'\t' read -r REPO_REL _ORIGIN_REL < <(mkrepo_with_origin) || exit 2
make_release_judge
make_hold_scripts

ROOT_REV="$TEST_TMPDIR/root-rev"
mkdir -p "$ROOT_REV"
for n in gone revoked; do
  git -C "$REPO_REL" worktree add -q --no-track -b "feat/rev-$n" "$ROOT_REV/wt-$n" origin/main >/dev/null 2>&1
  commit_at "$ROOT_REV/wt-$n" "$n.txt" "$n" "$n" "$OLD_TS"
  touch -d "@$OLD_TS" "$ROOT_REV/wt-$n/.git"
done
REV_SCRIPTS="$TEST_TMPDIR/rev-scripts"
REV_COUNT="$TEST_TMPDIR/rev-count"
mkdir -p "$REV_SCRIPTS" "$REV_COUNT"
cp -pR "$HOLD_SCRIPTS"/. "$REV_SCRIPTS/"
cat >"$REV_SCRIPTS/worktree-held-files.sh" <<EOF
#!/usr/bin/env bash
case "\$1" in
  */wt-gone | */wt-revoked)
    printf x >>"$REV_COUNT/\${1##*/}"
    if [[ "\$(wc -c <"$REV_COUNT/\${1##*/}")" -eq 2 ]]; then
      f="$XDG_STATE_HOME/worktree-reap/verdicts/\$(printf '%s' "\$1" | sha256sum | cut -d ' ' -f 1).json"
      case "\$1" in
        */wt-gone) rm -f -- "\$f" ;;
        *) sed 's/"verdict":"release"/"verdict":"keep"/' "\$f" >"\$f.tmp" && mv -- "\$f.tmp" "\$f" ;;
      esac
    fi
    ;;
  */wt-late)
    printf x >>"$REV_COUNT/wt-late"
    [[ "\$(wc -c <"$REV_COUNT/wt-late")" -eq 2 ]] && printf 'late edit\n' >"\$1/app.env"
    ;;
esac
exec bash "$SCRIPT_DIR/worktree-held-files.sh" "\$@"
EOF
run_reap --root "$ROOT_REV" --dry-run --no-cache >/dev/null
lane_judge
RUN_REV="$(WORKTREE_REAP_SCRIPTS="$REV_SCRIPTS" run_reap --root "$ROOT_REV" --no-cache)"
assert_eq "release: a verdict file deleted between the analysis and the removal keeps the row in review" \
  "review stranded kept" "$(row "$RUN_REV" /wt-gone)"
assert_eq "release: a verdict rewritten as keep between the analysis and the removal keeps the row in review" \
  "review stranded kept" "$(row "$RUN_REV" /wt-revoked)"
assert_dir_exists "release: the worktree whose verdict file was deleted mid-run stays on disk" "$ROOT_REV/wt-gone"
assert_dir_exists "release: the worktree whose verdict became keep mid-run stays on disk" "$ROOT_REV/wt-revoked"
assert_eq "release: the revoke stub ran at the removal-time recheck" "0 keep" \
  "$(cat "$XDG_STATE_HOME"/worktree-reap/verdicts/*.json | jq -rs '"\([.[] | select(.path | endswith("/wt-gone"))] | length) \(.[] | select(.path | endswith("/wt-revoked")) | .verdict)"')"

IFS=$'\t' read -r REPO_CAR _ORIGIN_CAR < <(mkrepo_with_origin) || exit 2
printf '*.env\n.work/\n' >"$REPO_CAR/.gitignore"
printf '*.env' >"$REPO_CAR/.worktreeinclude"
git -C "$REPO_CAR" add .gitignore .worktreeinclude
GIT_AUTHOR_DATE="@$OLD_TS +0000" GIT_COMMITTER_DATE="@$OLD_TS +0000" git -C "$REPO_CAR" commit -qm include
git -C "$REPO_CAR" push -q origin main >/dev/null 2>&1
printf 'main-env\n' >"$REPO_CAR/app.env"
ROOT_CAR="$TEST_TMPDIR/root-car"
mkdir -p "$ROOT_CAR"
for n in kept edited late; do
  git -C "$REPO_CAR" worktree add -q --no-track -b "feat/car-$n" "$ROOT_CAR/wt-$n" origin/main >/dev/null 2>&1
  bash "$SCRIPT_DIR/worktree-include.sh" copy --from "$REPO_CAR" --to "$ROOT_CAR/wt-$n" >/dev/null 2>&1
  commit_at "$ROOT_CAR/wt-$n" "$n.txt" "$n" "$n" "$OLD_TS"
  touch -d "@$OLD_TS" "$ROOT_CAR/wt-$n/.git"
  [[ "$n" == late ]] || printf 'worktree-env\n' >"$ROOT_CAR/wt-$n/app.env"
done
run_reap --root "$ROOT_CAR" --dry-run --no-cache >/dev/null
lane_judge
printf 'worktree-env, edited again\n' >"$ROOT_CAR/wt-edited/app.env"
RUN_CAR="$(WORKTREE_REAP_SCRIPTS="$REV_SCRIPTS" run_reap --root "$ROOT_CAR" --no-cache)"
assert_eq "release: a released row whose already-modified carried file is untouched is removed as released" \
  "remove released removed" "$(row "$RUN_CAR" /wt-kept)"
assert_eq "release: editing an already-modified carried file after the verdict keeps the row in review" \
  "review stranded kept stale" "$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-edited"))) | "\(.verdict) \(.reason) \(.outcome) \(.facts["worktree-reap"].release)"' "$RUN_CAR")"
assert_eq "release: the carried edit survives on disk" "worktree-env, edited again" "$(cat "$ROOT_CAR/wt-edited/app.env")"
assert_eq "release: a carried file first edited between the analysis and the removal keeps the row in review" \
  "review stranded kept" "$(row "$RUN_CAR" /wt-late)"
assert_eq "release: the late carried edit survives on disk" "late edit" "$(cat "$ROOT_CAR/wt-late/app.env" 2>/dev/null)"

[[ $FAILED -eq 0 ]] || exit 1
