# shellcheck shell=bash
# shellcheck disable=SC2154 # false-positive: TOOL_NAME, JUDGING_EMPTY, BNV_UNKNOWN_PART, HOOK_INSTALL_FIX, CD_PREFIX, CD_UNKNOWN, SEG_WORDS, HOOK_SEG_WORD_QUOTED and HOOK_SEG_WORD_BARE_EXP come from the files that source this one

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

unzip_read_only() {
  local i a saw_ro=0 saw_pos=0
  local -a uargs=("$@")
  for ((i = 0; i < ${#uargs[@]}; i++)); do
    a="${uargs[i]}"
    case "$a" in
      --* | -?*-* | -*'$'*) return 1 ;;
      -d | -I | -O | -P) ((i++)) ;;
      -x) ;;
      -[!-]*)
        if ((! saw_pos)) && [[ "$a" =~ ^-[^dIOPx-]*[lptvZ] ]]; then
          saw_ro=1
        fi
        ;;
      *) saw_pos=1 ;;
    esac
  done
  ((saw_ro))
}

archive_cd_track() {
  local d="$1" p c
  local -a cur=() resolved=()
  if [[ "$d" == *'$'* ]]; then
    if [[ "$TOOL_NAME" != PowerShell ]] && source_scope; then
      cd_track_var "$d"
    else
      CD_PREFIX="$CD_UNKNOWN"
    fi
  else
    cd_track "$d"
  fi
  if [[ "$CD_PREFIX" == /* && "$CD_PREFIX" != *[\$\`]* && -d "$CD_PREFIX" ]]; then
    p=$(CDPATH='' cd -P -- "$CD_PREFIX" 2>/dev/null && pwd -P) && [[ -n "$p" ]] && CD_PREFIX="$p"
  elif [[ "$CD_PREFIX" == $'\x02'* ]] && source_scope; then
    cd_candidates_to cur
    for c in ${cur[@]+"${cur[@]}"}; do
      if [[ "$c" == /* && "$c" != *"$BNV_UNKNOWN_PART"* && -d "$c" ]] &&
        p=$(CDPATH='' cd -P -- "$c" 2>/dev/null && pwd -P) && [[ -n "$p" ]]; then
        resolved+=("$p")
      else
        resolved+=("$c")
      fi
    done
    cd_set_candidates ${resolved[@]+"${resolved[@]}"}
  fi
}

archive_check_one_top_stem() {
  local stem="${1##*/}"
  while [[ "$stem" =~ ^(.+)\.(tar|t(gz|az|aZ|Z|bz2?|z2|lz|zo|xz|zst)|gz|Z|bz2?|lz(ma)?|lzo|xz|zst)$ ]]; do
    stem="${BASH_REMATCH[1]}"
  done
  write_dir_target --blanket "${stem:-.}"
}

tar_known_compressor() {
  local op="$1" prog
  local re='^[A-Za-z0-9_.-]+([[:space:]]+-[A-Za-z0-9_-]+(=[A-Za-z0-9_-]+)?)*$'
  [[ "$cmd" == bsdtar ]] && return 1
  [[ "$op" =~ $re ]] || return 1
  prog="${op%%[[:space:]]*}"
  case "$prog" in
    zstd | unzstd | pzstd | pigz | unpigz | gzip | gunzip | xz | unxz | pixz | lz4 | unlz4 | bzip2 | bunzip2 | pbzip2 | lbzip2 | lzop | lzma | unlzma | compress | uncompress)
      return 0
      ;;
    *) return 1 ;;
  esac
}

archive_opt_check() {
  local cmd="$1" letter="$2" takes="$3" a="$4" next="$5" dir="" is_cd=0
  ARCHIVE_OPT_CONSUMED=0
  if [[ "$cmd" != unzip ]]; then
    if ((! verbatim_files_from)) && [[ "$a" == -T || "$a" == --files-from || "$a" == --files-from=* || "$a" =~ ^--files([a-z-]*(=.*)?)$ || "$a" =~ ^-[^$letter$takes-]*T ]]; then
      block "hooks-dir-write" \
        "BLOCKED: this command passes $a to $cmd, whose file list may contain directory options (-C/--one-top-level) targeting a git directory. Add --verbatim-files-from before $a or pass explicit paths. $HOOK_INSTALL_FIX"
    elif [[ "$a" == --use-compress-program || ("$a" == --use* && "$a" != *=*) ]]; then
      if ! tar_known_compressor "$next"; then
        block "hooks-dir-write" \
          "BLOCKED: this command passes $a to $cmd, whose compress program operand may execute an arbitrary program. $HOOK_INSTALL_FIX"
      fi
    elif [[ "$a" == --use*=* ]]; then
      if ! tar_known_compressor "${a#*=}"; then
        block "hooks-dir-write" \
          "BLOCKED: this command passes $a to $cmd, whose compress program operand may execute an arbitrary program. $HOOK_INSTALL_FIX"
      fi
    elif { [[ "$cmd" != bsdtar ]] || ((! verbatim_files_from)); } && [[ "$a" == -I || "$a" =~ ^-[^$letter$takes-]*I$ ]]; then
      if ! tar_known_compressor "$next"; then
        block "hooks-dir-write" \
          "BLOCKED: this command passes $a to $cmd, whose compress/file-list operand may execute an arbitrary program or redirect extraction. $HOOK_INSTALL_FIX"
      fi
    elif { [[ "$cmd" != bsdtar ]] || ((! verbatim_files_from)); } && [[ "$a" =~ ^-[^$letter$takes-]*I(.+)$ ]]; then
      if ! tar_known_compressor "${BASH_REMATCH[1]}"; then
        block "hooks-dir-write" \
          "BLOCKED: this command passes $a to $cmd, whose compress/file-list operand may execute an arbitrary program or redirect extraction. $HOOK_INSTALL_FIX"
      fi
    fi
  fi
  case "$a" in
    --one-t*=*)
      dir="${a#*=}"
      [[ "$dir" != /* ]] && one_top_rels+=("$dir")
      ;;
    --one-t*)
      bare_one_top=1
      return 0
      ;;
    --dir*=* | --cd=*) dir="${a#*=}" is_cd=1 ;;
    -C | --dir* | --cd) dir="$next" is_cd=1 ARCHIVE_OPT_CONSUMED=1 ;;
    -[!-]*)
      if [[ "$a" =~ ^-[^$letter$takes-]*$letter(.+)$ ]]; then
        dir="${BASH_REMATCH[1]}" is_cd=1
      elif [[ "$a" =~ ^-[^$letter$takes-]*$letter$ ]]; then
        dir="$next" is_cd=1 ARCHIVE_OPT_CONSUMED=1
      else
        return 1
      fi
      ;;
    *) return 1 ;;
  esac
  write_dir_target --blanket "$dir"
  ((is_cd)) && [[ "$cmd" != unzip ]] && archive_cd_track "$dir"
  return 0
}

archive_var_bound_here() {
  local s="$1" name re='\$\{?([A-Za-z_][A-Za-z0-9_]*)' pos_re='\$\{?([0-9]+|[@*])' eval_re='(^|[^A-Za-z0-9_])eval[[:space:]]' r1 r2
  if [[ "$s" == *'$('* || "$s" == *'`'* || "$s" == *'${!'* || "$s" == *'[@]'* || "$s" =~ $pos_re || "$COMMAND" =~ $eval_re ]]; then
    return 0
  fi
  while [[ "$s" =~ $re ]]; do
    name="${BASH_REMATCH[1]}"
    s="${s#*"${BASH_REMATCH[0]}"}"
    r1="(^|[^A-Za-z0-9_])${name}(\+?=|\[)"
    r2="(^|[^A-Za-z0-9_])(for|select|read|mapfile|readarray|getopts|vared|printf)([[:space:]]+|[[:space:]][^;|&]*[^A-Za-z0-9_])${name}([^A-Za-z0-9_]|$)"
    if [[ "$COMMAND" =~ $r1 || "$COMMAND" =~ $r2 ]]; then
      return 0
    fi
  done
  return 1
}

archive_word_multi_quoted() {
  [[ "$1" == *'$@'* || "$1" == *'${@'* || "$1" == *'[@]'* ]]
}

archive_file_split_check() {
  local af="$1" idx="$2" v seg_idx no_bare=0
  local -a fvals=()
  if [[ "$af" == *'$'* && "$TOOL_NAME" != PowerShell ]] && ((! JUDGING_EMPTY)) && source_scope; then
    if archive_word_multi_quoted "$af"; then
      block "hooks-dir-write" \
        "BLOCKED: this command passes $af to $cmd, which can expand to multiple archive options. Pass a single archive path. $HOOK_INSTALL_FIX"
    fi
    if ((${#SEG_WORDS[@]} == ${#HOOK_SEG_WORD_BARE_EXP[@]} && ${#SEG_WORDS[@]} > ${#args[@]})); then
      seg_idx=$((${#SEG_WORDS[@]} - ${#args[@]} + idx))
      if ((seg_idx >= 0 && seg_idx < ${#HOOK_SEG_WORD_BARE_EXP[@]})) &&
        [[ "${SEG_WORDS[seg_idx]-}" == "${args[idx]-}" && "${HOOK_SEG_WORD_BARE_EXP[seg_idx]}" == 0 ]]; then
        no_bare=1
      fi
    fi
    ((no_bare)) && return 0
    word_only_numeric_vars "$af" && return 0
    if known_targets_to fvals "$af"; then
      for v in "${fvals[@]}"; do
        if [[ "$v" == *[[:space:]]* || "$v" == *"$BNV_UNKNOWN_PART"* ]]; then
          block "hooks-dir-write" \
            "BLOCKED: this command passes unquoted $af to $cmd, which may split into additional archive options. Quote the archive path. $HOOK_INSTALL_FIX"
        fi
      done
    else
      block "hooks-dir-write" \
        "BLOCKED: this command passes unquoted $af to $cmd, which may split into additional archive options. Quote the archive path. $HOOK_INSTALL_FIX"
    fi
  fi
}

# https://www.gnu.org/software/tar/manual/html_section/Styles.html
archive_check() {
  local cmd="$1" a i v CD_PREFIX="$CD_PREFIX" ARCHIVE_OPT_CONSUMED=0 old_skip=0 saw_zip=0 saw_dir=0 bare_one_top=0 verbatim_files_from=0 archive_file=""
  local unzip_pos_count=0 has_unzip_d=0 is_first_zip=0 safe_sole_zip=0 unzip_ro=0 seg_idx=0
  local -a args=("${@:2}") vals=() one_top_rels=()
  local letter=C takes=bfFgHIKLNTVX
  if [[ "$cmd" == unzip ]]; then
    unzip_read_only ${args[@]+"${args[@]}"} && unzip_ro=1
    letter=d takes=IOPx
    for ((i = 0; i < ${#args[@]}; i++)); do
      a="${args[i]}"
      if [[ "$a" == -d ]]; then
        has_unzip_d=1
        [[ "${args[i + 1]-}" != -* ]] && ((i++))
      elif [[ "$a" =~ ^-[^$takes-]*d(.+)$ ]]; then
        has_unzip_d=1
      elif [[ "$a" =~ ^-[^$takes-]*d$ ]]; then
        has_unzip_d=1
        [[ "${args[i + 1]-}" != -* ]] && ((i++))
      elif [[ "$a" =~ ^-[^$takes-]*[$takes]$ ]]; then
        [[ "${args[i + 1]-}" != -* ]] && ((i++))
      elif [[ "$a" != -* ]]; then
        ((unzip_pos_count++))
      fi
    done
  else
    tar_extracts ${args[@]+"${args[@]}"} || return 0
    if [[ "${args[0]-}" =~ ^[A-Za-z0-9]+$ ]]; then
      if [[ "${args[0]}" == *T* ]]; then
        block "hooks-dir-write" \
          "BLOCKED: this command passes ${args[0]} to $cmd, whose file list may contain directory options (-C/--one-top-level) targeting a git directory. Add --verbatim-files-from before -T or pass explicit paths. $HOOK_INSTALL_FIX"
      fi
      if [[ "${args[0]}" == *I* ]]; then
        a="${args[0]%%I*}"
        a="${a//[!$takes$letter]/}"
        if ! tar_known_compressor "${args[${#a} + 1]-}"; then
          block "hooks-dir-write" \
            "BLOCKED: this command passes ${args[0]} to $cmd, whose -I operand may act as a file list with directory options (bsdtar) or an arbitrary compress program. $HOOK_INSTALL_FIX"
        fi
      fi
      a="${args[0]//[!$takes$letter]/}"
      old_skip=$((1 + ${#a}))
      if [[ "${args[0]}" == *f* ]]; then
        a="${args[0]%%f*}"
        a="${a//[!$takes$letter]/}"
        archive_file="${args[${#a} + 1]-}"
        archive_file_split_check "$archive_file" "$((${#a} + 1))"
      fi
      if [[ "${args[0]}" == *C* ]]; then
        a="${args[0]%%C*}"
        a="${a//[!$takes]/}"
        write_dir_target --blanket "${args[${#a} + 1]-}"
        archive_cd_track "${args[${#a} + 1]-}"
        saw_dir=1
      fi
    fi
  fi
  for ((i = 0; i < ${#args[@]}; i++)); do
    a="${args[i]}"
    is_first_zip=0
    safe_sole_zip=0
    if [[ "$cmd" != unzip ]]; then
      if [[ "$a" == --verbatim-files-from || "$a" == --null ]]; then
        verbatim_files_from=1
        continue
      elif [[ "$a" == --no-v* || "$a" == --no-n* ]]; then
        verbatim_files_from=0
        continue
      elif ((verbatim_files_from)); then
        if [[ "$a" == -T || "$a" == --files-from || "$a" =~ ^--files[a-z-]*$ || "$a" =~ ^-[^$takes$letter-]*T$ ]] ||
          { [[ "$cmd" == bsdtar ]] && [[ "$a" == -I || "$a" =~ ^-[^$takes$letter-]*I$ ]]; }; then
          if [[ "${args[i + 1]-}" != -* ]]; then
            archive_file_split_check "${args[i + 1]-}" "$((i + 1))"
            ((i++))
          fi
          continue
        elif [[ "$a" == --files-from=* || "$a" =~ ^--files[a-z-]*= ]]; then
          archive_file_split_check "${a#*=}" "$i"
          continue
        elif [[ "$a" =~ ^-[^$takes$letter-]*T(.+)$ ]] ||
          { [[ "$cmd" == bsdtar ]] && [[ "$a" =~ ^-[^$takes$letter-]*I(.+)$ ]]; }; then
          archive_file_split_check "${BASH_REMATCH[1]}" "$i"
          continue
        fi
      fi
    fi
    if archive_opt_check "$cmd" "$letter" "$takes" "$a" "${args[i + 1]-}"; then
      saw_dir=1
      ((ARCHIVE_OPT_CONSUMED)) && [[ "${args[i + 1]-}" != -* ]] && ((i++))
      continue
    fi
    if [[ "$cmd" != unzip ]]; then
      if [[ "$a" == --file=* ]]; then
        archive_file="${a#*=}"
        archive_file_split_check "$archive_file" "$i"
        continue
      elif [[ "$a" =~ ^-[^$takes$letter-]*f(.+)$ ]]; then
        archive_file="${BASH_REMATCH[1]}"
        archive_file_split_check "$archive_file" "$i"
        continue
      elif [[ "$a" == -f || "$a" == --file || "$a" =~ ^-[^$takes$letter-]*f$ ]]; then
        archive_file="${args[i + 1]-}"
        if [[ "${args[i + 1]-}" != -* ]]; then
          archive_file_split_check "$archive_file" "$((i + 1))"
          ((i++))
        fi
        continue
      fi
    fi
    if ((i < old_skip)); then
      continue
    fi
    if [[ "$cmd" == unzip && "$a" != -* ]] && ((! saw_zip)); then
      saw_zip=1
      is_first_zip=1
    fi
    if [[ "$a" == *'$'* && ("$a" == '$'* || "$a" == -*) && "$TOOL_NAME" != PowerShell ]] && ((! JUDGING_EMPTY)) && source_scope; then
      if ((is_first_zip && unzip_pos_count == 1)) && ! archive_word_multi_quoted "$a"; then
        seg_idx=$((${#SEG_WORDS[@]} - ${#args[@]} + i))
        if ((${#SEG_WORDS[@]} == ${#HOOK_SEG_WORD_QUOTED[@]} && seg_idx >= 0 && seg_idx < ${#HOOK_SEG_WORD_QUOTED[@]})) &&
          [[ "${SEG_WORDS[seg_idx]-}" == "$a" && "${HOOK_SEG_WORD_QUOTED[seg_idx]}" == 2 ]]; then
          safe_sole_zip=1
        elif ((unzip_ro || (! saw_dir && has_unzip_d))) && ! names_hooks_or_config; then
          safe_sole_zip=1
        fi
      fi
      if known_targets_to vals "$a"; then
        for v in "${vals[@]}"; do
          [[ -n "$v" ]] || continue
          if [[ "$v" == *"$BNV_UNKNOWN_PART"* ]]; then
            if [[ "$v" == -* ]] || { ((! safe_sole_zip)) && { ((saw_dir)) || names_hooks_or_config || archive_var_bound_here "$a"; }; }; then
              block "hooks-dir-write" \
                "BLOCKED: this command passes $a to $cmd, which may name a destination folder inside a git directory. $HOOK_INSTALL_FIX"
            fi
            continue
          fi
          archive_opt_check "$cmd" "$letter" "$takes" "$v" "${args[i + 1]-}" || true
        done
      elif [[ "$a" == -* ]] || { ((! safe_sole_zip)) && { ((saw_dir)) || names_hooks_or_config || archive_var_bound_here "$a"; }; }; then
        block "hooks-dir-write" \
          "BLOCKED: this command passes $a to $cmd, which may name a destination folder inside a git directory. $HOOK_INSTALL_FIX"
      fi
    fi
  done
  for v in ${one_top_rels[@]+"${one_top_rels[@]}"}; do
    write_dir_target --blanket "$v"
  done
  if ((bare_one_top)); then
    if [[ -z "$archive_file" || "$archive_file" == *'`'* ]]; then
      block "hooks-dir-write" \
        "BLOCKED: this command uses --one-top-level with an archive name this hook cannot resolve; it may extract into a git directory. $HOOK_INSTALL_FIX"
    elif [[ "$archive_file" == *'$'* ]]; then
      if [[ "$TOOL_NAME" != PowerShell ]] && source_scope && known_targets_to vals "$archive_file"; then
        for v in "${vals[@]}"; do
          if [[ -z "$v" || "$v" == *"$BNV_UNKNOWN_PART"* ]]; then
            block "hooks-dir-write" \
              "BLOCKED: this command uses --one-top-level with an archive name this hook cannot resolve; it may extract into a git directory. $HOOK_INSTALL_FIX"
          fi
          archive_check_one_top_stem "$v"
        done
      else
        block "hooks-dir-write" \
          "BLOCKED: this command uses --one-top-level with an archive name this hook cannot resolve; it may extract into a git directory. $HOOK_INSTALL_FIX"
      fi
    else
      archive_check_one_top_stem "$archive_file"
    fi
  fi
}
