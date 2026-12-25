#!/usr/bin/env bash
export WORKTREE_ARCHIVED_REGENERABLE=.work

worktree_flock() {
  if command -v flock >/dev/null 2>&1; then
    flock -n "$1"
  else
    perl -MFcntl=:flock -e 'open(my $fh, ">&=", $ARGV[0]) or exit 2; flock($fh, LOCK_EX | LOCK_NB) or exit 1' "$1" 2>/dev/null
  fi
}

worktree_gitfile_state() {
  local line="" target="" common
  if [[ -f "$1" && ! -L "$1" ]] && IFS= read -r line <"$1" && [[ "$line" == "gitdir: "* ]]; then
    target="${line#gitdir: }"
    target="${target%$'\r'}"
    [[ "$target" == /* || "$target" =~ ^[A-Za-z]:[/\\] ]] || target="${1%/.git}/$target"
  fi
  common="${target%/worktrees/*}"
  if [[ "$target" == */worktrees/* && ! -e "$target" && -f "$common/HEAD" && -d "$common/objects" ]]; then
    printf 'husk'
  else
    printf 'other'
  fi
}
