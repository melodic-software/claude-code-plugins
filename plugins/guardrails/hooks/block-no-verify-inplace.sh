# shellcheck shell=bash

[[ -n "${_BNV_INPLACE_LOADED:-}" ]] && return 0
_BNV_INPLACE_LOADED=1

# https://www.gnu.org/software/sed/manual/sed.html#Command_002dLine-Options and https://perldoc.perl.org/perlrun
inplace_targets() {
  local cmd="$1" a i vals sl script=0
  local -a args=("${@:2}") files=()
  case "$cmd" in
    sed) vals=efl sl=ef ;;
    perl) vals=eEIM sl=eE ;;
    *) vals=eIr sl=e ;;
  esac
  for ((i = 0; i < ${#args[@]}; i++)); do
    a="${args[i]}"
    case "$a" in
      --expression=* | --file=*) script=1 ;;
      --expression | --file | --line-length)
        [[ "$a" != --line-length ]] && script=1
        ((i++))
        ;;
      --*) ;;
      -[A-Za-z]*)
        if [[ "$a" =~ ^-[A-Za-z]*([$vals])$ ]]; then
          [[ "$sl" == *"${BASH_REMATCH[1]}"* ]] && script=1
          ((i++))
        elif [[ "$a" =~ ^-[^$sl]*[$sl].+$ ]]; then
          script=1
        fi
        ;;
      *) files+=("$a") ;;
    esac
  done
  ((script)) || files=("${files[@]:1}")
  for a in ${files[@]+"${files[@]}"}; do write_target "$a"; done
}

# https://www.gnu.org/software/gawk/manual/html_node/Options.html and https://www.gnu.org/software/gawk/manual/html_node/Extension-Sample-Inplace.html
inplace_awk_targets() {
  local a c value script=0 inplace=0
  while [[ "${1-}" == -?* ]]; do
    a="$1"
    shift
    [[ "$a" != -- ]] || break
    if [[ "$a" == -W* ]]; then
      [[ "$a" != -W ]] || { a="-W${1-}" && shift $(($# > 0)); }
      a="--${a#-W}"
    fi
    if [[ "$a" == --* ]]; then
      case "${a%%=*}" in
        --i*) c=i ;;
        --fil* | --e*) c=f ;;
        --so*) c=e ;;
        --a* | --fie* | --lo*) c=v ;;
        *) continue ;;
      esac
      value="${a#*=}"
      [[ "$a" == *=* ]] || { value="${1-}" && shift $(($# > 0)); }
    else
      [[ "$a" =~ ^-[^FfvEeilZdDLop]*([FfvEeilZdDLop])(.*)$ ]] || continue
      c="${BASH_REMATCH[1]}" value="${BASH_REMATCH[2]}"
      [[ "$c" != [dDLop] ]] || continue
      [[ -n "$value" ]] || { value="${1-}" && shift $(($# > 0)); }
    fi
    case "$c" in
      f | E | i) [[ "${value##*/}" != inplace?(.awk) ]] || inplace=1 ;;
      e) [[ "$value" != *@include*inplace* ]] || inplace=1 ;;
      *) ;;
    esac
    [[ "$c" != [fEe] ]] || script=1
  done
  if ((! script)); then
    [[ "${1-}" != *@include*inplace* ]] || inplace=1
    shift $(($# > 0))
  fi
  ((inplace)) || return 0
  for a; do write_target "$a"; done
}
