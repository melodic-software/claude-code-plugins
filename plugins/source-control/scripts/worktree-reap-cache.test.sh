#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/worktree-reap.sh plugins/source-control/scripts/lib/worktree-cleanup-ops.sh plugins/source-control/scripts/lib/worktree-recovery-unregistered.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
CACHE_SCRIPTS="$TEST_TMPDIR/cache-scripts"
LW_LOG="$TEST_TMPDIR/cache-landed-work.log"
mkdir -p "$CACHE_SCRIPTS/lib"
cp -p "$SCRIPT_DIR/lib/worktree-facts.sh" "$SCRIPT_DIR/lib/worktree-claim-stale.sh" "$SCRIPT_DIR/lib/landed-work-parallel.sh" "$CACHE_SCRIPTS/lib/"
cp -p "$SCRIPT_DIR/worktree-root-resolve.sh" "$SCRIPT_DIR/worktree-root-legacy.sh" "$SCRIPT_DIR/worktree-include.sh" \
  "$SCRIPT_DIR/worktree-claim.sh" "$SCRIPT_DIR/worktree-held-files.sh" "$SCRIPT_DIR/reap-stale-plugin-records.sh" "$CACHE_SCRIPTS/"
cat >"$CACHE_SCRIPTS/landed-work.sh" <<EOF
#!/usr/bin/env bash
for a in "\$@"; do [[ "\$a" == */wt-? ]] && printf '%s\n' "\${a##*/}" >>"$LW_LOG"; done
exec bash "$SCRIPT_DIR/landed-work.sh" "\$@"
EOF
: >"$LW_LOG"
IFS=$'\t' read -r REPO_CACHE _ORIGIN_CACHE < <(mkrepo_with_origin) || exit 2
ROOT_CACHE="$TEST_TMPDIR/root-cache"
mkdir -p "$ROOT_CACHE"
for n in a b c; do
  git -C "$REPO_CACHE" worktree add -q --no-track -b "feat/cache-$n" "$ROOT_CACHE/wt-$n" origin/main >/dev/null 2>&1
  [[ "$n" == c ]] || commit_at "$ROOT_CACHE/wt-$n" "$n.txt" "$n" "$n" "$OLD_TS"
  touch -d "@$OLD_TS" "$ROOT_CACHE/wt-$n/.git"
done
printf 'staged\n' >"$ROOT_CACHE/wt-c/new.txt"
git -C "$ROOT_CACHE/wt-c" add new.txt
cache_rows() {
  jq -rs '[.[] | select(.type == "worktree")] | sort_by(.path) | map("\(.path | split("/") | last)=\(.verdict) \(.reason) \(.facts["worktree-reap"].cache // "full")") | join(",")' "$1"
}
lw_seen() { sort "$LW_LOG" | tr '\n' ' '; }

RUN_C1="$(WORKTREE_REAP_SCRIPTS="$CACHE_SCRIPTS" run_reap --root "$ROOT_CACHE" --dry-run)"
assert_eq "cache: the first run checks every worktree in full" \
  "wt-a=review stranded full,wt-b=review stranded full,wt-c=keep dirty full" "$(cache_rows "$RUN_C1")"
: >"$LW_LOG"
RUN_C2="$(WORKTREE_REAP_SCRIPTS="$CACHE_SCRIPTS" run_reap --root "$ROOT_CACHE" --dry-run)"
assert_eq "cache: a second run over unchanged worktrees reuses every verdict" \
  "wt-a=review stranded hit,wt-b=review stranded hit,wt-c=keep dirty hit" "$(cache_rows "$RUN_C2")"
assert_eq "cache: a reused verdict runs no landed-work.sh" "" "$(lw_seen)"
assert_eq "cache: the run line counts the reused verdicts" "3" "$(tail -n 1 "$RUN_C2" | jq -r .cached)"
assert_eq "cache: a reused row names the run file that holds its full facts" "${RUN_C1##*/}" \
  "$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-a"))) | .facts["worktree-reap"].cached_from' "$RUN_C2")"
assert_contains "cache: the report names the reused verdicts" "$(bash "$REAP" --report "$RUN_C2" 2>&1)" "cached verdicts: 3 of 3"
RUN_CFULL="$(WORKTREE_REAP_SCRIPTS="$CACHE_SCRIPTS" run_reap --root "$ROOT_CACHE" --dry-run --no-cache)"
assert_eq "cache: --no-cache reaches the verdicts the cache reused" \
  "$(cache_rows "$RUN_C2" | sed 's/ hit/ full/g')" "$(cache_rows "$RUN_CFULL")"

git -C "$ROOT_CACHE/wt-b" reset -q --soft origin/main
git -C "$ROOT_CACHE/wt-c" rm -q --cached new.txt
rm -f "$ROOT_CACHE/wt-c/new.txt"
: >"$LW_LOG"
RUN_C3="$(WORKTREE_REAP_SCRIPTS="$CACHE_SCRIPTS" run_reap --root "$ROOT_CACHE" --dry-run)"
assert_eq "cache: a moved HEAD or a changed index gets a fresh verdict; an unchanged worktree keeps its cached one" \
  "wt-a=review stranded hit,wt-b=keep dirty full,wt-c=remove landed full" "$(cache_rows "$RUN_C3")"
assert_eq "cache: landed-work.sh runs only for the changed worktrees" "wt-b wt-c " "$(lw_seen)"

git -C "$ROOT_CACHE/wt-a" push -q origin HEAD:main >/dev/null 2>&1
: >"$LW_LOG"
RUN_C4="$(WORKTREE_REAP_SCRIPTS="$CACHE_SCRIPTS" run_reap --root "$ROOT_CACHE" --dry-run)"
assert_eq "cache: a stranded verdict is checked in full once the remote refs change" \
  "wt-a=remove landed full,wt-b=keep dirty hit,wt-c=remove landed full" "$(cache_rows "$RUN_C4")"

: >"$LW_LOG"
CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" WORKTREE_REAP_SCRIPTS="$CACHE_SCRIPTS" \
  WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$((NOW_TS + 8 * 86400))" \
  bash "$REAP" --root "$ROOT_CACHE" --dry-run --no-log --no-pr-proof >/dev/null 2>&1
assert_eq "cache: a verdict older than 7 days is checked in full" \
  "wt-b=keep dirty full" "$(cache_rows "$(latest_run)" | tr ',' '\n' | grep '^wt-b=')"

[[ $FAILED -eq 0 ]] || exit 1
