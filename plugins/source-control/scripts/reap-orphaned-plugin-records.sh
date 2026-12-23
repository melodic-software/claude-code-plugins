#!/usr/bin/env bash
set -uo pipefail

PROG=${0##*/}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HELPER="$SCRIPT_DIR/reap-project-plugin-records.sh"

usage() {
  cat <<'EOF'
reap-orphaned-plugin-records.sh: reap project-scope plugin records for paths a person confirmed as dead worktrees.

Usage:
  reap-orphaned-plugin-records.sh [--remove-on-failure] [--skip-dry-run] <path> [<path> ...]

  <path>               a confirmed dead worktree path; it must not exist
  --remove-on-failure  when the reap fails, remove the folders this run created instead of
                       leaving them, so an unattended caller finds the path absent and retries
  --skip-dry-run       skip the preview pass and invoke the reap pass directly (for automated callers)

  A path that gains a .git entry during the run (a worktree created there) fails at once: its
  .claude folder and directory are left as they are.

Exit codes:
  0  every path was reaped and its directory removed
  1  a path failed; the path and step are named, later paths are not touched
  2  usage error (no path given, or an unknown flag)
EOF
}

paths=()
remove_on_failure=false
skip_dry_run=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --remove-on-failure)
      remove_on_failure=true
      shift
      ;;
    --skip-dry-run)
      skip_dry_run=true
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    --)
      shift
      paths+=("$@")
      break
      ;;
    -*)
      printf '%s: unknown argument: %s\n' "$PROG" "$1" >&2
      exit 2
      ;;
    *)
      paths+=("$1")
      shift
      ;;
  esac
done

if [[ ${#paths[@]} -eq 0 ]]; then
  printf '%s: at least one path is required\n' "$PROG" >&2
  exit 2
fi

windows_shell=false
case "$(uname -s 2>/dev/null)" in
  MINGW* | MSYS* | CYGWIN*) windows_shell=true ;;
  *) ;;
esac

strip_trailing_separators() {
  local p="$1"
  if [[ "$windows_shell" == "true" ]]; then
    while [[ "$p" == */ || "$p" == *\\ ]] && [[ ${#p} -gt 1 ]]; do p="${p%?}"; done
  else
    while [[ "$p" == */ && ${#p} -gt 1 ]]; do p="${p%?}"; done
  fi
  printf '%s' "$p"
}

total=${#paths[@]}
index=0
start_dir="$PWD"

fail_path() {
  printf 'error: [%s/%s] %s: failed at %s — %s\n' "$index" "$total" "$1" "$2" "$3"
  printf 'error: stopped; %s later path(s) were not touched.\n' "$((total - index))"
}

indent() { sed 's/^/    /'; }

one_line() { printf '%s' "$1" | tr '\r\n' '  '; }

remove_created() {
  rm -rf -- "$path/.claude"
  rmdir -- "$path" 2>/dev/null || return 0
  [[ -n "$top" ]] || return 0
  local dir="$parent"
  while rmdir -- "$dir" 2>/dev/null && [[ "$dir" != "$top" ]]; do dir="$(dirname -- "$dir")"; done
}

guard_worktree() {
  [[ -e "$path/.git" || -L "$path/.git" ]] || return 0
  fail_path "$path" "$1" "a worktree was created at the path during the reap; nothing more is reaped or removed there"
  exit 1
}

run_helper() {
  local step="$1" out rc
  shift
  guard_worktree "$step"
  out="$(bash "$HELPER" --worktree-path "$path" "$@" 2>&1)"
  rc=$?
  if [[ "$rc" -ne 0 ]]; then
    printf '%s\n' "$out" | indent
    guard_worktree "$step"
    if $remove_on_failure; then
      cd -- "$start_dir" && remove_created
      fail_path "$path" "$step" "helper exited $rc; the folders this run created are removed"
      exit 1
    fi
    fail_path "$path" "$step" "helper exited $rc; the directory is left in place"
    exit 1
  fi
  printf '  %s: ok\n' "$step"
  printf '%s\n' "$out" | indent
}

for raw in "${paths[@]}"; do
  index=$((index + 1))
  path="$(strip_trailing_separators "$raw")"
  if [[ -z "$path" ]]; then
    fail_path "$raw" "validate" "empty path"
    exit 1
  fi
  case "$path" in
    /* | [A-Za-z]:[/\\]*) ;;
    *) path="$start_dir/$path" ;;
  esac
  printf '[%s/%s] %s\n' "$index" "$total" "$path"

  parent="$(dirname -- "$path")"
  top=""
  if [[ ! -e "$path" && ! -L "$path" && ! -d "$parent" ]]; then
    top="$parent"
    while [[ ! -d "$(dirname -- "$top")" ]]; do top="$(dirname -- "$top")"; done
    if ! mkerr="$(mkdir -p -- "$parent" 2>&1)"; then
      fail_path "$path" "mkdir parents" "$(one_line "$mkerr")"
      exit 1
    fi
    printf '  mkdir parents: created %s\n' "$top"
  fi

  if ! mkerr="$(mkdir -- "$path" 2>&1)"; then
    detail="$(one_line "$mkerr")"
    [[ -e "$path" || -L "$path" ]] && detail="$detail (the path exists, so it is not reaped)"
    fail_path "$path" "mkdir" "$detail"
    exit 1
  fi
  printf '  mkdir: created\n'

  if ! cd -- "$path"; then
    fail_path "$path" "cd" "could not enter the directory it just created"
    exit 1
  fi

  $skip_dry_run || run_helper "reap --dry-run" --dry-run
  run_helper "reap"

  guard_worktree "rm .claude"
  if ! rm -rf -- "$path/.claude"; then
    fail_path "$path" "rm .claude" "could not remove $path/.claude; the directory is left in place"
    exit 1
  fi

  if ! cd -- "$(dirname -- "$path")"; then
    fail_path "$path" "cd .." "could not leave the directory; it is left in place"
    exit 1
  fi
  if ! rmerr="$(rmdir -- "$path" 2>&1)"; then
    fail_path "$path" "rmdir" "$(one_line "$rmerr")"
    exit 1
  fi
  printf '  rmdir: removed\n'
  if [[ -n "$top" ]]; then
    dir="$parent"
    while :; do
      if ! rmerr="$(rmdir -- "$dir" 2>&1)"; then
        fail_path "$path" "rmdir parents" "$(one_line "$rmerr")"
        exit 1
      fi
      [[ "$dir" == "$top" ]] && break
      dir="$(dirname -- "$dir")"
    done
    printf '  rmdir parents: removed %s\n' "$top"
  fi
  printf 'ok: [%s/%s] %s reaped\n' "$index" "$total" "$path"
done

printf 'ok: %s path(s) reaped.\n' "$total"
exit 0
