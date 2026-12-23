# shellcheck shell=bash

guard::git_dir_to() {
  local __gd_git="$2/.git" __gd_line
  if [[ -d "$__gd_git" ]]; then
    printf -v "$1" '%s' "$__gd_git"
    return 0
  fi
  [[ -f "$__gd_git" ]] || return 1
  IFS= read -r __gd_line <"$__gd_git" || return 1
  __gd_line=${__gd_line%$'\r'}
  [[ "$__gd_line" == 'gitdir:'* ]] || return 1
  __gd_line=${__gd_line#gitdir:}
  __gd_line=${__gd_line#"${__gd_line%%[![:space:]]*}"}
  if [[ "$__gd_line" != /* && "$__gd_line" != [A-Za-z]:[/\\]* ]]; then
    __gd_line="$2/$__gd_line"
  fi
  printf -v "$1" '%s' "$__gd_line"
}
