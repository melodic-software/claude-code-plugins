# shellcheck shell=bash

[[ -n "${_RDT_MOD_LINKS_LOADED:-}" ]] && return 0
_RDT_MOD_LINKS_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

rdt_ln_add() {
  RDT_LW_TEXT+=("$1")
  RDT_LW_Q+=("$2")
  RDT_LW_ROLE+=("$3")
  RDT_LW_GROUP+=("$RDT_LN_N")
  RDT_LW_NORIG+=("${#RDT_ORIGINS[@]}")
  RDT_LW_BIND+=("$((rdt_depth == 1 && rdt_in_subst == 0 && ${rdt_hd_run:-0} == 0))")
}

# shellcheck disable=SC2154 # false-positive: words and n belong to rdt_check_segment, which calls this
rdt_ln_note() {
  local j k w q c end=0 symbolic=0 source_role=source into=0 only_link=0 dir="" dir_q=0 last
  local -a ow=() oq=()
  for ((j = $1 + 1; j < n; j++)); do
    w="${words[j]}"
    q="${HOOK_SEG_WORD_QUOTED[j]:-0}"
    if ((end)) || [[ "$w" != -?* ]]; then
      if [[ "$w" == *'{'* && "$w" != *'$'* ]] && ((q < 2 && ${#w} <= MAX_BRACE_WORD)) && rdt_brace_expand "$w"; then
        for c in "${RDT_BX[@]}"; do
          ow+=("$c")
          oq+=("$q")
        done
      else
        ow+=("$w")
        oq+=("$q")
      fi
      continue
    fi
    case "$w" in
      --) end=1 ;;
      --sy*) symbolic=1 ;;
      --su*=* | --b*) ;;
      --su*) j=$((j + 1)) ;;
      --r*) source_role=from_here ;;
      --no-t*) only_link=1 ;;
      --t*)
        into=1
        if [[ "$w" == *=* ]]; then
          dir="${w#*=}"
        else
          j=$((j + 1))
          dir="${words[j]-}"
          q="${HOOK_SEG_WORD_QUOTED[j]:-0}"
        fi
        dir_q=$q
        ;;
      --*) ;;
      *)
        for ((k = 1; k < ${#w}; k++)); do
          c="${w:k:1}"
          case "$c" in
            s) symbolic=1 ;;
            r) source_role=from_here ;;
            T) only_link=1 ;;
            S | t)
              c="${w:k+1}"
              if [[ -z "$c" ]]; then
                j=$((j + 1))
                c="${words[j]-}"
                q="${HOOK_SEG_WORD_QUOTED[j]:-0}"
              fi
              if [[ "${w:k:1}" == t ]]; then
                into=1
                dir="$c"
                dir_q=$q
              fi
              break
              ;;
            *) ;;
          esac
        done
        ;;
    esac
  done
  last=${#ow[@]}
  ((symbolic && last)) || return 0
  if ((into)); then
    rdt_ln_add "$dir" "$dir_q" into
  elif ((last == 1)); then
    rdt_ln_add . 0 into
  else
    last=$((last - 1))
    c="either"
    ((last > 1)) && c="into"
    ((only_link)) && c="link"
    rdt_ln_add "${ow[last]}" "${oq[last]}" "$c"
  fi
  for ((j = 0; j < last; j++)); do rdt_ln_add "${ow[j]}" "${oq[j]}" "$source_role"; done
  RDT_LN_N=$((RDT_LN_N + 1))
}

rdt_ln_unbrace_to() {
  local __lu_s="$2"
  while [[ "$__lu_s" =~ \$\{([A-Za-z_][A-Za-z0-9_]*)\} ]]; do
    __lu_s="${__lu_s/"${BASH_REMATCH[0]}"/"\$${BASH_REMATCH[1]}"}"
  done
  printf -v "$1" '%s' "$__lu_s"
}

rdt_ln_absolute() {
  local w="$1" q="$2" no="$3" t m
  RDT_LN_ABS=()
  RDT_LN_RELATIVE=0
  rdt_ln_unbrace_to w "$w"
  [[ "$w" != '$PWD' && "$w" != '$PWD/'* ]] || w="${RDT_LN_HERE}${w#\$PWD}"
  if rdt_place_to t "${w#"$RDT_LN_HERE"}" "$q"; then
    t="$RDT_PL_FULL"
  else
    RDT_PL_GLOB=0
    t="${w//\\//}"
    [[ "$t" != ['$`~']* ]] || t="/$RDT_LN_HERE$t"
  fi
  if [[ "$w" == "$RDT_LN_HERE"* ]]; then
    t=".${w#"$RDT_LN_HERE"}"
  elif rdt_is_abs "$t"; then
    RDT_LN_ABS=("$t")
    return 0
  else
    RDT_LN_RELATIVE=1
  fi
  RDT_LN_TEXT="$t"
  for ((m = 0; m < no; m++)); do RDT_LN_ABS+=("${RDT_ORIGINS[m]}/$t"); done
}

rdt_ln_only_mktemp() {
  local n="$1" rest="$COMMAND" head="" made='^="?\$\(mktemp[[:space:])]'
  if [[ -z "${RDT_LN_OWNS[$n]:-}" ]]; then
    RDT_LN_OWNS["$n"]=1
    while [[ "$rest" == *"$n"* ]]; do
      head+="${rest%%"$n"*}"
      rest="${rest#*"$n"}"
      if [[ "$head" != *[A-Za-z0-9_] && "$rest" != [A-Za-z0-9_]* && "$head" != *'$' ]] &&
        [[ "$head" != *'${' || "$rest" == :=* || "$rest" == =* ]] && [[ ! "$rest" =~ $made ]]; then
        RDT_LN_OWNS["$n"]=0
        break
      fi
      head+="$n"
    done
  fi
  ((RDT_LN_OWNS[$n]))
}

rdt_ln_name_mktemp_owner_to() {
  local __lo_p="$3" __lo_n __lo_x __lo_re='^\$(\{([A-Za-z_][A-Za-z0-9_]*)(:?\?[^}]*)?\}|([A-Za-z_][A-Za-z0-9_]*))(/|$)'
  local __lo_one='^(([^/]*/)*[^/]*XXX[^/]*)(/.*)?$'
  if [[ "$2" =~ $__lo_re ]]; then
    __lo_n="${BASH_REMATCH[2]}${BASH_REMATCH[4]}"
    if [[ "$__lo_p" =~ $__lo_one ]]; then
      __lo_x="${BASH_REMATCH[1]}"
      if [[ "${__lo_x%/*}" != *XXX* || "$__lo_x" != */* ]] && rdt_ln_only_mktemp "$__lo_n"; then
        __lo_p="$__lo_x$RDT_LN_OWNER$__lo_n${__lo_p#"$__lo_x"}"
      fi
    fi
  fi
  printf -v "$1" '%s' "$__lo_p"
}

# shellcheck disable=SC2154 # false-positive: HOOK_BIND_* belong to hook-bash-parse.sh
rdt_ln_values() {
  local w="$1" v known=""
  local -a found=("$w")
  RDT_LN_KIND=""
  if (($3)) && [[ "$TOOL_NAME" != PowerShell && "$w" == *'$'* ]]; then
    rdt_deadline
    if [[ -z "${RDT_LN_READ[$w]+x}" ]]; then
      RDT_LN_READ[$w]=""
      if hook::bash_binding "$w" "$COMMAND" || [[ "$HOOK_BIND_KIND" == risky ]]; then
        printf -v v '%s\n' "$HOOK_BIND_KIND" "${HOOK_BIND_VALUES[@]}"
        RDT_LN_READ[$w]="${v%$'\n'}"
      fi
    fi
    if [[ -n "${RDT_LN_READ[$w]}" ]]; then
      mapfile -t found <<<"${RDT_LN_READ[$w]}"
      RDT_LN_KIND="${found[0]}"
      found=("${found[@]:1}")
      known="$w"
    fi
  fi
  RDT_LN_VALUES=()
  for v in "${found[@]}"; do
    rdt_ln_name_mktemp_owner_to v "$known" "$v"
    if [[ "$v" == *'{'* ]] && (($2 < 2 && ${#v} <= MAX_BRACE_WORD)) && rdt_brace_expand "$v"; then
      RDT_LN_VALUES+=("${RDT_BX[@]}")
    else
      RDT_LN_VALUES+=("$v")
    fi
  done
}

rdt_ln_sources() {
  local i v p role q
  [[ -z "${RDT_LS_READ[$1]:-}" ]] || return 0
  RDT_LS_READ[$1]=1
  for ((i = 0; i < ${#RDT_LW_TEXT[@]}; i++)); do
    role="${RDT_LW_ROLE[i]}"
    ((RDT_LW_GROUP[i] == $1)) && [[ "$role" == source || "$role" == from_here ]] || continue
    q="${RDT_LW_Q[i]}"
    rdt_ln_values "${RDT_LW_TEXT[i]}" "$q" "${RDT_LW_BIND[i]}"
    for v in "${RDT_LN_VALUES[@]}"; do
      [[ -n "$v" ]] || continue
      rdt_ln_absolute "$v" "$q" "${RDT_LW_NORIG[i]}"
      [[ "$role" == from_here || "$RDT_LN_RELATIVE" == 0 ]] || RDT_LN_ABS=("$RDT_LN_TEXT")
      for p in ${RDT_LN_ABS[@]+"${RDT_LN_ABS[@]}"}; do
        RDT_LS_PATH+=("$p")
        RDT_LS_GROUP+=("$1")
        RDT_LS_GLOB+=("$RDT_PL_GLOB")
        if rdt_is_abs "$p" && [[ "$p" != "/$RDT_LN_HERE"* ]]; then rdt_lex_to p "$p"; fi
        hook::_rstrip_slashes_to p "$p"
        p="${p##*/}"
        RDT_LS_NAME+=("${p#"$RDT_LN_HERE"}")
      done
    done
  done
}

rdt_ln_targets() {
  local i v p role q
  for ((i = 0; i < ${#RDT_LW_TEXT[@]}; i++)); do
    [[ "${RDT_LW_ROLE[i]}" != source && "${RDT_LW_ROLE[i]}" != from_here ]] || continue
    q="${RDT_LW_Q[i]}"
    rdt_ln_values "${RDT_LW_TEXT[i]}" "$q" "${RDT_LW_BIND[i]}"
    for v in "${RDT_LN_VALUES[@]}"; do
      [[ -n "$v" ]] || continue
      role="${RDT_LW_ROLE[i]}"
      rdt_ln_absolute "$v" "$q" "${RDT_LW_NORIG[i]}"
      [[ "$role" != either ]] || [[ "$v" != */ && "$v" != . && "$v" != .. && "$RDT_LN_KIND" != mktemp ]] || role=into
      for p in ${RDT_LN_ABS[@]+"${RDT_LN_ABS[@]}"}; do
        rdt_lex_to p "$p"
        RDT_LT_PATH+=("${p%/}")
        RDT_LT_GROUP+=("${RDT_LW_GROUP[i]}")
        RDT_LT_ROLE+=("$role")
      done
    done
  done
}

rdt_ln_same() {
  local a="$1" b="$2" x y
  if ((RDT_WIN)); then
    a="${a,,}"
    b="${b,,}"
  fi
  [[ "$a" != "$b" ]] || return 0
  [[ "$a$b" == *[*?["$RDT_LN_OWNER"]* ]] || return 1
  x="${a//[^\/]/}"
  y="${b//[^\/]/}"
  [[ "$x" == "$y" ]] || return 1
  a+=/
  b+=/
  while [[ -n "$a" ]]; do
    x="${a%%/*}"
    y="${b%%/*}"
    a="${a#*/}"
    b="${b#*/}"
    if [[ "$x" != *"$RDT_LN_OWNER"* || "$y" != *"$RDT_LN_OWNER"* ]]; then
      x="${x%%"$RDT_LN_OWNER"*}"
      y="${y%%"$RDT_LN_OWNER"*}"
    fi
    # shellcheck disable=SC2053 # false-positive: either name can be the pattern
    [[ "$x" == "$y" || "$x" == $y || "$y" == $x ]] || return 1
  done
}

RDT_LN_KERNEL_LINK_LIMIT=40

# shellcheck disable=SC2154 # false-positive: groups and walked belong to rdt_ln_follow
rdt_ln_walk() {
  local cur="$1" rest="$2" hops="$3" glob="$4" c i j more dir
  rdt_deadline
  c="$cur|$rest|$((hops > 0))|$glob"
  [[ -z "${walked[$c]+x}" ]] && ((hops <= RDT_LN_KERNEL_LINK_LIMIT)) || return 0
  walked[$c]=1
  while [[ -n "$rest" ]]; do
    c="${rest%%/*}"
    more=0
    [[ "$rest" != */* ]] || more=1
    if ((more)); then rest="${rest#*/}"; else rest=""; fi
    case "$c" in
      '' | .) continue ;;
      ..)
        [[ "$cur" != "/$RDT_LN_HERE"* || "${cur#/}" == */* ]] || return 0
        cur="${cur%/*}"
        continue
        ;;
      *) ;;
    esac
    if [[ -z "$cur" && "$c" =~ ^[A-Za-z]:$ ]]; then
      cur="$c"
      continue
    fi
    for ((i = 0; more && i < ${#RDT_LT_PATH[@]}; i++)); do
      ((RDT_LT_GROUP[i] < groups)) || break
      if [[ "${RDT_LT_ROLE[i]}" != into ]] && rdt_ln_same "$cur/$c" "${RDT_LT_PATH[i]}"; then
        rdt_ln_through "${RDT_LT_PATH[i]%/*}" "${RDT_LT_GROUP[i]}" ""
      fi
      if [[ "${RDT_LT_ROLE[i]}" != link ]] && rdt_ln_same "$cur" "${RDT_LT_PATH[i]}"; then
        rdt_ln_through "${RDT_LT_PATH[i]}" "${RDT_LT_GROUP[i]}" "$c"
      fi
    done
    cur="$cur/$c"
  done
  ((hops)) || return 0
  rdt_ln_emit "$cur" "$glob"
}

# shellcheck disable=SC2154 # false-positive: rest, hops and glob belong to rdt_ln_walk, which calls this
rdt_ln_through() {
  local dir="$1" group="$2" name="$3" s
  rdt_ln_sources "$group"
  for ((s = 0; s < ${#RDT_LS_PATH[@]}; s++)); do
    ((RDT_LS_GROUP[s] == group)) || continue
    [[ -z "$name" ]] || rdt_ln_same "$name" "${RDT_LS_NAME[s]}" || continue
    rdt_is_abs "${RDT_LS_PATH[s]}" && dir=""
    rdt_ln_walk "$dir" "${RDT_LS_PATH[s]}/$rest" "$((hops + 1))" "$((glob || RDT_LS_GLOB[s]))"
    dir="$1"
  done
}

# shellcheck disable=SC2034,SC2154 # false-positive: k and slash belong to rdt_ln_follow, RDT_P_AS is read by judge.sh
rdt_ln_emit() {
  local p="${1:-/}" q=3 norm own="$RDT_LN_OWNER"
  while [[ "$p" =~ ${own}[A-Za-z0-9_]+ ]]; do p="${p/"${BASH_REMATCH[0]}"/}"; done
  (($2)) && q=4
  if [[ "$p" == "/$RDT_LN_HERE"* ]]; then
    p="${p#"/$RDT_LN_HERE"}"
    rdt_normalize_to norm "$p"
    ! rdt_bare_var "$norm" || rdt_block "bare-variable" "$p"
  fi
  [[ "$p" != ['~$`']* && "$p" != *'$'* ]] || q=0
  ((slash)) && [[ "$p" != */ ]] && p+=/
  RDT_P_TEXT+=("$p")
  RDT_P_Q+=("$q")
  RDT_P_NORIG+=(1)
  RDT_P_UNK+=(0)
  RDT_P_REF+=(0)
  RDT_P_HERE+=("")
  RDT_P_SUB+=(0)
  RDT_P_WT+=("${RDT_P_WT[k]}")
  RDT_P_WTC+=("${RDT_P_WTC[k]}")
  RDT_P_WTN+=("")
  RDT_P_MV+=("${RDT_P_MV[k]}")
  RDT_P_LINKS+=(0)
  RDT_P_WORD+=("")
  RDT_P_AS[${#RDT_P_TEXT[@]} - 1]="${RDT_P_TEXT[k]}"
  ((${#RDT_P_TEXT[@]} <= MAX_TARGETS)) || rdt_block "too-many-targets"
}

rdt_ln_follow() {
  local k np=${#RDT_P_TEXT[@]} groups no unk slash glob p again=0
  local re='(^|[^A-Za-z0-9_])(for|while|until|function|trap|coproc)[[:space:]]|\([[:space:]]*\)'
  local -a paths=()
  local -A walked=()
  [[ "$COMMAND" =~ $re ]] && again=1
  rdt_ln_targets
  for ((k = 0; k < np; k++)); do
    groups=${RDT_P_LINKS[k]}
    no=${RDT_P_NORIG[k]}
    unk=${RDT_P_UNK[k]}
    if ((RDT_P_SUB[k])); then
      no=${#RDT_ORIGINS[@]}
      unk=$rdt_cd_unknown
    fi
    ((again || RDT_P_SUB[k])) && groups=$RDT_LN_N
    ((groups)) || continue
    p="${RDT_P_TEXT[k]//\\//}"
    rdt_ln_name_mktemp_owner_to p "${RDT_P_WORD[k]}" "$p"
    slash=0
    [[ "$p" == */ || "$p" == */. ]] && slash=1
    rdt_ln_absolute "$p" "${RDT_P_Q[k]}" "$no"
    glob=$RDT_PL_GLOB
    paths=(${RDT_LN_ABS[@]+"${RDT_LN_ABS[@]}"})
    ((RDT_LN_RELATIVE && unk)) && continue
    walked=()
    for p in ${paths[@]+"${paths[@]}"}; do
      ((slash || RDT_P_WT[k])) && p+=/
      rdt_ln_walk "" "$p" 0 "$glob"
    done
  done
}
