#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/worktree-reap.sh plugins/source-control/scripts/lib/worktree-cleanup-ops.sh plugins/source-control/scripts/lib/worktree-recovery-unregistered.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
# shellcheck source=worktree-reap-test-roots.sh
source "$SCRIPT_DIR/worktree-reap-test-roots.sh"

: >"$STALE_LOG"
OUT="$(
  GIT_CONFIG_GLOBAL="$GCFG" GIT_CONFIG_NOSYSTEM=1 \
    CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_SCRIPTS="$WRAP_SCRIPTS" \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
    WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --dry-run --no-log --no-pr-proof 2>&1
)"
assert_exit "dry-run exits 0" 0 "$?"
assert_eq "dry-run preserves a deleted upstream's tracking ref" "1" \
  "$(git -C "$REPO" for-each-ref --format=1 refs/remotes/origin/feat/dirty-untracked)"
RUN_DRY="$(latest_run)"
assert_contains "dry-run discovers root1 and includeIf root2" "$OUT" "$(physical_dir "$ROOT2")"
assert_contains "dry-run proposes --no-track FF worktree 1" "$OUT" "would remove $WT1_PHYS"
assert_contains "dry-run counts the project-scope plugin record" "$OUT" "leaves 1 project-scope plugin record(s)"
assert_contains "dry-run keeps a landed worktree holding a local-scope plugin record" "$OUT" "skip local-plugin-records $WT_LOCAL_PHYS"
assert_eq "record: a local-scope plugin record keeps the worktree" "keep local-plugin-records kept" \
  "$(row "$RUN_DRY" /root1/wt-local)"
assert_contains "dry-run proposes worktree under includeIf root2" "$OUT" "would remove $(physical_dir "$ROOT2/wt-chez")"
assert_contains "dry-run skips detached HEAD cleanly" "$OUT" "detached=1"
assert_contains "dry-run skips untracked-dirty worktree" "$OUT" "skip dirty"
assert_contains "dry-run routes a carried worktree with no manifest to review" "$OUT" "skip no-manifest"
assert_contains "dry-run skips reasonless lock as live-lock" "$OUT" "skip live-lock"
assert_eq "dry-run: 4 locked candidates (3 stale + 1 reasonless) make exactly 1 stale --batch call (vs 4 in old reap.sh)" \
  "1" "$(wc -l <"$STALE_LOG" | tr -d ' ')"
assert_contains "dry-run stale call uses --batch" "$(cat "$STALE_LOG")" "stale --batch"

: >"$STALE_LOG"
OUT_LIVE="$(
  GIT_CONFIG_GLOBAL="$GCFG" GIT_CONFIG_NOSYSTEM=1 \
    CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_SCRIPTS="$WRAP_SCRIPTS" \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
    WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --no-log --no-pr-proof 2>&1
)"
assert_exit "live reap exits 0" 0 "$?"
assert_dir_absent "live reap removed wt-notrack-1" "$ROOT1/wt-notrack-1"
assert_dir_absent "live reap removed wt-notrack-2" "$ROOT1/wt-notrack-2"
assert_dir_absent "live reap removed wt-notrack-3" "$ROOT1/wt-notrack-3"
assert_dir_absent "live reap removed includeIf root2 wt-chez" "$ROOT2/wt-chez"
assert_dir_exists "live reap kept detached worktree" "$ROOT1/wt-detached"
assert_dir_exists "live reap kept untracked-dirty worktree" "$ROOT1/wt-dirty"
assert_dir_exists "live reap kept carried-file-diff worktree" "$ROOT1/wt-carried"
assert_dir_exists "live reap kept reasonless-locked worktree" "$ROOT1/wt-reasonless"
assert_contains "live reap reports 4 removed worktrees" "$OUT_LIVE" "removed 4 worktrees"
assert_dir_exists "live reap kept the worktree holding a local-scope plugin record" "$ROOT1/wt-local"
assert_contains "live reap reaps the project-scope plugin record" "$OUT_LIVE" "reaped its 1 project-scope plugin record(s)"
assert_not_contains "a local-scope record is never reaped from a recreated path" "$(cat "$REAP_LOG")" "$WT_LOCAL_PHYS"
assert_contains "the records are reaped from a recreated path after the worktree goes" "$(cat "$REAP_LOG")" "reap-orphaned-plugin-records.sh --remove-on-failure $WT1_PHYS absent"
assert_not_contains "the records are not reaped while the worktree still stands" "$(cat "$REAP_LOG")" "reap-project-plugin-records.sh"
assert_contains "a stale record the next session start recreates is reaped" "$(cat "$REAP_LOG")" "reap-orphaned-plugin-records.sh --remove-on-failure $ROOT1_PHYS/gone-eligible"
assert_not_contains "a plugin not held at user scope is not reaped" "$(cat "$REAP_LOG")" "gone-unheld"
assert_contains "a plugin not held at user scope is reported" "$OUT_LIVE" "stale plugin records kept for $ROOT1_PHYS/gone-unheld"
assert_not_contains "a path under no worktree root is left alone" "$(cat "$REAP_LOG")" "no-root"
assert_eq "live reap: 1 batch call + 3 survivor pre-unlock re-checks = 4 calls (not 2*4=8)" \
  "4" "$(wc -l <"$STALE_LOG" | tr -d ' ')"

assert_eq "record: dry run writes one line per examined worktree (9)" "9" "$(wt_lines "$RUN_DRY")"
assert_eq "record: dry run records 4 would-remove outcomes" "4" \
  "$(jq -s '[.[] | select(.outcome == "would-remove")] | length' "$RUN_DRY")"
assert_eq "record: a carried worktree with no manifest is review" "review no-manifest kept" "$(row "$RUN_DRY" /wt-carried)"
assert_eq "record: a no-manifest row records its held-file age" "number" \
  "$(jq -rs '.[] | select(.type == "worktree" and (.path | endswith("/wt-carried"))) | .facts["worktree-held-files"].held_age_days | tonumber | type' "$RUN_DRY")"

assert_eq "record: the run line closes the file" "run" "$(tail -n 1 "$RUN_DRY" | jq -r .type)"

REPORT_OUT="$(bash "$REAP" --report "$RUN_DRY" 2>&1)"
assert_eq "record: report verdict counts equal the record's" \
  "verdicts: $(jq -rs '[.[] | select(.type == "worktree")] | group_by(.verdict) | map("\(.[0].verdict)=\(length)") | join(" ")' "$RUN_DRY")" \
  "$(printf '%s\n' "$REPORT_OUT" | head -n 1)"
assert_contains "record: report keeps the closing total wording" "$REPORT_OUT" "would remove 4 worktrees"

shim="$(win_shim CYGWIN_NT-10.0-26100 '')"
WIN_REPORT="$(reap_env env PATH="$shim:$PATH" bash "$REAP" --report "$RUN_DRY" 2>&1)"
assert_contains "Windows bash: --report still prints a run's report" "$WIN_REPORT" "would remove 4 worktrees"

all_parse=yes
for f in "$RUNS"/*.jsonl; do
  jq -s . "$f" >/dev/null 2>&1 || all_parse="no: $f"
done
assert_eq "record: every run file parses as JSON lines" "yes" "$all_parse"

[[ $FAILED -eq 0 ]] || exit 1
