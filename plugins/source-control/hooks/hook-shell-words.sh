# GENERATED from lib/hook-shell-words.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

[[ -n "${_HOOK_UTILS_LOADED:-}" || -n "${_HOOK_SHELL_WORDS_LOADED:-}" ]] && return 0
readonly _HOOK_SHELL_WORDS_LOADED=1
_HOOK_SUDO_BOOL_FLAGS='ABbeEHiKklnNPsSvV'

hook::extract_bash_subject() {
  local __hu_subject
  hook::extract_bash_subject_to __hu_subject "$1" "${2:-}"
  printf '%s' "$__hu_subject"
}

hook::extract_bash_subject_to() {
  local __hu_dest="$1" tool="$2" cmd="${3:-}"
  if [[ "$tool" != "Bash" ]]; then
    printf -v "$__hu_dest" '%s' "$tool"
    return 0
  fi
  cmd="${cmd#"${cmd%%[![:space:]]*}"}"
  local first_token="${cmd%%[[:space:]]*}" __hu_stok=""
  while [[ -n "$cmd" && "$cmd" == *[[:space:]]* ]]; do
    [[ "$first_token" == *[\"\']* ]] && break
    if [[ "$first_token" == *=* ]]; then
      cmd="${cmd#*[[:space:]]}"
      cmd="${cmd#"${cmd%%[![:space:]]*}"}"
      first_token="${cmd%%[[:space:]]*}"
      continue
    fi
    if [[ "${first_token##*/}" == "sudo" ]]; then
      cmd="${cmd#*[[:space:]]}"
      cmd="${cmd#"${cmd%%[![:space:]]*}"}"
      first_token="${cmd%%[[:space:]]*}"
      while [[ -n "$first_token" && "$first_token" == -* ]]; do
        [[ "$first_token" == *[\"\']* ]] && break
        if [[ "$first_token" == "--" ]]; then
          if [[ "$cmd" == *[[:space:]]* ]]; then
            cmd="${cmd#*[[:space:]]}"
            cmd="${cmd#"${cmd%%[![:space:]]*}"}"
            first_token="${cmd%%[[:space:]]*}"
          else
            cmd=""
            first_token=""
          fi
          break
        fi
        __hu_stok="$first_token"
        local __hu_sudo_re="^-[${_HOOK_SUDO_BOOL_FLAGS}](.+)$"
        while [[ "$__hu_stok" =~ $__hu_sudo_re ]]; do __hu_stok="-${BASH_REMATCH[1]}"; done
        if [[ "$cmd" != *[[:space:]]* ]]; then
          cmd=""
          first_token=""
          break
        fi
        cmd="${cmd#*[[:space:]]}"
        cmd="${cmd#"${cmd%%[![:space:]]*}"}"
        case "$__hu_stok" in
          -u | -g | -h | -p | -C | -D | -R | -T | -U | -a | -c | -r | -t | \
            --user | --group | --host | --prompt | --close-from | --chdir | --chroot | \
            --command-timeout | --other-user | --auth-type | --login-class | --role | --type)
            if [[ "$cmd" == *[[:space:]]* ]]; then
              cmd="${cmd#*[[:space:]]}"
              cmd="${cmd#"${cmd%%[![:space:]]*}"}"
            else
              cmd=""
              first_token=""
              break
            fi
            ;;
          *) ;;
        esac
        first_token="${cmd%%[[:space:]]*}"
      done
      continue
    fi
    break
  done
  if [[ "$first_token" != *[\"\']* && ! "$first_token" =~ ^[a-zA-Z_][a-zA-Z0-9_]*(\[.*\])?\+?= ]]; then
    first_token="${first_token##*/}"
    if [[ -n "$first_token" ]]; then
      printf -v "$__hu_dest" 'Bash:%s' "$first_token"
      return 0
    fi
  fi
  printf -v "$__hu_dest" '%s' "$tool"
}

# shellcheck disable=SC2034  # result global is consumed by hook::git_resolve_index
# shellcheck disable=SC1003  # '\' compares a literal backslash char, not a quote escape
hook::env_s_split() {
  local s="$1" i c n=${#1} word="" have=0
  HOOK_ENV_S_WORDS=()
  for ((i = 0; i < n; i++)); do
    c="${s:i:1}"
    case "$c" in
      "'")
        ((i++))
        while ((i < n)) && [[ "${s:i:1}" != "'" ]]; do
          word+="${s:i:1}"
          ((i++))
        done
        have=1
        ;;
      '"')
        ((i++))
        while ((i < n)) && [[ "${s:i:1}" != '"' ]]; do
          [[ "${s:i:1}" == '\' ]] && ((i + 1 < n)) && ((i++))
          word+="${s:i:1}"
          ((i++))
        done
        have=1
        ;;
      '\')
        if ((i + 1 < n)); then
          word+="${s:i+1:1}"
          ((i++))
        fi
        have=1
        ;;
      ' ' | $'\t')
        if ((have)); then
          HOOK_ENV_S_WORDS+=("$word")
          word=""
          have=0
        fi
        ;;
      *)
        word+="$c"
        have=1
        ;;
    esac
  done
  ((have)) && HOOK_ENV_S_WORDS+=("$word")
}

# shellcheck disable=SC2034  # result global is consumed by the sourcing guard
hook::shell_c_operand() {
  local -a w=("$@")
  local n=${#w[@]} i=0 b t has_c=0
  while ((i < n)) && [[ "${w[i]}" == *=* && "${w[i]}" != -* ]]; do ((i++)); done
  ((i < n)) || return 1
  b="${w[i]##*/}"
  b="${b##*\\}"
  t="${b,,}"
  if [[ "${t%.exe}" == wsl ]]; then
    hook::wsl_operand "${w[@]:i+1}"
    return
  fi
  case "${OSTYPE:-}" in
    msys* | cygwin* | win32)
      b="${b,,}"
      b="${b%.exe}"
      ;;
    *) ;;
  esac
  case "$b" in
    bash | sh | zsh | dash | ksh | mksh) ;;
    *) return 1 ;;
  esac
  ((i++))
  while ((i < n)); do
    t="${w[i]}"
    case "$t" in
      --)
        ((i++))
        break
        ;;
      -o | +o | -O | +O | --rcfile | --init-file) ((i += 2)) ;;
      -*)
        [[ "$t" =~ ^-[A-Za-z]+$ && "$t" == *c* ]] && has_c=1
        ((i++))
        ;;
      *) break ;;
    esac
  done
  ((has_c && i < n)) || return 1
  HOOK_SHELL_C_OPERAND="${w[i]}"
  return 0
}

# shellcheck disable=SC1003  # '\' compares a literal backslash char, not a quote escape
# shellcheck disable=SC2034  # result global is consumed by the sourcing guard
hook::wsl_operand() {
  local -a w=("$@")
  local n=${#w[@]} i=0 exec_mode=0 out="" wd enc bs nb k ch
  local guid='^\{?[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}\}?$'
  ((i < n)) && [[ "${w[i]}" =~ $guid ]] && ((++i))
  ((i < n)) && [[ "${w[i]}" == "~" ]] && ((++i))
  while ((i < n)); do
    case "${w[i]}" in
      --)
        ((++i))
        break
        ;;
      -e | --exec)
        exec_mode=1
        ((++i))
        break
        ;;
      --shell-type)
        [[ "${w[i + 1]-}" == none ]] && exec_mode=1
        ((i += 2))
        ;;
      -d | --distribution | --distribution-id | -u | --user | --cd | --parent-console) ((i += 2)) ;;
      -*) ((++i)) ;;
      *) break ;;
    esac
  done
  ((i < n)) || return 1
  if ((exec_mode)); then
    local safe='^[][A-Za-z0-9_./:=+,@%~*?^-]+$'
    for wd in "${w[@]:i}"; do
      if [[ "$wd" =~ $safe ]]; then
        out+="$wd "
      else
        out+="'${wd//\'/\'\\\'\'}' "
      fi
    done
  else
    for wd in "${w[@]:i}"; do
      if [[ -n "$wd" && "$wd" != *[[:space:]\"]* ]]; then
        out+="$wd "
        continue
      fi
      # MSVCRT: backslashes are literal unless they immediately precede a double quote:
      # https://learn.microsoft.com/en-us/cpp/c-language/parsing-c-command-line-arguments
      enc='"'
      nb=0
      for ((k = 0; k < ${#wd}; k++)); do
        ch="${wd:k:1}"
        if [[ "$ch" == '\' ]]; then
          ((++nb))
          continue
        fi
        [[ "$ch" == '"' ]] && nb=$((2 * nb + 1))
        printf -v bs '%*s' "$nb" ''
        enc+="${bs// /\\}$ch"
        nb=0
      done
      printf -v bs '%*s' "$((2 * nb))" ''
      out+="$enc${bs// /\\}\" "
    done
  fi
  HOOK_SHELL_C_OPERAND="${out% }"
  return 0
}

unset HOOK_SHELL_VARS
HOOK_SHELL_VARS_ON=""
# declare -g needs bash 4.2 and -A 4.0; an indexed array would evaluate its subscripts, taken
# from the command, as arithmetic: https://tiswww.case.edu/php/chet/bash/NEWS
if ((BASH_VERSINFO[0] > 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] >= 2))); then
  declare -gA HOOK_SHELL_VARS=()
  HOOK_SHELL_VARS_ON=1
fi

hook::shell_vars_note() {
  [[ -n "$HOOK_SHELL_VARS_ON" ]] || return 0
  local a name val
  if [[ -n "${HOOK_SHELL_VARS_STALE:-}" ]]; then
    for a in "${!HOOK_SHELL_VARS[@]}"; do HOOK_SHELL_VARS[$a]='$'; done
    HOOK_SHELL_VARS_STALE=""
  fi
  case "${1-}" in
    [A-Za-z_]*=*)
      for a in "$@"; do
        [[ "$a" =~ ^[A-Za-z_][A-Za-z0-9_]*\+?= ]] || return 0
      done
      ;;
    export | declare | typeset | local | readonly) shift ;;
    read | unset | mapfile | readarray | getopts | for | select | printf)
      for a in "${@:2}"; do
        [[ "$a" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] && HOOK_SHELL_VARS[$a]='$'
      done
      return 0
      ;;
    eval | source | .)
      HOOK_SHELL_VARS_STALE=1
      return 0
      ;;
    *) return 0 ;;
  esac
  for a in "$@"; do
    name="${a%%=*}"
    [[ "$name" =~ ^[A-Za-z_][A-Za-z0-9_]*\+?$ ]] || continue
    val="${a#*=}"
    if [[ "$a" != *=* || "$name" == *+ || "$val" == *[\$\`\(]* ]] ||
      [[ -n "${HOOK_SHELL_VARS[$name]+x}" && "${HOOK_SHELL_VARS[$name]}" != "$val" ]]; then
      HOOK_SHELL_VARS[${name%+}]='$'
    else
      HOOK_SHELL_VARS[$name]="$val"
    fi
  done
}
