#!/usr/bin/env bash
export WORKTREE_ARCHIVED_REGENERABLE=.work

worktree_flock() {
  if command -v flock >/dev/null 2>&1; then
    flock -n "$1"
  else
    perl -MFcntl=:flock -e 'open(my $fh, ">&=", $ARGV[0]) or exit 2; flock($fh, LOCK_EX | LOCK_NB) or exit 1' "$1" 2>/dev/null
  fi
}
