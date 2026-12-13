# shellcheck shell=bash

[[ -n "${_RDT_MOD_JUDGE_LOADED:-}" ]] && return 0
_RDT_MOD_JUDGE_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

# shellcheck disable=SC2034  # the arrays belong to rdt_judge_pending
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
  key="$mode|$p|$last|$3|${5:-}|${wtm:-0}|${mvs:-0}"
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

# shellcheck disable=SC2034  # RDT_HOMEC and RDT_DOTS are read by judge-tree.sh
rdt_judge_pending() {
  local np=${#RDT_P_TEXT[@]}
  ((np)) || return 0
  ((RDT_ORIGIN_OVERFLOW)) && rdt_block "too-many-origins"
  local k m no unk cdp t p sp c rc mode enum full slash abs glob base g t2 word lastc e gp wtm wtany=0 mvs=0
  local -a tp=() tn=() td=() te=() tw=() tg=() tx=() tf=() gl=()
  local -A tseen=()
  for ((k = 0; k < np; k++)); do
    rdt_deadline
    word="${RDT_P_TEXT[k]}"
    wtm="${RDT_P_WT[k]:-0}"
    ((wtm)) && wtany=1
    rc=0
    rdt_place_to t "$word" "${RDT_P_Q[k]}" || rc=$?
    ((rc == 2)) && rdt_block "unplaceable" "'$word'"
    ((rc == 0)) || continue
    if ((RDT_P_SUB[k])); then
      no=${#RDT_ORIGINS[@]}
      unk=$rdt_cd_unknown
      cdp=$rdt_cd_refuse
    else
      no=${RDT_P_NORIG[k]}
      unk=${RDT_P_UNK[k]}
      cdp=${RDT_P_REF[k]}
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
    for ((m = 0; m < no; m++)); do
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
  local -a allow=() pdir=() pname=() sdir=() sname=()
  local home="${HOME:-}" roots="${CLAUDE_PLUGIN_OPTION_BLOCK_ROOT_DELETE_TARGET_ALLOWED_ROOTS:-}" x pfx sfx
  home="${home//\\//}"
  if ! rdt_is_abs "$home" || rdt_is_unc "$home"; then roots=""; fi
  while [[ -n "$roots" ]]; do
    c="${roots%%,*}"
    if [[ "$c" == "$roots" ]]; then roots=""; else roots="${roots#*,}"; fi
    [[ "$c" != *[$'\n\r']* ]] || continue
    c="${c#"${c%%[![:space:]]*}"}"
    c="${c%"${c##*[![:space:]]}"}"
    c="${c//\\//}"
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
  local hcl="" jd="" jsp="${CLAUDE_JOB_DIR:-}"
  if rdt_is_abs "$home" && ! rdt_is_unc "$home"; then hcl="${home%/}/.claude"; fi
  jsp="${jsp//\\//}"
  while [[ "$jsp" == ?*/ ]]; do jsp="${jsp%/}"; done
  if [[ -n "$hcl" && -n "$jsp" && "$jsp" != *[$'\n\r*?[']* && "/$jsp/" != */../* && "/$jsp/" != */./* ]] &&
    rdt_is_abs "$jsp" && ! rdt_is_unc "$jsp"; then
    jd="$jsp"
    jsp+=/tmp
  else
    jsp=""
  fi
  ((${#allow[@]} + ${#pdir[@]} + ${#sdir[@]})) || home=""

  rdt_worktrees "$tree"
  local -a wts=(${RDT_WT[@]+"${RDT_WT[@]}"}) prot=()
  if ((wtany)); then
    wtm=1
    for ((k = 0; k < np; k++)); do
      ((${RDT_P_WT[k]:-0})) || continue
      word="${RDT_P_TEXT[k]//\\//}"
      while [[ "$word" == ?*/ ]]; do word="${word%/}"; done
      [[ -n "$word" ]] || continue
      g=0
      ((${RDT_P_Q[k]:-0} != 2)) && [[ "$word" == *[*?[]* ]] && g=1
      for c in ${wts[@]+"${wts[@]}"}; do
        # shellcheck disable=SC2053  # the operand is meant to glob when g is 1
        if [[ "${c,,}" == "${word,,}" || "${c,,}" == */"${word,,}" ]] ||
          { ((g)) && [[ "${c,,}" == ${word,,} || "${c,,}" == */${word,,} ]]; }; then
          rdt_add_pair "$c" whole "" "${RDT_P_TEXT[k]}"
        fi
      done
    done
  fi
  ((${#tp[@]})) || return 0
  local trees="${CLAUDE_PLUGIN_OPTION_BLOCK_ROOT_DELETE_TARGET_PROTECTED_TREES:-}"
  while [[ -n "$trees" ]]; do
    c="${trees%%,*}"
    if [[ "$c" == "$trees" ]]; then trees=""; else trees="${trees#*,}"; fi
    [[ "$c" != *[$'\n\r']* ]] || continue
    c="${c#"${c%%[![:space:]]*}"}"
    c="${c%"${c##*[![:space:]]}"}"
    c="${c//\\//}"
    x="${c//[^\/]/}"
    [[ -n "$c" && "$c" != *[*?[]* && "/$c/" != */../* ]] || continue
    ((${#c} <= MAX_OPERAND_LEN && ${#x} <= MAX_OPERAND_DEPTH)) || continue
    rdt_is_abs "$c" || continue
    ((RDT_WIN)) || [[ ! "$c" =~ ^[A-Za-z]: ]] || continue
    prot+=("$c")
  done

  rdt_resolve_all ${tp[@]+"${tp[@]}"} ${temps[@]+"${temps[@]}"} "$sp" "$jd" "$jsp" "$tree" ${allow[@]+"${allow[@]}"} ${pdir[@]+"${pdir[@]}"} \
    ${sdir[@]+"${sdir[@]}"} "$home" \
    ${wts[@]+"${wts[@]}"} "$hcl" ${prot[@]+"${prot[@]}"}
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
  for c in ${temps[@]+"${temps[@]}"} "$sp" "$jd" "$jsp" "$tree" ${allow[@]+"${allow[@]}"} ${pdir[@]+"${pdir[@]}"} \
    ${sdir[@]+"${sdir[@]}"} "$home" ${wts[@]+"${wts[@]}"} "$hcl" ${prot[@]+"${prot[@]}"}; do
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
  if [[ -n "$jsp" ]]; then
    # The job directory and its tmp resolve apart: the job must be a direct
    # child of ~/.claude/jobs, and its tmp must stay that same job's tmp, so a
    # tmp linked into another job's scratch grants nothing.
    rdt_compared_to c "$jsp"
    rdt_compared_to p "$jd"
    rdt_compared_to t "$hcl"
    x="${p#"$t"/jobs/}"
    [[ "$p" == "$t"/jobs/?* && "$x" != */* && "$x" != . && "$x" != .. && "$c" == "$p"/tmp ]] && RDT_JSPC="$c"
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
    # shellcheck disable=SC2088  # the label names the directory, nothing expands it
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
  for ((k = 0; k < ${#tp[@]}; k++)); do
    rdt_deadline
    p="${RDT_WMAP[${targets[k]}]}"
    rdt_canon_to c "$p"
    l=0
    [[ -L "${targets[k]}" ]] && l=1
    [[ ! -e "${targets[k]}" && "${tw[k]}" =~ [/\\]\.?$ ]] && l=1
    if rdt_protected "$c" "${targets[k]}" "${td[k]}" "${tg[k]}" "$l" "${tx[k]}"; then
      rdt_block "protected-tree" "'$p' (the operand '${tw[k]}'), $RDT_PROT"
      continue
    fi
    ((tf[k] && l == 0)) && [[ -f "${targets[k]}" && "/${c,,}/" != */.git/* ]] && continue
    rdt_allowed "$c" "${td[k]}" "$l" || rdt_block "outside-tree" "'$p' (the operand '${tw[k]}')"
  done
  return 0
}
