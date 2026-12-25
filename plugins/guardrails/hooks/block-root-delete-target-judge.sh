# shellcheck shell=bash

[[ -n "${_RDT_MOD_JUDGE_LOADED:-}" ]] && return 0
_RDT_MOD_JUDGE_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

rdt_add_pair() {
  local p="$1" mode="$2" last="" key
  [[ "$mode" == leaf && "${wtm:-0}" == 1 ]] && mode=whole
  if [[ "$mode" == leaf ]]; then
    last="${p##*/}"
    rdt_parent_to p "$p"
  else
    [[ -z "$p" ]] && p=/
    [[ "$p" =~ ^[A-Za-z]:$ ]] && p="$p/"
  fi
  key="$mode|$p|$last|$3|${5:-}|${wtm:-0}|${mvs:-0}|${pq:-0}"
  [[ -n "${tseen[$key]+x}" ]] && return 0
  tseen["$key"]=1
  tp+=("$p")
  tn+=("$last")
  if [[ "$mode" == deep ]]; then td+=(1); else td+=(0); fi
  te+=("$3")
  tw+=("$4")
  tg+=("${5:-}")
  tx+=("${wtm:-0}")
  tf+=("${mvs:-0}")
  tq+=("${pq:-0}")
  ((${#tp[@]} > MAX_TARGETS)) && rdt_block "too-many-targets"
  return 0
}

rdt_add_literal() {
  local t rc=0
  rdt_place_to t "$1" 3 || rc=$?
  ((rc == 2)) && rdt_block "unplaceable" "'$2'"
  ((rc == 0)) || return 0
  rdt_add_pair "$t" "$RDT_PL_MODE" "" "$2"
}

rdt_csv_paths_to() {
  local -n __cp_out="$1"
  local __cp_rest="$2," __cp_c
  __cp_out=()
  while [[ -n "$__cp_rest" ]]; do
    __cp_c="${__cp_rest%%,*}"
    __cp_rest="${__cp_rest#*,}"
    [[ "$__cp_c" != *[$'\n\r']* ]] || continue
    __cp_c="${__cp_c#"${__cp_c%%[![:space:]]*}"}"
    __cp_c="${__cp_c%"${__cp_c##*[![:space:]]}"}"
    __cp_out+=("${__cp_c//\\//}")
  done
}

rdt_named_target() {
  local p="$1" pat="${2:-${4:-}}"
  if [[ -n "$pat" ]]; then rdt_join_to p "$1" "$pat"; fi
  printf "'%s' (the operand '%s')" "$p" "$3"
  [[ -z "$2" ]] || printf ", entries of '%s'" "$1"
}

rdt_named_temp_globs() {
  local k n=${#tp[@]} c t m wtm=0 mvs=0 pq=0
  for ((k = 0; k < n; k++)); do
    [[ -n "${tg[k]}" ]] || continue
    ((td[k] == 0 && tx[k] == 0)) || continue
    rdt_fixed_start "${tg[k]}" "${tq[k]}" || continue
    rdt_canon_to c "${RDT_WMAP[${targets[k]}]}"
    rdt_named_temp_root "$c" || continue
    rdt_deadline
    rdt_enum_entries "${targets[k]}" "${tg[k]}"
    for m in ${RDT_LINKS[@]+"${RDT_LINKS[@]}"}; do rdt_add_pair "$m" leaf "" "${tw[k]}"; done
    named[k]=1
  done
  ((${#tp[@]} > n)) || return 0
  rdt_resolve_all "${tp[@]:n}"
  for ((k = n; k < ${#tp[@]}; k++)); do
    rdt_join_to t "${RDT_RES[${tp[k]}]}" "${tn[k]}"
    targets[k]="$t"
  done
  rdt_winmap_all "${targets[@]:n}"
}

# shellcheck disable=SC2034 # false-positive: RDT_HOMEC and RDT_DOTS are read by judge-tree.sh
rdt_judge_pending() {
  ((RDT_LN_N == 0)) || rdt_ln_follow
  local np=${#RDT_P_TEXT[@]}
  ((np)) || return 0
  ((RDT_ORIGIN_OVERFLOW)) && rdt_block "too-many-origins"
  local k m no unk cdp t p sp c rc mode enum full slash abs glob base g t2 word lastc e gp wtm wtany=0 mvs=0 pq=0
  local -a ms=() tp=() tn=() td=() te=() tw=() tg=() tx=() tf=() tq=() gl=()
  local -A tseen=()
  for ((k = 0; k < np; k++)); do
    rdt_deadline
    word="${RDT_P_TEXT[k]}"
    pq=${RDT_P_Q[k]:-0}
    wtm="${RDT_P_WT[k]:-0}"
    ((wtm)) && wtany=1
    [[ -z "${RDT_P_WTN[k]:-}" ]] || continue
    rc=0
    rdt_place_to t "$word" "${RDT_P_Q[k]}" || rc=$?
    ((rc == 2)) && rdt_block "unplaceable" "'$word'"
    ((rc == 0)) || continue
    word="${RDT_P_AS[k]:-$word}"
    if ((RDT_P_SUB[k])); then
      no=${#RDT_ORIGINS[@]}
      unk=$rdt_cd_unknown
      cdp=$rdt_cd_refuse
    else
      no=${RDT_P_NORIG[k]}
      unk=${RDT_P_UNK[k]}
      cdp=${RDT_P_REF[k]}
    fi
    ms=()
    if [[ -n "${RDT_P_HERE[k]}" ]]; then
      cdp=0
      for m in ${RDT_P_HERE[k]}; do
        if [[ "$m" == '!' ]]; then cdp=1; else ms+=("$m"); fi
      done
    else
      for ((m = 0; m < no; m++)); do ms+=("$m"); done
    fi
    if ((RDT_PL_ABS == 0)); then
      ((cdp)) && rdt_block "unplaceable" "'$word' (after a cd this guard cannot follow to one directory: CDPATH is set, its glob matched no directory or several, or it names ~name or a \`..\` after a glob)"
      ((unk)) && continue
    fi
    mode="$RDT_PL_MODE"
    enum="$RDT_PL_ENUM"
    full="$RDT_PL_FULL"
    slash="$RDT_PL_SLASH"
    abs="$RDT_PL_ABS"
    glob="$RDT_PL_GLOB"
    mvs=0
    [[ "${RDT_P_MV[k]:-0}$glob$mode" == 10leaf ]] && mvs=1
    for m in ${ms[@]+"${ms[@]}"}; do
      if ((abs)); then p="$t"; else rdt_join_to p "${RDT_ORIGINS[m]}" "$t"; fi
      if ((glob)); then
        if ((abs)); then t2="$full"; else rdt_join_to t2 "${RDT_ORIGINS[m]}" "$full"; fi
        ((slash)) && t2+=/
        rdt_add_literal "$t2" "$word"
      fi
      if [[ "$mode" != deep ]]; then
        gp=""
        ((glob)) && gp="${full##*/}"
        rdt_add_pair "$p" "$mode" "$enum" "$word" "$gp"
        continue
      fi
      base=""
      ((abs)) || base="${RDT_ORIGINS[m]}"
      rdt_glob_dirs "$base" "${full%/*}"
      gl=(${RDT_GLOB[@]+"${RDT_GLOB[@]}"})
      if ((${#gl[@]} == 0)); then
        rdt_add_pair "$p" deep "" "$word"
        continue
      fi
      lastc="${full##*/}"
      for g in "${gl[@]}"; do
        if [[ "$lastc" == *[*?[]* ]]; then
          e=""
          ((slash)) && e="$lastc"
          rdt_add_pair "$g" whole "$e" "$word" "$lastc"
        else
          t2="$g/$lastc"
          ((slash)) && t2+=/
          rdt_add_literal "$t2" "$word"
        fi
      done
    done
  done
  mvs=0
  pq=0
  ((${#tp[@]} || wtany)) || return 0

  sp=""
  rdt_read_scratchpad_to sp
  sp="${sp//\\//}"
  rdt_is_abs "$sp" || sp=""
  hook::_temp_root_candidates --no-drive
  local -a temps=()
  for c in ${_HOOK_TEMP_CANDS[@]+"${_HOOK_TEMP_CANDS[@]}"}; do temps+=("${c//\\//}"); done
  local tree=""
  rdt_tree_to tree "${RDT_ORIGINS[0]}"
  rdt_deadline
  local -a listed=() allow=() pdir=() pname=() sdir=() sname=()
  local home="${HOME:-}" roots="${CLAUDE_PLUGIN_OPTION_BLOCK_ROOT_DELETE_TARGET_ALLOWED_ROOTS:-}" x pfx sfx
  home="${home//\\//}"
  if ! rdt_is_abs "$home" || rdt_is_unc "$home"; then roots=""; fi
  rdt_csv_paths_to listed "$roots"
  for c in ${listed[@]+"${listed[@]}"}; do
    pfx=""
    sfx=""
    if [[ "$c" == */?*'*' ]]; then
      pfx="${c##*/}"
      pfx="${pfx%'*'}"
      c="${c%/*}"
      [[ -n "$pfx" && "$pfx" != *[*?[]* ]] || continue
    elif [[ "$c" == */'*'/?* ]]; then
      sfx="${c##*/}"
      c="${c%/*}"
      c="${c%/'*'}"
      [[ "$sfx" != *[*?[]* && "$sfx" != . && "$sfx" != .. ]] || continue
    fi
    x="${c//[^\/]/}"
    [[ -n "$c" && "$c" != *[$'\n\r*?[']* && "/$c/" != */../* ]] || continue
    ((${#c} + ${#pfx} + ${#sfx} <= MAX_OPERAND_LEN && ${#x} <= MAX_OPERAND_DEPTH)) || continue
    if ! rdt_is_abs "$c" || rdt_is_unc "$c"; then continue; fi
    ((RDT_WIN)) || [[ ! "$c" =~ ^[A-Za-z]: ]] || continue
    if [[ -n "$pfx" ]]; then
      ((RDT_WIN)) && pfx="${pfx,,}"
      pdir+=("$c")
      pname+=("$pfx")
    elif [[ -n "$sfx" ]]; then
      ((RDT_WIN)) && sfx="${sfx,,}"
      sdir+=("$c")
      sname+=("$sfx")
    else
      allow+=("$c")
    fi
  done
  local hcl="" jd="${CLAUDE_JOB_DIR:-}" jsp="" jdc jdr
  if rdt_is_abs "$home" && ! rdt_is_unc "$home"; then hcl="${home%/}/.claude"; fi
  jd="${jd//\\//}"
  hook::_rstrip_slashes_to jd "$jd"
  if [[ -n "$hcl" && -n "$jd" && "$jd" != *[$'\n\r*?[']* && "/$jd/" != */../* && "/$jd/" != */./* ]] &&
    rdt_is_abs "$jd" && ! rdt_is_unc "$jd"; then
    jsp="$jd/tmp"
  else
    jd=""
  fi
  ((${#allow[@]} + ${#pdir[@]} + ${#sdir[@]})) || home=""

  rdt_worktrees "$tree"
  local -a wts=(${RDT_WT[@]+"${RDT_WT[@]}"}) prot=()
  if ((wtany)); then
    wtm=1
    for ((k = 0; k < np; k++)); do
      c="${RDT_P_WTC[k]:-}"
      [[ -n "$c" ]] || continue
      word="${RDT_P_WTN[k]}"
      t=""
      [[ ! -d "$c" ]] || rdt_tree_to t "$c"
      [[ -n "$t$word" ]] || continue
      [[ -n "$t" ]] || rdt_block "unplaceable" "'$word' (a worktree of '$c', where git reports no working tree)"
      rdt_worktrees "$t"
      hook::_rstrip_slashes_to word "$word"
      m=0
      for c in ${RDT_WT[@]+"${RDT_WT[@]}"}; do
        wts+=("$c")
        [[ "$c" != */"$word" ]] || m=$((m + 1))
        [[ -z "$word" || "${c,,}" != */"${word,,}" ]] || rdt_add_pair "$c" whole "" "$word"
      done
      # git takes a name that ends one registered path, else a path: https://git-scm.com/docs/git-worktree
      [[ -z "$word" ]] || ((m == 1 && ${#RDT_WT[@]} < MAX_WORKTREES)) || rdt_add_literal "${RDT_P_TEXT[k]}" "$word"
    done
    for ((k = 0; k < np; k++)); do
      ((${RDT_P_WT[k]:-0})) || continue
      word="${RDT_P_TEXT[k]//\\//}"
      hook::_rstrip_slashes_to word "$word"
      [[ -n "$word" ]] || continue
      g=0
      ((${RDT_P_Q[k]:-0} != 2)) && [[ "$word" == *[*?[]* ]] && g=1
      for c in ${wts[@]+"${wts[@]}"}; do
        # shellcheck disable=SC2053 # false-positive: the operand is meant to glob when g is 1
        if [[ "${c,,}" == "${word,,}" || "${c,,}" == */"${word,,}" ]] ||
          { ((g)) && [[ "${c,,}" == ${word,,} || "${c,,}" == */${word,,} ]]; }; then
          rdt_add_pair "$c" whole "" "${RDT_P_TEXT[k]}"
        fi
      done
    done
  fi
  ((${#tp[@]})) || return 0
  local trees="${CLAUDE_PLUGIN_OPTION_BLOCK_ROOT_DELETE_TARGET_PROTECTED_TREES:-}"
  rdt_csv_paths_to listed "$trees"
  for c in ${listed[@]+"${listed[@]}"}; do
    x="${c//[^\/]/}"
    [[ -n "$c" && "$c" != *[*?[]* && "/$c/" != */../* ]] || continue
    ((${#c} <= MAX_OPERAND_LEN && ${#x} <= MAX_OPERAND_DEPTH)) || continue
    rdt_is_abs "$c" || continue
    ((RDT_WIN)) || [[ ! "$c" =~ ^[A-Za-z]: ]] || continue
    prot+=("$c")
  done

  local -a bases=(${temps[@]+"${temps[@]}"} "$sp" "$jd" "$jsp" "$tree" ${allow[@]+"${allow[@]}"} ${pdir[@]+"${pdir[@]}"}
    ${sdir[@]+"${sdir[@]}"} "$home" ${wts[@]+"${wts[@]}"} "$hcl" ${prot[@]+"${prot[@]}"})
  rdt_resolve_all "${tp[@]}" "${bases[@]}"
  local n0=${#tp[@]} l
  for ((k = 0; k < n0; k++)); do
    [[ -n "${te[k]}" ]] || continue
    rdt_deadline
    rdt_enum_links "${RDT_RES[${tp[k]}]}" "${te[k]}"
    for l in ${RDT_LINKS[@]+"${RDT_LINKS[@]}"}; do
      tp+=("$l")
      tn+=("")
      td+=(0)
      tw+=("${tw[k]}")
      tg+=("")
      tx+=("${tx[k]}")
      tf+=(0)
      tq+=(0)
      ((${#tp[@]} > MAX_TARGETS)) && rdt_block "too-many-targets"
    done
  done
  ((${#tp[@]} > n0)) && rdt_resolve_all "${tp[@]:n0}"
  rdt_deadline
  local -a targets=()
  for ((k = 0; k < ${#tp[@]}; k++)); do
    rdt_join_to p "${RDT_RES[${tp[k]}]}" "${tn[k]}"
    targets[k]="$p"
  done
  local -a others=()
  for c in "${bases[@]}"; do
    [[ -n "$c" ]] && others+=("${RDT_RES[$c]}")
  done
  rdt_winmap_all ${targets[@]+"${targets[@]}"} ${others[@]+"${others[@]}"}
  rdt_deadline
  RDT_TEMPC=()
  for c in ${temps[@]+"${temps[@]}"}; do
    rdt_compared_to t "$c"
    rdt_root_like "$t" || RDT_TEMPC+=("$t")
  done
  RDT_SPC=""
  if [[ -n "$sp" ]]; then
    rdt_compared_to c "$sp"
    for t in ${RDT_TEMPC[@]+"${RDT_TEMPC[@]}"}; do
      [[ "$c" == "$t"/* ]] && RDT_SPC="$c" && break
    done
  fi
  RDT_JSPC=""
  if [[ -n "$jd" ]]; then
    rdt_compared_to jdc "$jd"
    rdt_compared_to c "$jsp"
    rdt_compared_to t "$hcl"
    jdr="${RDT_RES[$jd]}"
    x="${jdc#"$t"/jobs/}"
    [[ "$jdc" == "$t"/jobs/?* && "$x" != */* && "$x" != . && "$x" != .. && "$c" == "$jdc"/tmp && ! -L "$jd" ]] &&
      [[ -O "$jdr" && -f "$jdr/state.json" && ! -L "$jdr/state.json" ]] && rdt_job_session "$jdr/state.json" &&
      RDT_JSPC="$c"
  fi
  RDT_TREEC=""
  if [[ -n "$tree" ]]; then
    rdt_compared_to t "$tree"
    rdt_root_like "$t" || RDT_TREEC="$t"
  fi
  RDT_ALLOWC=()
  RDT_PDIRC=()
  RDT_PNAME=()
  RDT_SDIRC=()
  RDT_SNAME=()
  RDT_HOMEC=""
  if [[ -n "$home" ]]; then
    rdt_compared_to RDT_HOMEC "$home"
    for c in ${allow[@]+"${allow[@]}"}; do
      rdt_allowed_root_to t "$c" && RDT_ALLOWC+=("$t")
    done
    for ((k = 0; k < ${#pdir[@]}; k++)); do
      rdt_allowed_root_to t "${pdir[k]}" || continue
      RDT_PDIRC+=("$t")
      RDT_PNAME+=("${pname[k]}")
    done
    for ((k = 0; k < ${#sdir[@]}; k++)); do
      rdt_allowed_root_to t "${sdir[k]}" || continue
      RDT_SDIRC+=("$t")
      RDT_SNAME+=("${sname[k]}")
    done
  fi
  RDT_PROT_B=()
  RDT_PROT_BW=()
  if [[ -n "$RDT_TREEC" ]]; then
    RDT_PROT_B+=("$RDT_TREEC")
    RDT_PROT_BW+=("the git toplevel of the working directory")
  fi
  for c in ${wts[@]+"${wts[@]}"}; do
    rdt_compared_to t "$c"
    rdt_root_like "$t" && continue
    RDT_PROT_B+=("$t")
    RDT_PROT_BW+=("a worktree root git has registered")
  done
  RDT_PROT_A=()
  RDT_PROT_AW=()
  RDT_PROT_A_HOME=-1
  if [[ -n "$hcl" ]]; then
    rdt_compared_to t "$hcl"
    RDT_PROT_A_HOME=${#RDT_PROT_A[@]}
    RDT_PROT_A+=("$t")
    # shellcheck disable=SC2088 # false-positive: the label names the directory, nothing expands it
    RDT_PROT_AW+=("~/.claude")
  fi
  for c in ${prot[@]+"${prot[@]}"}; do
    rdt_compared_to t "$c"
    { rdt_root_like "$t" || rdt_is_root "${t,,}"; } && continue
    RDT_PROT_A+=("$t")
    RDT_PROT_AW+=("a tree in block_root_delete_target_protected_trees")
  done
  RDT_DOTS=0
  [[ "$TOOL_NAME" == PowerShell ]] && ((RDT_P_PSDOT)) && RDT_DOTS=1
  case "${COMMAND,,}" in
    *dotglob* | *globignore* | *globdots* | *glob_dots*) RDT_DOTS=1 ;;
    *) ;;
  esac
  RDT_CLAUDEC=()
  if [[ "$RDT_SPC" == */scratchpad ]]; then
    t="${RDT_SPC%/*}"
    t="${t%/*}"
    t="${t%/*}"
    [[ "${t##*/}" == claude || "${t##*/}" == claude-?* ]] && RDT_CLAUDEC+=("$t")
  fi
  for t in ${RDT_TEMPC[@]+"${RDT_TEMPC[@]}"}; do
    if ((RDT_WIN)); then RDT_CLAUDEC+=("${t%/}/claude"); else RDT_CLAUDEC+=("${t%/}/claude-$UID"); fi
  done
  local -a named=()
  rdt_named_temp_globs
  for ((k = 0; k < ${#tp[@]}; k++)); do
    rdt_deadline
    p="${RDT_WMAP[${targets[k]}]}"
    rdt_canon_to c "$p"
    if [[ "$c" == */"$RDT_FOUND" ]]; then
      # shellcheck source=block-root-delete-target-own-folders.sh
      source "$_RDT_DIR/block-root-delete-target-own-folders.sh" || exit 70
      rdt_found_by_name
      continue
    fi
    l=0
    [[ -L "${targets[k]}" ]] && l=1
    [[ ! -e "${targets[k]}" && "${tw[k]}" =~ [/\\]\.?$ ]] && l=1
    rdt_protected "$c" "${targets[k]}" "${td[k]}" "${tg[k]}" "$l" "${tx[k]}" &&
      rdt_block "protected-tree" "$(rdt_named_target "$p" "${tg[k]}" "${tw[k]}"), $RDT_PROT"
    ((${named[k]:-0})) && continue
    ((tf[k] && l == 0)) && [[ -f "${targets[k]}" && "/${c,,}/" != */.git/* ]] && continue
    rdt_allowed "$c" "${td[k]}" "$l" || rdt_block "outside-tree" "$(rdt_named_target "$p" "" "${tw[k]}" "${tg[k]}")"
    ((tx[k])) && rdt_worktree_kept "${targets[k]}" &&
      rdt_block "protected-tree" "$(rdt_named_target "$p" "" "${tw[k]}"), $RDT_PROT"
  done
  return 0
}
