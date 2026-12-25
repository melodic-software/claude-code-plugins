# shellcheck shell=bash
# shellcheck disable=SC2154 # false-positive: TOOL_NAME, JUDGING_EMPTY, BNV_UNKNOWN_PART and HOOK_INSTALL_FIX come from the files that source this one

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

archive_opt_check() {
  local letter="$1" takes="$2" a="$3" next="$4"
  case "$a" in
    --dir*=* | --cd=* | --one-t*=*) write_dir_target --blanket "${a#*=}" ;;
    -C | --dir* | --cd) write_dir_target --blanket "$next" ;;
    -[!-]*)
      if [[ "$a" =~ ^-[^$letter$takes-]*$letter(.+)$ ]]; then
        write_dir_target --blanket "${BASH_REMATCH[1]}"
      elif [[ "$a" =~ ^-[A-Za-z]*$letter$ ]]; then
        write_dir_target --blanket "$next"
      fi
      ;;
    *) return 1 ;;
  esac
  return 0
}

# https://www.gnu.org/software/tar/manual/html_section/Styles.html
archive_check() {
  local cmd="$1" a i v
  local -a args=("${@:2}") vals=()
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
    archive_opt_check "$letter" "$takes" "$a" "${args[i + 1]-}" && continue
    if [[ "$a" == *'$'* && "$TOOL_NAME" != PowerShell ]] && ((! JUDGING_EMPTY)) && source_scope; then
      if known_targets_to vals "$a"; then
        for v in "${vals[@]}"; do
          [[ -n "$v" ]] || continue
          if [[ "$v" == *"$BNV_UNKNOWN_PART"* ]]; then
            ! names_hooks_or_config || block "hooks-dir-write" \
              "BLOCKED: this command passes $a to $cmd, which may name a destination folder inside a git directory. $HOOK_INSTALL_FIX"
            continue
          fi
          archive_opt_check "$letter" "$takes" "$v" "${args[i + 1]-}" || true
        done
      elif names_hooks_or_config; then
        block "hooks-dir-write" \
          "BLOCKED: this command passes $a to $cmd, which may name a destination folder inside a git directory. $HOOK_INSTALL_FIX"
      fi
    fi
  done
}
