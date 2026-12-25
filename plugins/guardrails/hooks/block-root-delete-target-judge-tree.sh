# shellcheck shell=bash

[[ -n "${_RDT_MOD_JUDGE_TREE_LOADED:-}" ]] && return 0
_RDT_MOD_JUDGE_TREE_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

rdt_lines_to() {
  local __rb_dest="$1" __rb_want="$2" __rb_out="" __rb_left __rb_rc=0
  shift 2
  rdt_remaining_to __rb_left
  rdt_bounded_to __rb_out "$__rb_left" "$@" || __rb_rc=$?
  ((__rb_rc == 124)) && rdt_block "too-slow"
  ((__rb_rc == 0)) || return 1
  mapfile -t "$__rb_dest" <<<"$__rb_out"
  local -n __rb_ref="$__rb_dest"
  ((${#__rb_ref[@]} == __rb_want))
}

rdt_resolve_all() {
  local p i a rem r
  local -a todo=() lines=()
  local -A seen=()
  for p in "$@"; do
    [[ -n "$p" && -z "${RDT_RES[$p]+x}" && -z "${seen[$p]+x}" ]] || continue
    seen[$p]=1
    if rdt_is_unc "$p" || { ((! RDT_WIN)) && [[ "$p" =~ ^[A-Za-z]: ]]; }; then
      rdt_lex_to r "$p"
      RDT_RES[$p]="$r"
      continue
    fi
    if ((RDT_WIN)); then
      rdt_deadline
      if [[ "$p" != *$'\n'* ]] && rdt_phys_to r "$p"; then
        RDT_RES[$p]="$r"
        continue
      fi
    fi
    todo+=("$p")
  done
  ((${#todo[@]})) || return 0
  local ok=0
  [[ "${todo[*]}" != *$'\n'* ]] && rdt_lines_to lines "${#todo[@]}" realpath -m -- "${todo[@]}" && ok=1
  for ((i = 0; i < ${#todo[@]}; i++)); do
    if ((ok)) && [[ -n "${lines[i]}" ]]; then
      RDT_RES[${todo[i]}]="${lines[i]}"
      continue
    fi
    rdt_deadline
    rdt_lex_to a "${todo[i]}"
    rem=""
    rdt_split_existing a rem "$a"
    if hook::_physical_cached_to r "$a"; then
      rdt_join_to r "$r" "$rem"
    else
      rdt_join_to r "$a" "$rem"
    fi
    RDT_RES[${todo[i]}]="$r"
  done
}

rdt_winmap_all() {
  local p
  local -a todo=()
  for p in "$@"; do
    [[ -n "$p" && -z "${RDT_WMAP[$p]+x}" ]] || continue
    RDT_WMAP[$p]="$p"
    ((RDT_WIN)) || continue
    rdt_is_unc "$p" && continue
    todo+=("$p")
  done
  ((${#todo[@]})) || return 0
  rdt_winmap_run "${todo[@]}"
}

rdt_winmap_with_cygpath() {
  local p i a rem r
  local -a todo=("$@") ancestors=() rems=() uniq=() lines=()
  local -A amap=()
  local -a slow=()
  for p in "${todo[@]}"; do
    rdt_deadline
    if [[ "$p" != *$'\n'* ]] && rdt_win_to r "$p"; then
      RDT_WMAP[$p]="$r"
    else
      slow+=("$p")
    fi
  done
  todo=(${slow[@]+"${slow[@]}"})
  ((${#todo[@]})) || return 0
  for ((i = 0; i < ${#todo[@]}; i++)); do
    rdt_deadline
    rdt_split_existing a rem "${todo[i]}"
    if [[ -z "$rem" && -L "$a" && "$a" == */?* ]]; then
      rem="/${a##*/}"
      rdt_parent_to a "$a"
    fi
    ancestors[i]="$a"
    rems[i]="$rem"
    if [[ -z "${amap[$a]+x}" ]]; then
      amap[$a]=""
      uniq+=("$a")
    fi
  done
  [[ "${uniq[*]}" != *$'\n'* ]] || return 0
  rdt_lines_to lines "${#uniq[@]}" cygpath -l -m -- "${uniq[@]}" || return 0
  for ((i = 0; i < ${#uniq[@]}; i++)); do amap[${uniq[i]}]="${lines[i]}"; done
  for ((i = 0; i < ${#todo[@]}; i++)); do
    a="${amap[${ancestors[i]}]}"
    [[ -n "$a" ]] || continue
    rdt_join_to r "$a" "${rems[i]}"
    RDT_WMAP[${todo[i]}]="$r"
  done
}

rdt_split_existing() {
  local __rs_a __rs_r
  rdt_nearest_to __rs_a -e "$3"
  __rs_r="${3:${#__rs_a}}"
  [[ -n "$__rs_r" && "$__rs_r" != /* ]] && __rs_r="/$__rs_r"
  printf -v "$1" '%s' "$__rs_a"
  printf -v "$2" '%s' "$__rs_r"
}

rdt_tree_to() {
  local o="$2" d="" out="" rc=0
  if [[ -n "${RDT_TREE[$o]+x}" ]]; then
    printf -v "$1" '%s' "${RDT_TREE[$o]}"
    return 0
  fi
  rdt_is_unc "$o" || rdt_nearest_to d -d "$o"
  if [[ -n "$d" ]]; then
    local left RDT_BOUND_UNSET=(GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_CEILING_DIRECTORIES GIT_DISCOVERY_ACROSS_FILESYSTEM)
    rdt_remaining_to left
    rdt_bounded_to out "$left" git --no-pager -c core.fsmonitor=false -c core.hooksPath=/dev/null \
      -C "$d" rev-parse --show-toplevel || rc=$?
    ((rc == 124)) && rdt_block "too-slow"
    ((rc == 0)) || out=""
  fi
  RDT_TREE[$o]="$out"
  printf -v "$1" '%s' "$out"
}

rdt_in_roots() {
  local t="$1" deep="$2" link="${3:-0}" c i rest seg
  if ((deep == 0)); then
    [[ -n "$RDT_SPC" && "$t" == "$RDT_SPC" ]] && return 1
    [[ -n "${RDT_JSPC:-}" && "$t" == "$RDT_JSPC" ]] && return 1
    for c in ${RDT_TEMPC[@]+"${RDT_TEMPC[@]}"}; do
      [[ "$t" == "$c" ]] && return 1
    done
  fi
  [[ -n "$RDT_SPC" && ("$t" == "$RDT_SPC"/* || (deep -eq 1 && "$t" == "$RDT_SPC")) ]] && return 0
  [[ -n "${RDT_JSPC:-}" && "$t" == "$RDT_JSPC"/* ]] && return 0
  for c in ${RDT_TEMPC[@]+"${RDT_TEMPC[@]}"}; do
    [[ "$t" == "$c"/* || (deep -eq 1 && "$t" == "$c") ]] && return 0
  done
  [[ -n "$RDT_TREEC" && ("$t" == "$RDT_TREEC" || "$t" == "$RDT_TREEC"/*) ]] && return 0
  ((${#RDT_ALLOWC[@]} + ${#RDT_PDIRC[@]} + ${#RDT_SDIRC[@]})) || return 1
  { rdt_root_like "$t" || rdt_is_root "${t,,}"; } && return 1
  [[ "$t" == "$RDT_HOMEC" || "$RDT_HOMEC" == "$t"/* ]] && return 1
  for c in ${RDT_ALLOWC[@]+"${RDT_ALLOWC[@]}"}; do
    [[ "$t" == "$c"/* || (deep -eq 1 && "$t" == "$c") ]] && return 0
  done
  ((link)) && return 1
  for ((i = 0; i < ${#RDT_PDIRC[@]}; i++)); do
    c="${RDT_PDIRC[i]}"
    [[ "$t" == "$c"/* ]] || continue
    rest="${t#"$c"/}"
    [[ "$rest" != */* && "$rest" != *[.\ ] && "$rest" == "${RDT_PNAME[i]}"?* ]] && return 0
  done
  for ((i = 0; i < ${#RDT_SDIRC[@]}; i++)); do
    c="${RDT_SDIRC[i]}"
    [[ "$t" == "$c"/?*/* ]] || continue
    rest="${t#"$c"/}"
    seg="${rest%%/*}"
    rest="${rest#*/}"
    [[ "$seg" != *[.\ ] ]] || continue
    [[ "$rest" == "${RDT_SNAME[i]}"/* && "${rest##*/}" != *[.\ ] ]] && return 0
    [[ deep -eq 1 && "$rest" == "${RDT_SNAME[i]}" ]] && return 0
  done
  return 1
}

rdt_allowed_beside_tree() {
  local RDT_TREEC=""
  rdt_in_roots "$1" 0 "$2"
}

rdt_within() {
  [[ "$1" == "$2" ]] && return 0
  if [[ "$2" == */ ]]; then [[ "$1" == "$2"?* ]]; else [[ "$1" == "$2"/* ]]; fi
}

rdt_pat_hits() {
  local n="$1" p="$2"
  if ((RDT_WIN)); then
    n="${n,,}"
    p="${p,,}"
  fi
  ((RDT_DOTS == 0)) && [[ "$n" == .* && "$p" != .* ]] && return 1
  # shellcheck disable=SC2053 # false-positive: the pattern is meant to glob
  [[ "$n" == $p ]]
}

rdt_reaches() {
  local c="$1" p="$2" first
  ((${3:-0})) && return 1
  [[ "$p" != "$c" ]] || return 1
  rdt_within "$p" "$c" || return 1
  [[ -n "$4" ]] || return 0
  first="${p:${#c}}"
  first="${first#/}"
  rdt_pat_hits "${first%%/*}" "$4"
}

rdt_read_line_to() {
  local __rd_l=""
  [[ -f "$2" && -r "$2" ]] || return 1
  IFS= read -r -n 4096 __rd_l 2>/dev/null <"$2" || [[ -n "$__rd_l" ]] || return 1
  __rd_l="${__rd_l%$'\r'}"
  __rd_l="${__rd_l//\\//}"
  [[ -n "$__rd_l" ]] || return 1
  printf -v "$1" '%s' "$__rd_l"
}

rdt_read_state() {
  ! IFS= read -r -d '' -n 65537 st 2>/dev/null <"$1"
}

# shellcheck disable=SC2154 # false-positive: HOOK_JQ_FIELDS and HOOK_JQ_FIELDS_NUL are hook::jq_fields', loaded by the hook
rdt_job_session() {
  local sid st=""
  rdt_read_session_id_to sid
  [[ -n "$sid" ]] || return 1
  hook::_c_locale rdt_read_state "$1" || return 1
  hook::jq_fields "$st" '.resumeSessionId' || return 1
  ((HOOK_JQ_FIELDS_NUL == 0)) && [[ "${HOOK_JQ_FIELDS[0]}" == "$sid" ]]
}

rdt_worktrees() {
  local top="$1" line gd com f
  local -a regs=()
  RDT_WT=()
  RDT_WT_GD=()
  [[ -n "$top" ]] || return 0
  if [[ -d "$top/.git" ]]; then
    com="$top/.git"
  elif rdt_read_line_to line "$top/.git" && [[ "$line" == "gitdir: "?* ]]; then
    gd="${line#gitdir: }"
    rdt_is_abs "$gd" || gd="$top/$gd"
    com="$gd"
    if rdt_read_line_to line "$gd/commondir"; then
      if rdt_is_abs "$line"; then com="$line"; else com="$gd/$line"; fi
    fi
  else
    return 0
  fi
  rdt_lex_to com "$com"
  if [[ "$com" == ?*/.git ]]; then
    RDT_WT+=("${com%/*}")
    RDT_WT_GD+=("$com")
  fi
  rdt_glob_on
  regs=("$com"/worktrees/* "$com"/worktrees/.[!.]* "$com"/worktrees/..?*)
  rdt_glob_off
  for f in ${regs[@]+"${regs[@]:0:MAX_WORKTREES}"}; do
    rdt_deadline
    rdt_read_line_to line "$f/gitdir" || continue
    rdt_is_abs "$line" || line="$f/$line"
    rdt_lex_to line "$line"
    if [[ "$line" == ?*/.git ]]; then
      RDT_WT+=("${line%/*}")
      RDT_WT_GD+=("$f")
    fi
  done
  return 0
}

# shellcheck disable=SC2154 # false-positive: k, targets and tx belong to rdt_judge_pending, which calls this
rdt_allowed() {
  RDT_WHY=""
  rdt_in_roots "$@" && return 0
  ((${tx[k]:-0} == 0 && $2 == 0)) || return 1
  # shellcheck source=block-root-delete-target-own-folders.sh
  source "$_RDT_DIR/block-root-delete-target-own-folders.sh" || exit 70
  rdt_cache_folder "$1" || rdt_own_worktree "${targets[k]}" "${tw[k]}" "$1"
}

rdt_added_holds_wt() {
  local aw ar
  local -a RDT_WT=() RDT_WT_GD=()
  rdt_worktrees "$1"
  for aw in ${RDT_WT[@]+"${RDT_WT[@]}"}; do
    rdt_resolve_all "$aw"
    ar="${RDT_RES[$aw]}"
    rdt_within "$ar" "$2" && return 0
  done
  return 1
}

# shellcheck disable=SC2034 # false-positive: RDT_WHY is read by messages.sh
rdt_own_worktree() {
  local t="$1" i d w="" gd="" h line spec rc=0 whose="this repository"
  [[ "$TOOL_NAME" == Bash && "$t" != *$'\n'* ]] || return 1
  for ((i = 0; i < ${#RDT_WT[@]}; i++)); do
    d="${RDT_RES[${RDT_WT[i]}]:-}"
    [[ -n "$d" && "$t" == "$d"/?* && ${#d} -gt ${#w} ]] || continue
    w="$d"
    gd="${RDT_WT_GD[i]}"
  done
  if [[ -z "$w" ]]; then
    whose="a repository in an additional directory"
    rdt_in_added_dir "${3:-$t}" || return 1
    if [[ ! -e "$t" && ! -L "$t" ]]; then
      ! rdt_may_move_in "$2"
      return
    fi
    rdt_repository_to w gd "$t" && [[ -n "$w" ]] || return 1
    if rdt_added_holds_wt "$w" "$t"; then
      RDT_WHY=", which holds a registered worktree of $whose"
      return 1
    fi
  fi
  ! rdt_root_like "$w" || return 1
  if [[ -n "$RDT_HOME" ]]; then
    rdt_resolve_all "$RDT_HOME"
    h="${RDT_RES[$RDT_HOME]}"
    rdt_within "$h" "$w" && return 1
  fi
  if [[ -d "$w/.git" ]]; then
    [[ "$w/.git" -ef "$gd" ]] || return 1
  else
    rdt_read_line_to line "$w/.git" && [[ "$line" == "gitdir: "?* ]] || return 1
    line="${line#gitdir: }"
    rdt_is_abs "$line" || line="$w/$line"
    [[ "$line" -ef "$gd" ]] || return 1
  fi
  RDT_WHY=", in a worktree of $whose that another user owns"
  [[ -O "$w" && -O "$gd" ]] || return 1
  RDT_WHY=", in a locked worktree of $whose"
  [[ ! -e "$gd/locked" && ! -L "$gd/locked" ]] || return 1
  RDT_WHY=", in a repository of its own inside another worktree"
  [[ "/${t#"$w"/}/" != */.[Gg][Ii][Tt]/* ]] || return 1
  d="$t"
  [[ -L "$d" ]] && d="${d%/*}"
  while [[ "$d" != "$w" ]]; do
    [[ ! -e "$d/.git" && ! -L "$d/.git" ]] || return 1
    d="${d%/*}"
  done
  if [[ -d "$t" && ! -L "$t" ]]; then
    local left nested="" nrc=0
    rdt_remaining_to left
    rdt_bounded_to nested "$left" find "$t" -mindepth 1 -iname .git -print -quit || nrc=$?
    ((nrc == 124)) && rdt_block "too-slow"
    if [[ -n "$nested" ]]; then
      RDT_WHY=", which holds a nested repository in $whose"
      return 1
    fi
    if ((nrc != 0)); then
      RDT_WHY=", in another worktree of $whose, whose contents could not be checked"
      return 1
    fi
  fi
  RDT_WHY=", in another worktree of $whose, and the command may move files there before the delete"
  ! rdt_may_move_in "$2" || return 1
  RDT_WHY=", in another worktree of $whose, under a name that can stand for a different one on disk"
  spec="${t#"$w"/}"
  [[ "$spec" != *[![:ascii:]]* && ! "$spec" =~ ~[0-9] ]] || return 1
  spec=":(icase,literal)$spec"
  RDT_WHY=", in another worktree of $whose, whose state git did not report"
  local -a rdt_no_filters=()
  rdt_filters_off "$gd" "$w" || return 1
  rdt_worktree_git_to line "$gd" "$w" ls-files -s -v -- "$spec" || return 1
  [[ ! $'\n'"$line" =~ $'\n'[a-zS]' ' ]] || rc=1
  if [[ $'\n'"$line" =~ $'\n'.' 160000 ' ]]; then
    RDT_WHY=", which holds a submodule in another worktree of $whose"
    return 1
  fi
  if ((rc == 0)); then
    rdt_worktree_git_to line "$gd" "$w" status --porcelain --untracked-files=all --ignore-submodules=all -- "$spec" || return 1
    [[ -z "$line" ]] || rc=1
  fi
  ((rc == 0)) && RDT_WHY="" && return 0
  RDT_WHY=", which holds modified or untracked files in another worktree of $whose"
  return 1
}

rdt_filters_off() {
  local names name rc=0
  rdt_worktree_git_to names "$1" "$2" config --name-only --get-regexp '^filter\..*\.(clean|process|required)$' || rc=$?
  ((rc == 1)) && return 0
  ((rc == 0)) || return 1
  while IFS= read -r name; do
    [[ "$name" == filter.*.* && "$name" != *=* ]] || return 1
    if [[ "$name" == *.required ]]; then rdt_no_filters+=(-c "$name=false"); else rdt_no_filters+=(-c "$name="); fi
  done <<<"$names"
}

# shellcheck disable=SC2034 # false-positive: RDT_BOUND_UNSET is read by rdt_bounded_to in resolve.sh
rdt_worktree_git_to() {
  local __wg_dest="$1" __wg_gd="$2" __wg_w="$3" __wg_left __wg_rc=0
  local -x LC_ALL=C GIT_NO_LAZY_FETCH=1 GIT_ALLOW_PROTOCOL=""
  local RDT_BOUND_UNSET=(GIT_CONFIG GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE
    GIT_CEILING_DIRECTORIES GIT_DISCOVERY_ACROSS_FILESYSTEM GIT_LITERAL_PATHSPECS GIT_GLOB_PATHSPECS GIT_NOGLOB_PATHSPECS GIT_ICASE_PATHSPECS)
  shift 3
  rdt_remaining_to __wg_left
  rdt_bounded_to "$__wg_dest" "$__wg_left" git --no-pager --no-optional-locks -c core.fsmonitor=false \
    -c core.hooksPath=/dev/null ${rdt_no_filters[@]+"${rdt_no_filters[@]}"} -C "$__wg_w" --git-dir="$__wg_gd" --work-tree="$__wg_w" "$@" || __wg_rc=$?
  ((__wg_rc == 124)) && rdt_block "too-slow"
  return "$__wg_rc"
}

# shellcheck disable=SC2034 # false-positive: RDT_PROT is read by rdt_judge_pending in judge.sh, RDT_FORCED_RM by messages.sh
rdt_protected() {
  local c="$1" real="$2" deep="$3" pat="$4" link="$5" p rest i t intmp free=0
  RDT_PROT=""
  RDT_FORCED_RM=${6:-0}
  if ((RDT_WIN)); then
    while [[ "$c" == */*[.\ ] && "${c##*/}" != . && "${c##*/}" != .. ]]; do c="${c%?}"; done
    while [[ "$real" == */*[.\ ] && "${real##*/}" != . && "${real##*/}" != .. ]]; do real="${real%?}"; done
  fi
  if ((${6:-0} && deep == 0)) && [[ -z "$pat" && "$c" != "$RDT_TREEC" ]]; then
    for p in ${RDT_PROT_B[@]+"${RDT_PROT_B[@]}"}; do
      [[ "$p" == "$c" ]] && rdt_allowed_beside_tree "$c" "$link" && free=1 && break
    done
  fi
  p="${c##*/}"
  if [[ "${p,,}" == .git ]]; then
    RDT_PROT="a .git"
    return 0
  fi
  if rdt_reaped_store "$real"; then
    RDT_PROT="a checkout's .work/reaped recovery store"
    return 0
  fi
  if ((deep == 0 && link == 0)) && [[ "${p,,}" == .work ]] && [[ -e "$real/reaped" || -L "$real/reaped" ]] &&
    [[ -e "${real%/*}/.git" || -L "${real%/*}/.git" ]]; then
    if [[ -z "$pat" ]]; then
      RDT_PROT="a directory holding a checkout's .work/reaped recovery store"
      return 0
    fi
    if rdt_pat_hits reaped "$pat"; then
      RDT_PROT="the .work/reaped recovery store inside it"
      return 0
    fi
  fi
  if ((deep == 0 && link == 0 && free == 0)) && [[ -e "$real/.git" || -L "$real/.git" ]]; then
    if [[ -z "$pat" ]]; then
      RDT_PROT="a directory holding a .git"
      return 0
    fi
    if rdt_pat_hits .git "$pat"; then
      RDT_PROT="the .git inside it"
      return 0
    fi
    if [[ -e "$real/.work/reaped" || -L "$real/.work/reaped" ]] && rdt_pat_hits .work "$pat"; then
      RDT_PROT="the .work/reaped recovery store inside it"
      return 0
    fi
  fi
  for ((i = 0; i < ${#RDT_PROT_B[@]}; i++)); do
    p="${RDT_PROT_B[i]}"
    [[ "$p" == "$c"* ]] || continue
    if [[ "$p" == "$c" ]]; then
      if [[ -z "$pat" ]] && ((deep == 0 && free == 0)); then
        RDT_PROT="${RDT_PROT_BW[i]}"
        return 0
      fi
      continue
    fi
    if rdt_reaches "$c" "$p" "$deep" "$pat"; then
      RDT_PROT="a directory holding ${RDT_PROT_BW[i]}"
      return 0
    fi
  done
  for ((i = 0; i < ${#RDT_PROT_A[@]}; i++)); do
    p="${RDT_PROT_A[i]}"
    ((i == ${RDT_PROT_A_HOME:--1})) && [[ -n "${RDT_JSPC:-}" && "$c" == "$RDT_JSPC"/* ]] && continue
    if [[ "$c" == "$p" || "$c" == "$p"/* ]]; then
      RDT_PROT="${RDT_PROT_AW[i]}"
      return 0
    fi
    if [[ "$p" == "$c"* ]] && rdt_reaches "$c" "$p" "$deep" "$pat"; then
      RDT_PROT="a directory holding ${RDT_PROT_AW[i]}"
      return 0
    fi
  done
  for p in ${RDT_CLAUDEC[@]+"${RDT_CLAUDEC[@]}"}; do
    if [[ "$p" == "$c"* ]] && rdt_reaches "$c" "$p" "$deep" "$pat"; then
      RDT_PROT="a directory holding Claude Code's temp tree, where other sessions keep their scratchpads"
      return 0
    fi
    [[ "$c" == "$p" || "$c" == "$p"/* ]] || continue
    [[ -n "$RDT_SPC" ]] && rdt_within "$c" "$RDT_SPC" && continue
    intmp=0
    for t in ${RDT_TEMPC[@]+"${RDT_TEMPC[@]}"}; do
      if rdt_within "$t" "$p" && rdt_within "$c" "$t"; then
        intmp=1
        break
      fi
    done
    rest="${c:${#p}}"
    rest="${rest#/}"
    if ((intmp == 0)) && { [[ "$rest" != */* ]] ||
      { [[ "$rest" != */*/* ]] && { [[ -z "$pat" ]] || rdt_pat_hits scratchpad "$pat"; }; }; }; then
      RDT_PROT="Claude Code's temp tree, where sessions keep their scratchpads"
      return 0
    fi
    [[ "$rest" == */*/* ]] || continue
    rest="${rest#*/}"
    rest="${rest#*/}"
    if [[ "${rest%%/*}" == scratchpad ]]; then
      RDT_PROT="another session's scratchpad"
      return 0
    fi
  done
  return 1
}

# shellcheck disable=SC2034 # false-positive: RDT_PROT is read by rdt_judge_pending in judge.sh, RDT_FORCED_RM by messages.sh
rdt_worktree_kept() {
  local w="$1" gd line
  local -a rdt_no_filters=()
  [[ -e "$w/.git" && ! -d "$w/.git" ]] || return 1
  RDT_PROT="a worktree whose state git did not report"
  rdt_read_line_to line "$w/.git" && [[ "$line" == "gitdir: "?* ]] || return 0
  gd="${line#gitdir: }"
  rdt_is_abs "$gd" || gd="$w/$gd"
  if [[ -e "$gd/locked" || -L "$gd/locked" ]]; then
    RDT_PROT="a locked worktree"
    return 0
  fi
  rdt_read_line_to line "$gd/HEAD" || return 0
  # A reftable repository keeps this placeholder in HEAD: https://git-scm.com/docs/reftable
  [[ "$line" == "ref: refs/heads/"?* && "$line" != "ref: refs/heads/.invalid" ]] && return 1
  rdt_worktree_git_to line "$gd" "$w" rev-list -n 1 HEAD --not --branches --remotes || return 0
  [[ -n "$line" ]] || return 1
  RDT_FORCED_RM=2
  RDT_PROT="a worktree with commits that no branch or remote has"
}

rdt_reaped_store() {
  local r="$1" s="$1" h rest off=0
  ((RDT_WIN)) && s="${s,,}"
  while [[ "$s" == */.work/reaped* ]]; do
    h="${s%%/.work/reaped*}"
    rest="${s:${#h}+13}"
    if [[ -z "$rest" || "$rest" == /* ]] && [[ -e "${r:0:off+${#h}}/.git" || -L "${r:0:off+${#h}}/.git" ]]; then
      return 0
    fi
    ((off += ${#h} + 13))
    s="$rest"
  done
  return 1
}

# shellcheck disable=SC2206 # false-positive: the pattern is meant to glob; IFS is empty so it cannot split
rdt_enum_links() {
  local dir="$1" pat="$2" m IFS=
  local -a all=()
  RDT_LINKS=()
  rdt_glob_on
  all=("$dir"/$pat)
  rdt_glob_off
  ((${#all[@]} > MAX_GLOB)) && rdt_block "too-many-glob-entries"
  for m in ${all[@]+"${all[@]}"}; do
    [[ -L "$m" && -d "$m" ]] && RDT_LINKS+=("$m")
  done
  return 0
}

rdt_fixed_start() {
  local p="${1//\[^/[}"
  [[ "$1" != [.*?[]* && "$p" != *[\(\)\|\{\}\<\>^\#\~\$\!\`\'\"\\]* ]] || return 1 # portability-ok: a bash case-pattern bracket of escaped operators, not a GNU grep word boundary
  [[ "$1" != *'['* ]] || { [[ "$TOOL_NAME" != PowerShell ]] && (($2 == 0)); }
}

rdt_named_temp_root() {
  local t hit=1
  [[ "$1" != "$RDT_SPC" && "$1" != "${RDT_JSPC:-}" ]] || return 1
  for t in ${RDT_TEMPC[@]+"${RDT_TEMPC[@]}"}; do
    [[ "$1" == "$t" ]] && hit=0 && break
  done
  ((hit == 0)) || return 1
  for t in ${RDT_CLAUDEC[@]+"${RDT_CLAUDEC[@]}"}; do
    [[ "$1" == "$t" || ("$1" == "$t"/* && "${1#"$t"/}" != */*/*) ]] && return 1
  done
  return 0
}

# shellcheck disable=SC2206 # false-positive: the pattern is meant to glob; IFS is empty so it cannot split
rdt_enum_entries() {
  local IFS=
  rdt_glob_on
  RDT_LINKS=("${1%/}"/$2)
  rdt_glob_off
  ((${#RDT_LINKS[@]} > MAX_GLOB)) && rdt_block "too-many-glob-entries"
  return 0
}

rdt_compared_to() {
  rdt_canon_to "$1" "${RDT_WMAP[${RDT_RES[$2]}]}"
}

rdt_allowed_root_to() {
  local __ar_t
  [[ "${RDT_RES[$2]}" != / ]] || return 1
  rdt_compared_to __ar_t "$2"
  { rdt_root_like "$__ar_t" || rdt_is_root "${__ar_t,,}" || [[ "$__ar_t" == "$RDT_HOMEC" ]]; } && return 1
  printf -v "$1" '%s' "$__ar_t"
}
