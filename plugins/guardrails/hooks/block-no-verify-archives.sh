# shellcheck shell=bash

[[ -n "${_BNV_MOD_ARCHIVES_LOADED:-}" ]] && return 0
_BNV_MOD_ARCHIVES_LOADED=1

# https://www.gnu.org/software/tar/manual/html_section/Operations.html
tar_extracts() {
  local a other=0 first=1
  for a; do
    case "$a" in
      --extract | --get) return 0 ;;
      --create | --list | --append | --update | --diff | --compare | --delete | --catenate | --concatenate) other=1 ;;
      --*) ;;
      -*)
        [[ "$a" =~ ^-[A-Za-z0-9]+$ ]] || continue
        [[ "$a" == *x* ]] && return 0
        [[ "$a" == *[ctrudA]* ]] && other=1
        ;;
      *)
        if ((first)) && [[ "$a" =~ ^[A-Za-z]+$ ]]; then
          [[ "$a" == *x* ]] && return 0
          [[ "$a" == *[ctrudA]* ]] && other=1
        fi
        ;;
    esac
    first=0
  done
  ((! other))
}

# https://www.gnu.org/software/tar/manual/html_section/Styles.html
archive_check() {
  local cmd="$1" a i
  local -a args=("${@:2}")
  local letter=C takes=bfFgHIKLNTVX
  if [[ "$cmd" == unzip ]]; then
    letter=d takes=IOPx
  else
    tar_extracts ${args[@]+"${args[@]}"} || return 0
    if [[ "${args[0]-}" =~ ^[A-Za-z0-9]*C[A-Za-z0-9]*$ ]]; then
      a="${args[0]%%C*}"
      a="${a//[!$takes]/}"
      write_dir_target --blanket "${args[${#a} + 1]-}"
    fi
  fi
  for ((i = 0; i < ${#args[@]}; i++)); do
    a="${args[i]}"
    case "$a" in
      --dir*=* | --cd=* | --one-t*=*) write_dir_target --blanket "${a#*=}" ;;
      -C | --dir* | --cd) write_dir_target --blanket "${args[i + 1]-}" ;;
      -[!-]*)
        if [[ "$a" =~ ^-[^$letter$takes-]*$letter(.+)$ ]]; then
          write_dir_target --blanket "${BASH_REMATCH[1]}"
        elif [[ "$a" =~ ^-[A-Za-z]*$letter$ ]]; then
          write_dir_target --blanket "${args[i + 1]-}"
        fi
        ;;
      *) ;;
    esac
  done
}
