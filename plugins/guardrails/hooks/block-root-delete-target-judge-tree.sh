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
    # shellcheck disable=SC2034 # false-positive: RDT_BOUND_UNSET is read by rdt_bounded_to in resolve.sh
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

rdt_allowed() {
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
  rdt_allowed "$1" 0 "$2"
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
  [[ "$com" == ?*/.git ]] && RDT_WT+=("${com%/*}")
  rdt_glob_on
  regs=("$com"/worktrees/* "$com"/worktrees/.[!.]* "$com"/worktrees/..?*)
  rdt_glob_off
  for f in ${regs[@]+"${regs[@]:0:MAX_WORKTREES}"}; do
    rdt_deadline
    rdt_read_line_to line "$f/gitdir" || continue
    rdt_is_abs "$line" || line="$f/$line"
    rdt_lex_to line "$line"
    [[ "$line" == ?*/.git ]] && RDT_WT+=("${line%/*}")
  done
  return 0
}

# shellcheck disable=SC2034 # false-positive: RDT_PROT is read by rdt_judge_pending in judge.sh
rdt_protected() {
  local c="$1" real="$2" deep="$3" pat="$4" link="$5" p rest i t intmp free=0
  RDT_PROT=""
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
  [[ "$1" != [*?[.]* && "$p" != *[\(\)\|\{\}\<\>^\#\~\$\!\`\'\"\\]* ]] || return 1 # portability-ok: a bash case-pattern bracket of escaped operators, not a GNU grep word boundary
  [[ "$TOOL_NAME" != PowerShell || "$1" != *'['* ]]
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
  local IFS= nocase=0
  if [[ "$TOOL_NAME" == PowerShell || "${COMMAND,,}" == *case*glob* ]] || ((RDT_WIN)); then
    shopt -q nocaseglob || { shopt -s nocaseglob && nocase=1; }
  fi
  rdt_glob_on
  RDT_LINKS=("${1%/}"/$2)
  rdt_glob_off
  ((nocase == 0)) || shopt -u nocaseglob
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
