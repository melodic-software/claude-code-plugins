#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/worktree-reap.sh plugins/source-control/scripts/lib/worktree-cleanup-ops.sh plugins/source-control/scripts/lib/worktree-recovery-unregistered.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
LOG_STATE="$TEST_TMPDIR/log state"
DEFAULT_LOG="$LOG_STATE/worktree-reap/reap.log"
mkdir -p "$LOG_STATE/worktree-reap"
log_case() {
  LOG_OUT="$(CLAUDE_CONFIG_DIR="$CFG" XDG_STATE_HOME="$LOG_STATE" WORKTREE_REAP_PROC_ROOT="$PROC_OK" \
    bash "$REAP" --root "$TEST_TMPDIR/nonexistent" --no-pr-proof "$@" 2>&1)"
}
printf 'original\n' >"$DEFAULT_LOG"
log_case
assert_exit "default log appends below the threshold" 0 "$?"
assert_eq "appending keeps the original first line" original "$(head -n 1 "$DEFAULT_LOG")"
assert_contains "reap writes a new line" "$(cat "$DEFAULT_LOG")" "no worktree root resolved"
assert_file_absent "small default log stays put" "$DEFAULT_LOG.1"
truncate -s 1048576 "$DEFAULT_LOG"
mkdir -p "$LOG_STATE/bin"
printf '#!/bin/sh\nexit 1\n' >"$LOG_STATE/bin/wc"
chmod +x "$LOG_STATE/bin/wc"
PATH="$LOG_STATE/bin:$PATH" log_case
assert_exit "size read failure stops the reap" 2 "$?"
assert_contains "size read failure identifies the log" "$LOG_OUT" "cannot read log size: $DEFAULT_LOG"
assert_eq "unmeasured log stays intact" 1048576 "$(wc -c <"$DEFAULT_LOG")"
assert_file_absent "size read failure does not rotate" "$DEFAULT_LOG.1"
(
  exec 8>>"$DEFAULT_LOG.lock"
  lock_fd8 || exit 1
  log_case && [[ "$LOG_OUT" == *"another reap run holds"* ]]
)
assert_exit "contending run exits before logging" 0 "$?"
assert_eq "contention leaves active log intact" 1048576 "$(wc -c <"$DEFAULT_LOG")"
log_case --no-log
assert_eq "no-log bypasses rotation and output file" 1048576 "$(wc -c <"$DEFAULT_LOG")"
log_case --dry-run
assert_exit "dry-run succeeds at the threshold" 0 "$?"
assert_eq "dry-run keeps the active log" 1048576 "$(head -c 1048576 "$DEFAULT_LOG" | wc -c | tr -d ' ')"
assert_file_absent "dry-run leaves the prior generation alone" "$DEFAULT_LOG.1"
truncate -s 1048576 "$DEFAULT_LOG"
log_case
assert_exit "exact threshold rotates" 0 "$?"
assert_eq "first generation preserves all bytes" 1048576 "$(wc -c <"$DEFAULT_LOG.1")"
assert_eq "new output goes into a fresh log" "$LOG_OUT" "$(cat "$DEFAULT_LOG")"
truncate -s 1048577 "$DEFAULT_LOG"
log_case
assert_eq "one generation replaces the prior log" 1048577 "$(wc -c <"$DEFAULT_LOG.1")"
assert_file_absent "no older generations accumulate" "$DEFAULT_LOG.2"
mkdir -p "$LOG_STATE/bsd"
cat >"$LOG_STATE/bsd/stat" <<'EOF'
#!/bin/sh
[ "$1" = -f ] && [ "$2" = '%l' ] || exit 1
echo 1
EOF
cat >"$LOG_STATE/bsd/mv" <<'EOF'
#!/bin/sh
case "$1" in *T*) exit 1 ;; esac
exec /bin/mv "$@"
EOF
chmod +x "$LOG_STATE/bsd/stat" "$LOG_STATE/bsd/mv"
truncate -s 1048578 "$DEFAULT_LOG"
PATH="$LOG_STATE/bsd:$PATH" log_case
assert_exit "BSD link count and move flags permit rotation" 0 "$?"
assert_eq "BSD rotation preserves all bytes" 1048578 "$(wc -c <"$DEFAULT_LOG.1")"
rm -f "$DEFAULT_LOG.1"
mkdir "$DEFAULT_LOG.1"
truncate -s 1048576 "$DEFAULT_LOG"
log_case
assert_exit "refuses an archive directory" 2 "$?"
assert_eq "a directory cannot absorb the active log" 1048576 "$(wc -c <"$DEFAULT_LOG")"
rmdir "$DEFAULT_LOG.1"
mkdir "$LOG_STATE/alias"
ln -s "$LOG_STATE/worktree-reap" "$LOG_STATE/alias/worktree-reap"
LOG_STATE="$LOG_STATE/alias" log_case
assert_exit "refuses a linked state directory" 2 "$?"
assert_contains "linked state directory reported" "$LOG_OUT" "refusing unsafe log path"
custom="$LOG_STATE/other.log"
truncate -s 1048576 "$custom"
printf 'keep' >"$custom.1"
log_case --log "$custom"
assert_eq "explicit log preserves the neighboring file" keep "$(cat "$custom.1")"
assert_contains "explicit log still appends" "$(tail -c 200 "$custom" | tr -d '\000')" "no worktree root resolved"
for path in "$DEFAULT_LOG" "$DEFAULT_LOG.1" "$DEFAULT_LOG.lock"; do
  for link in symbolic hard; do
    truncate -s 1048576 "$DEFAULT_LOG"
    rm -f -- "$path"
    if [[ "$link" == symbolic ]]; then ln -s "$custom" "$path"; else ln "$custom" "$path"; fi
    log_case
    assert_exit "refuses $link link at $path" 2 "$?"
    assert_contains "linked path reported" "$LOG_OUT" "refusing unsafe log path"
    rm -f -- "$path"
  done
done

[[ $FAILED -eq 0 ]] || exit 1
