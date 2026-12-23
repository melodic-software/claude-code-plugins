#!/usr/bin/env bash
cache_init() {
  local c_path c_rest c_stamp
  cache_file="$1/verdict-cache.tsv"
  cache_now="$2"
  cache_run="${3##*/}"
  cache_on="$4"
  cache_max_age=$((7 * 86400))
  cached=0
  declare -gA CACHE_ROW=() CACHE_NEW=() CACHE_SEEN=() cache_cand=()
  proof_mode=proof
  "$5" && proof_mode=offline
  shift 5
  logic_id="$(cat -- "$@" 2>/dev/null | cksum)" || logic_id=""
  logic_id="${logic_id// /:}"
  [[ -n "$logic_id" && -f "$cache_file" && -r "$cache_file" ]] || return 0
  while IFS=$'\t' read -r c_path c_rest; do
    IFS=$'\t' read -r _ c_stamp _ <<<"$c_rest"
    [[ -n "$c_path" && "$c_stamp" =~ ^[0-9]+$ ]] || continue
    ((c_stamp <= cache_now && cache_now - c_stamp < cache_max_age)) || continue
    CACHE_ROW["$c_path"]="$c_rest"
  done <"$cache_file"
}

file_id() {
  if [[ -e "$1" ]]; then
    stat -c '%i:%s:%Y:%Z' -- "$1" 2>/dev/null || stat -f '%i:%z:%m:%c' -- "$1" 2>/dev/null
  else
    printf 'none'
  fi
}

cache_repo_ids() {
  repo_inc_id="$(file_id "$1/.worktreeinclude")"
  repo_refs_id="$(git -C "$1" for-each-ref --format='%(objectname) %(refname)' refs/remotes | cksum)" || repo_refs_id=""
  repo_refs_id="${repo_refs_id// /:}"
}

verdict_key() {
  local p="$1" gd idx
  VKEY=""
  [[ -n "$logic_id" && "$p" != *[$'\t\n']* ]] || return 1
  gd="$(git -C "$p" rev-parse --absolute-git-dir 2>/dev/null)" || return 1
  gd="${gd%$'\r'}"
  idx="$(file_id "$gd/index")"
  [[ -n "$idx" && "$idx" != none ]] || return 1
  VKEY="$2|${FACT["$p|upstream"]:-}|$proof_mode|$idx|$(file_id "$gd/carried.index")|$(file_id "$p/.worktreeinclude")|$repo_inc_id|$logic_id"
  case "$3" in
    "review stranded" | "keep not-landed")
      [[ -n "$repo_refs_id" ]] || return 1
      VKEY+="|$repo_refs_id"
      ;;
    *) ;;
  esac
}

cache_hit() {
  local p="$1" c_key c_stamp c_run c_detail
  CACHE_SEEN["$p"]=1
  $cache_on && [[ -n "${CACHE_ROW[$p]+x}" ]] || return 1
  IFS=$'\t' read -r c_key c_stamp c_run c_verdict c_reason c_detail <<<"${CACHE_ROW[$p]}" || return 1
  verdict_key "$p" "$2" "$c_verdict $c_reason" && [[ "$c_key" == "$VKEY" ]] || return 1
  DETAIL["$p"]="$c_detail"
  set_fact "$p" worktree-reap cache hit
  set_fact "$p" worktree-reap cached_at "$c_stamp"
  set_fact "$p" worktree-reap cached_from "$c_run"
  CACHE_NEW["$p"]="${CACHE_ROW[$p]}"
  cached=$((cached + 1))
}

cache_store() {
  local p="$1" detail
  [[ -n "${cache_cand[$p]+x}" ]] || return 0
  case "$3 $4" in
    "review stranded" | "review no-manifest" | "review carried-edited" | "keep dirty" | "keep not-landed")
      detail="${DETAIL[$p]:-}"
      detail="${detail//$'\t'/ }"
      verdict_key "$p" "$2" "$3 $4" &&
        CACHE_NEW["$p"]="$VKEY"$'\t'"$cache_now"$'\t'"$cache_run"$'\t'"$3"$'\t'"$4"$'\t'"${detail//$'\n'/ }"
      ;;
    *) ;;
  esac
}

cache_write() {
  local p cache_tmp="$cache_file.$$"
  [[ -n "$logic_id" ]] || return 0
  if ! {
    for p in "${!CACHE_ROW[@]}"; do
      [[ -n "${CACHE_SEEN[$p]+x}" ]] || printf '%s\t%s\n' "$p" "${CACHE_ROW[$p]}"
    done
    for p in "${!CACHE_NEW[@]}"; do
      printf '%s\t%s\n' "$p" "${CACHE_NEW[$p]}"
    done
  } >"$cache_tmp" || ! mv -f -- "$cache_tmp" "$cache_file"; then
    rm -f -- "$cache_tmp"
    printf '  could not write the verdict cache %s\n' "$cache_file"
  fi
}
