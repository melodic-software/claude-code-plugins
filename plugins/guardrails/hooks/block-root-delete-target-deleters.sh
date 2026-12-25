# shellcheck shell=bash

[[ -n "${_RDT_MOD_DELETERS_LOADED:-}" ]] && return 0
_RDT_MOD_DELETERS_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

rdt_find_check() {
  local k
  rdt_find_scan "$1"
  ((RDT_FIND_DEL)) || return 0
  rdt_deleter=1
  local -a sw=(${RDT_FIND_SW[@]+"${RDT_FIND_SW[@]}"}) sq=(${RDT_FIND_SQ[@]+"${RDT_FIND_SQ[@]}"})
  for ((k = 0; k < ${#sw[@]}; k++)); do
    rdt_delete_operand "${sw[k]}" "${sq[k]}"
  done
  return 0
}

# shellcheck disable=SC2154 # false-positive: words and n come from rdt_check_segment
rdt_find_roots() {
  while ((k < n)); do
    w="${words[k]}"
    [[ "$w" == -* || "$w" == '(' || "$w" == '!' ]] && break
    sw+=("$w")
    sq+=("${HOOK_SEG_WORD_QUOTED[k]:-0}")
    k=$((k + 1))
  done
}

rdt_outside_git_folder() {
  local name pattern="$1"
  [[ -n "$pattern" && "$pattern" != *[/\$\`\\]* ]] || return 1 # portability-ok: a bash case-pattern bracket of escaped characters, not a GNU grep word boundary
  for name in .git hooks objects refs logs info worktrees modules branches lfs rebase-merge rebase-apply config HEAD index packed-refs description COMMIT_EDITMSG \
    . pack heads tags remotes origin main .work reaped {{0..9},{a..f}}{{0..9},{a..f}}; do
    # shellcheck disable=SC2053 # false-positive: the pattern of -name is meant to glob
    [[ "$name" != $pattern && "${name,,}" != ${pattern,,} ]] || return 1
  done
}

# shellcheck disable=SC2034 # false-positive: RDT_FIND_PATS and RDT_FIND_Z are read by own-folders.sh and bash-feeds.sh
rdt_find_by_name() {
  local j not=0 named=0 every=1 acted=0 depth=0 begun=0 group_not=0 outer_named=0 outer_every=1 p0=0 nonz=0 eoo=0 start="$2" pattern
  local -a pats=()
  while [[ "$start" == ?*/ ]]; do start="${start%/}"; done
  start="${start##*/}"
  RDT_FIND_NAME=""
  RDT_FIND_Z=0
  for ((j = $1 + 1; j < n; j++)); do
    case "${HOOK_SEG_WORD_QUOTED[j]:-0}" in
      0) [[ "${words[j]}" == '{}' || "${words[j]}" != *['{$`']* ]] || return 1 ;;
      1) [[ "${words[j]}" != *['$`']* ]] || return 1 ;;
      *) ;;
    esac
  done
  for ((j = $1 + 1; j < n; j++)); do
    if ((! begun)); then
      case "${words[j]}" in
        -D)
          j=$((j + 1))
          continue
          ;;
        -P | -O* | -- | [!-\(\!]*) continue ;;
        *)
          [[ ! "${words[j]}" =~ ^-[EPXsx]+$ ]] || continue
          begun=1
          ;;
      esac
    fi
    case "${words[j]}" in
      '(')
        ((depth++ == 0)) || return 1
        group_not=$not outer_named=$named outer_every=$every
        not=0 named=0 every=1
        continue
        ;;
      ')')
        ((--depth == 0)) || return 1
        ((named && every && ! group_not)) && outer_named=1
        named=$outer_named every=$outer_every outer_named=0
        ;;
      '!' | -not)
        not=$((! not))
        continue
        ;;
      -o | -or | ,)
        ((named)) || every=0
        named=0
        ;;
      -name | -iname)
        j=$((j + 1))
        pattern="${words[j]-}"
        # shellcheck disable=SC2053 # false-positive: the pattern of -name is meant to glob
        [[ "${start,,}" != ${pattern,,} ]] || return 1
        [[ "${words[j - 1]}" == -name && -z "$RDT_FIND_NAME" ]] && RDT_FIND_NAME="$pattern" || RDT_FIND_NAME=/
        if ((! not)) && rdt_outside_git_folder "$pattern"; then
          named=1
          pats+=("$pattern")
        fi
        ;;
      -delete | -print | -print0 | -ls | -exec | -execdir | -ok | -okdir | -printf)
        ((named || outer_named)) || return 1
        acted=1
        case "${words[j]}" in
          -print0) p0=1 ;;
          -print | -ls) nonz=1 ;;
          -exec* | -ok*)
            [[ "${words[j + 1]-}" =~ (^|/)(rm|rmdir|unlink)(\.exe)?$ ]] || return 1
            eoo=0
            for ((j += 2; j < n; j++)); do
              [[ "${words[j]}" != ';' ]] || break
              [[ "${words[j]}" != '+' || "${words[j - 1]}" != '{}' ]] || break
              if ((eoo == 0)) && [[ "${words[j]}" == '--' ]]; then
                eoo=1
              elif ((eoo == 0)) && [[ "${words[j]}" == -* && "${words[j]}" != --no-preserve-root ]]; then
                :
              else
                [[ "${words[j]}" == '{}' ]] || return 1
              fi
            done
            ((j < n)) || return 1
            ;;
          -printf)
            nonz=1
            j=$((j + 1))
            ;;
          *) ;;
        esac
        ;;
      -path | -ipath | -wholename | -iwholename | -regex | -iregex | -regextype | -lname | -ilname | -samefile | -newer* | -anewer | -cnewer | \
        -type | -xtype | -size | -perm | -user | -group | -uid | -gid | -[amcB]time | -[amcB]min | -used | -links | -inum | -fstype | -context | \
        -flags | -maxdepth | -mindepth)
        j=$((j + 1))
        ;;
      -a | -and | -true | -false | -empty | -executable | -readable | -writable | -nouser | -nogroup | -prune | -quit | -depth | -d | \
        -mount | -xdev | -x | -daystart | -noleaf | -warn | -nowarn | -ignore_readdir_race | -noignore_readdir_race) ;;
      *) return 1 ;;
    esac
    not=0
  done
  ((depth == 0 && (acted || (named && every)))) || return 1
  ((p0 && ! nonz)) && RDT_FIND_Z=1
  RDT_FIND_PATS+=(${pats[@]+"${pats[@]}"})
}

# shellcheck disable=SC2034 # false-positive: RDT_FIND_OUT is read by rdt_feed_class
rdt_find_scan() {
  local k w raw c key del=0 files0=0 follow=0
  local -a sw=() sq=()
  local -A seen=()
  RDT_FIND_OUT=1
  RDT_FIND_Z=0
  for ((k = $1 + 1; k < n; k++)); do
    case "${words[k]}" in
      -delete) del=1 ;;
      -files0-from) files0=1 RDT_FIND_OUT=0 ;;
      -printf | -fprintf | -ls | -fls) RDT_FIND_OUT=0 ;;
      -H | -L | -follow) follow=1 ;;
      -exec | -execdir | -ok | -okdir)
        RDT_FIND_OUT=0
        k=$((k + 1))
        c="${words[k]-}"
        c="${c##*/}"
        c="${c,,}"
        case "${c%.exe}" in
          rm | rmdir | unlink) del=1 ;;
          *) ;;
        esac
        while ((k < n)) && [[ "${words[k]}" != ';' ]] &&
          [[ "${words[k]}" != '+' || "${words[k - 1]}" != '{}' ]]; do
          k=$((k + 1))
        done
        ;;
      *) [[ "${words[k]}" =~ ^-[EHLPXdsx]*[HL] ]] && follow=1 ;;
    esac
  done
  RDT_FIND_DEL=$del

  k=$(($1 + 1))
  while ((k < n)); do
    case "${words[k]}" in
      -H | -L | -P | -O*) k=$((k + 1)) ;;
      -D) k=$((k + 2)) ;;
      --)
        k=$((k + 1))
        break
        ;;
      *) break ;;
    esac
  done
  rdt_find_roots
  if ((${#sw[@]} == 0 && files0 == 0)); then
    sw+=(.)
    sq+=(0)
  fi

  k=$(($1 + 1))
  while ((k < n)); do
    w="${words[k]}"
    if [[ "$w" == -- ]]; then
      k=$((k + 1))
      break
    elif [[ "$w" =~ ^-[EHLPXdsx]*f(.*)$ ]]; then
      if [[ -n "${BASH_REMATCH[1]}" ]]; then
        sw+=("${BASH_REMATCH[1]}")
        sq+=("${HOOK_SEG_WORD_QUOTED[k]:-0}")
        k=$((k + 1))
      else
        if ((k + 1 < n)); then
          sw+=("${words[k + 1]}")
          sq+=("${HOOK_SEG_WORD_QUOTED[k + 1]:-0}")
        fi
        k=$((k + 2))
      fi
    elif [[ "$w" =~ ^-[EHLPXdsx]+$ ]]; then
      k=$((k + 1))
    else
      break
    fi
  done
  rdt_find_roots

  local md_ok=0 md_bad=0 mj
  for ((mj = $1 + 1; mj < n; mj++)); do
    case "${words[mj]}" in
      -D) mj=$((mj + 1)) ;;
      -exec | -execdir | -ok | -okdir)
        while ((mj + 1 < n)); do
          mj=$((mj + 1))
          [[ "${words[mj]}" == ';' || ("${words[mj]}" == '+' && "${words[mj - 1]}" == '{}') ]] && break
        done
        ;;
      -maxdepth)
        if ((mj + 1 < n)) && [[ "${words[mj + 1]}" == 1 ]]; then
          md_ok=1
        else
          md_bad=1
        fi
        mj=$((mj + 1))
        ;;
      *) ;;
    esac
  done

  RDT_FIND_SW=()
  RDT_FIND_RAW=()
  RDT_FIND_SQ=()
  for ((k = 0; k < ${#sw[@]}; k++)); do
    w="${sw[k]}"
    ((follow)) && [[ -n "$w" && "$w" != */ ]] && w+=/
    raw="$w"
    # shellcheck disable=SC1083 # false-positive: the brace is a literal in a bracket pattern
    if ((! follow && ! files0)) && [[ -n "$w" && "$w" != *[\$\`*?[{]* ]] && ! rdt_is_root "$w" && rdt_find_by_name "$1" "$w"; then # portability-ok: a bash case-pattern bracket of escaped characters, not a GNU grep word boundary
      if [[ "${w%/}" =~ ^(/var)?/tmp$ ]] && ((md_ok && ! md_bad)) && [[ "$RDT_FIND_NAME" =~ ^[A-Za-z0-9._*?-]+$ ]]; then
        w="${w%/}/$RDT_FIND_NAME" sq[k]=0
      else
        w="${w%/}/$RDT_FOUND"
      fi
    fi
    key="${sq[k]}|$w"
    [[ -n "${seen[$key]+x}" ]] && continue
    seen[$key]=1
    RDT_FIND_SW+=("$w")
    RDT_FIND_RAW+=("$raw")
    RDT_FIND_SQ+=("${sq[k]}")
  done
  return 0
}

rdt_rsync_check() {
  local k c w pre del=0 rsf=0 eoo=0 last
  local -a op=() tg=()
  for ((k = $1 + 1; k < n; k++)); do
    w="${words[k]}"
    if ((eoo == 0)); then
      case "$w" in
        --)
          eoo=1
          continue
          ;;
        --del | --delete | --delete-*)
          del=1
          continue
          ;;
        --remove-source-files | --remove-sent-files)
          rsf=1
          continue
          ;;
        --*=*) continue ;;
        --?*)
          case "${w#--}" in
            info | debug | stderr | checksum-choice | chmod | chown | rsh | rsync-path | backup-dir | suffix | \
              partial-dir | temp-dir | compare-dest | copy-dest | link-dest | filter | exclude | exclude-from | \
              include | include-from | files-from | log-file | log-file-format | password-file | early-input | \
              max-delete | max-size | min-size | max-alloc | usermap | groupmap | timeout | contimeout | \
              compress-choice | compress-level | compress-threads | skip-compress | copy-as | address | port | \
              sockopts | outbuf | out-format | bwlimit | stop-after | stop-at | write-batch | only-write-batch | \
              read-batch | protocol | iconv | checksum-seed | block-size | remote-option | modify-window | \
              config | dparam | log-format | time-limit | cc | zc | zl | zt)
              k=$((k + 1))
              ;;
            *) ;;
          esac
          continue
          ;;
        -?*)
          for ((c = 1; c < ${#w}; c++)); do
            case "${w:c:1}" in
              [efTBM@])
                ((c + 1 < ${#w})) || k=$((k + 1))
                break
                ;;
              *) ;;
            esac
          done
          continue
          ;;
        *) ;;
      esac
    fi
    op+=("$k")
  done
  ((del || rsf)) || return 0
  rdt_deleter=1
  for k in ${op[@]+"${op[@]}"}; do
    w="${words[k]}"
    ((${HOOK_SEG_WORD_QUOTED[k]:-0} == 2)) && continue
    if [[ "$w" == *['{*?[']* ]]; then
      tg=("${op[@]}")
      break
    fi
  done
  if ((${#tg[@]} == 0)); then
    ((${#op[@]} > 1)) || return 0
    last="${op[${#op[@]} - 1]}"
    ((del)) && tg+=("$last")
    if ((rsf)); then
      for k in "${op[@]}"; do
        ((k == last)) || tg+=("$k")
      done
    fi
  fi
  for k in "${tg[@]}"; do
    w="${words[k]}"
    pre="${w%%:*}"
    if [[ "$w" == rsync://* ]] ||
      [[ "$pre" != "$w" && "$pre" != */* && ${#pre} -ge 2 &&
        "$pre" != *'$'* && "$pre" != *'`'* && "$pre" != *'{'* ]]; then
      continue
    fi
    rdt_delete_operand "$w" "${HOOK_SEG_WORD_QUOTED[k]:-0}"
  done
  return 0
}

rdt_may_split() {
  [[ "${words[$1]}" == *'$@'* || "${words[$1]}" == *'[@]}'* ]] ||
    { ((${HOOK_SEG_WORD_QUOTED[$1]:-0} != 2)) && [[ "${words[$1]}" == *['{*?[$`']* ]]; }
}

# shellcheck disable=SC2088 # false-positive: matching the literal text of the operand
rdt_placed_word() {
  case "$1" in
    '~' | '~/'* | '$HOME' | '$HOME/'* | '${HOME}' | '${HOME}/'*) return 0 ;;
    *) rdt_is_abs "$1" ;;
  esac
}

# shellcheck disable=SC2154 # false-positive: rdt_depth and rdt_in_subst belong to the scanner that calls this, HOOK_BIND_* to hook-bash-parse.sh
rdt_values_placed() {
  local v
  [[ "$TOOL_NAME" != PowerShell && "$1" == *'$'* ]] && ((rdt_depth == 1 && rdt_in_subst == 0 && ${rdt_hd_run:-0} == 0)) || return 1
  rdt_is_source_word "$1" && hook::bash_binding "$1" "$COMMAND" || return 1
  for v in "${HOOK_BIND_VALUES[@]}"; do rdt_placed_word "$v" || return 1; done
}

# shellcheck disable=SC2088,SC2154 # false-positive: matching the literal text of the value; HOOK_BIND_* belong to hook-bash-parse.sh
rdt_selected_folder_to() {
  local __sf_v="${words[$2]-}"
  if ! rdt_placed_word "$__sf_v"; then
    rdt_values_placed "$__sf_v" && ((${#HOOK_BIND_VALUES[@]} == 1)) || return 1
    [[ "$HOOK_BIND_KIND" != mktemp ]] || return 1
    __sf_v="${HOOK_BIND_VALUES[0]}"
  fi
  case "$__sf_v" in
    '~' | '~/'*) __sf_v="$RDT_HOME${__sf_v:1}" ;;
    '$HOME' | '$HOME/'*) __sf_v="$RDT_HOME${__sf_v:5}" ;;
    '${HOME}' | '${HOME}/'*) __sf_v="$RDT_HOME${__sf_v:7}" ;;
    *) ;;
  esac
  [[ "$__sf_v" =~ ^${RDT_LIT_CH}+$ ]] && rdt_is_abs "$__sf_v" || return 1
  printf -v "$1" '%s' "${__sf_v%/}"
}

# shellcheck disable=SC2034 # false-positive: RDT_WTRM, RDT_WTC and RDT_WTN are read by rdt_check_reading in operands.sh
rdt_git_worktree_check() {
  local k w force=0 eoo=0 rel=0 other=0 folder=""
  local -a cs=()
  local -a op=()
  for ((k = 0; k < $1; k++)); do
    case "${words[k]}" in
      GIT_DIR=* | GIT_WORK_TREE=* | GIT_COMMON_DIR=*) rel=1 other=1 ;;
      *) ;;
    esac
  done
  for ((k = $1 + 1; k < n; k++)); do
    w="${words[k]}"
    case "$w" in
      -C) rel=1 k=$((k + 1)) cs+=("$k") ;;
      --git-dir | --work-tree) rel=1 other=1 k=$((k + 1)) ;;
      --git-dir=* | --work-tree=*) rel=1 other=1 ;;
      -c | --namespace | --config-env | --super-prefix | --attr-source) k=$((k + 1)) ;;
      -*) ;;
      *) break ;;
    esac
  done
  [[ "${words[k]-}" == worktree && "${words[k + 1]-}" == remove ]] || return 0
  for ((k = k + 2; k < n; k++)); do
    w="${words[k]}"
    if ((eoo == 0)); then
      case "$w" in
        --)
          eoo=1
          continue
          ;;
        --?*)
          [[ "force" == "${w#--}"* ]] && force=1
          continue
          ;;
        -?*)
          [[ "$w" =~ ^-[A-Za-z]+$ && "$w" == *f* ]] && force=1
          continue
          ;;
        *) ;;
      esac
    fi
    op+=("$k")
  done
  ((force)) || return 0
  rdt_deleter=1
  RDT_WTRM=1
  ((RDT_ARM && (${#RDT_ORIGINS[@]} > 1 || rdt_cd_unknown || rdt_cd_refuse))) && rel=1
  ((RDT_ARM && other == 0 && ${#cs[@]} == 1)) && rdt_selected_folder_to folder "${cs[0]}"
  for k in ${op[@]+"${op[@]}"}; do
    w="${words[k]//\\//}"
    RDT_WTC="$folder"
    if ((rel && RDT_ARM)) && ! rdt_placed_word "$w" && ! rdt_values_placed "${words[k]}"; then
      if [[ -n "$folder" && "$w" =~ ^${RDT_LIT_CH}+$ ]]; then
        RDT_WTN="$w"
        rdt_delete_operand "$folder/$w" 1
        RDT_WTN=""
        continue
      fi
      rdt_block "unplaceable" "'${words[k]}' (a worktree named relative to a repository the command selects)"
    fi
    rdt_delete_operand "${words[k]}" "${HOOK_SEG_WORD_QUOTED[k]:-0}"
  done
  RDT_WTRM=0
  RDT_WTC=""
  return 0
}

rdt_gnu_scan() {
  local k=$1 c w x long letters="$2" eoo=0 take
  shift 2
  RDT_GNU_OP=()
  RDT_GNU_SEEN=""
  for ((k = k + 1; k < n; k++)); do
    w="${words[k]}"
    if ((eoo == 0)); then
      take=0
      case "$w" in
        --)
          eoo=1
          continue
          ;;
        --?*)
          long="${w#--}"
          long="${long%%=*}"
          for x in "$@"; do
            if [[ "${x#?:}" == "$long"* ]]; then
              RDT_GNU_SEEN+="${x%%:*}"
              [[ "$w" == *=* ]] || take=1
              break
            fi
          done
          ;;
        -?*)
          for ((c = 1; c < ${#w}; c++)); do
            x="${w:c:1}"
            if [[ "$letters" == *"$x"* ]]; then
              RDT_GNU_SEEN+="$x"
              ((c + 1 < ${#w})) || take=1
              break
            fi
          done
          ;;
        *)
          RDT_GNU_OP+=("$k")
          continue
          ;;
      esac
      if ((take)); then
        k=$((k + 1))
        ((k < n && ${#RDT_GNU_OP[@]})) && RDT_GNU_OP+=("$k")
      fi
      continue
    fi
    RDT_GNU_OP+=("$k")
  done
  return 0
}

rdt_mv_dest_known() {
  local w="$1" b="$RDT_LIT_NAME"
  if [[ -n "$b" ]] && ((rdt_depth == 1 && rdt_in_subst == 0)); then
    case "$w" in
      "\$$b" | "\$$b"/*) w="${w#"\$$b"}" ;;
      "\${$b}" | "\${$b}"/*) w="${w#"\${$b}"}" ;;
      *) ;;
    esac
  fi
  case "$w" in
    '$HOME' | '$HOME/'*) w="${w#\$HOME}" ;;
    '${HOME}' | '${HOME}/'*) w="${w#\$\{HOME\}}" ;;
    *) ;;
  esac
  [[ "$w" != *['$`']* ]]
}

# shellcheck disable=SC2034 # false-positive: rdt_deleter is read by rdt_segment; RDT_MVSRC is read by rdt_check_reading
rdt_content_check() {
  local k w of=0 src=0
  local -a tg=()
  if [[ "$2" == dd ]]; then
    for ((k = $1 + 1; k < n; k++)); do
      w="${words[k]}"
      [[ "$w" == of=* ]] || continue
      of=1
      case "${w#of=}" in
        /dev/null | /dev/stdout | /dev/stderr) continue ;;
        '')
          rdt_block "empty-operand"
          continue
          ;;
        *) ;;
      esac
      rdt_deleter=1
      rdt_delete_operand "${w#of=}" "${HOOK_SEG_WORD_QUOTED[k]:-0}" of=
    done
    ((of)) || rdt_deleter=1
    return 0
  fi
  rdt_deleter=1
  case "$2" in
    mv) rdt_gnu_scan "$1" tS t:target-directory S:suffix ;;
    truncate) rdt_gnu_scan "$1" rs r:reference s:size ;;
    *) rdt_gnu_scan "$1" ns n:iterations _:random-source s:size ;;
  esac
  tg=(${RDT_GNU_OP[@]+"${RDT_GNU_OP[@]}"})
  if [[ "$2" == mv && "$RDT_GNU_SEEN" != *t* ]] && ((${#tg[@]} > 1 && rdt_fed == 0)); then
    k=$((${#tg[@]} - 1))
    if ! rdt_may_split "${tg[k]}"; then
      rdt_mv_dest_known "${words[tg[k]]}" && src=$k
      unset "tg[k]"
    fi
  fi
  for k in ${tg[@]+"${!tg[@]}"}; do
    ((k < src)) && RDT_MVSRC=1
    rdt_delete_operand "${words[tg[k]]}" "${HOOK_SEG_WORD_QUOTED[tg[k]]:-0}"
    RDT_MVSRC=0
  done
  return 0
}
