# shellcheck shell=bash disable=SC2154,SC2034 # false-positive: cache-content-check.sh, which sources this file, shares these variables

WALK_WITH_STAT=1
case "${OSTYPE:-}" in
  darwin*) WALK_WITH_STAT=0 ;;
  *) ;;
esac

STAT_CACHE_DIR=""
if [[ "${CACHE_CONTENT_STAT_CACHE_DIR+set}" == "set" ]]; then
  case "$CACHE_CONTENT_STAT_CACHE_DIR" in
    "" | off | OFF | none | NONE | 0) STAT_CACHE_DIR="" ;;
    *) to_slashes_to STAT_CACHE_DIR "$CACHE_CONTENT_STAT_CACHE_DIR" ;;
  esac
elif [[ -n "${CLAUDE_PLUGIN_DATA:-}" ]]; then
  to_slashes_to STAT_CACHE_DIR "$CLAUDE_PLUGIN_DATA/cache-content-stat"
elif [[ -n "${XDG_CACHE_HOME:-}" ]]; then
  to_slashes_to STAT_CACHE_DIR "$XDG_CACHE_HOME/harness-ops/cache-content-stat"
elif [[ -n "${LOCALAPPDATA:-}" ]]; then
  to_slashes_to STAT_CACHE_DIR "$LOCALAPPDATA/harness-ops/cache-content-stat"
elif [[ -n "${HOME:-}" ]]; then
  to_slashes_to STAT_CACHE_DIR "$HOME/.cache/harness-ops/cache-content-stat"
fi
STAT_CACHE_DIR="${STAT_CACHE_DIR%/}"

encode_cache_stem_to() {
  local __ec_var="$1" __ec_in="$2" __ec_out="" __ec_i __ec_c __ec_hex
  local LC_ALL=C
  for ((__ec_i = 0; __ec_i < ${#__ec_in}; __ec_i++)); do
    __ec_c="${__ec_in:__ec_i:1}"
    case "$__ec_c" in
      [A-Za-z0-9._-]) __ec_out+="$__ec_c" ;;
      *)
        printf -v __ec_hex '_%02x' "'$__ec_c"
        __ec_out+="$__ec_hex"
        ;;
    esac
  done
  [[ -n "$__ec_out" ]] || __ec_out="_empty"
  printf -v "$__ec_var" '%s' "$__ec_out"
}

now_epoch_sec_to() {
  if [[ -n "${EPOCHSECONDS:-}" ]]; then
    printf -v "$1" '%s' "$EPOCHSECONDS"
  else
    local __ne_now
    __ne_now=$(date +%s 2>/dev/null) || __ne_now=""
    printf -v "$1" '%s' "$__ne_now"
  fi
}

walk_roots_chunked() {
  local -a __wrc_chunk=()
  local __wrc_len=0 __wrc_rt
  for __wrc_rt in "$@"; do
    if [[ ${#__wrc_chunk[@]} -gt 0 ]] && ((__wrc_len + ${#__wrc_rt} + 1 > 16000)); then
      walk_cache_roots "${__wrc_chunk[@]}"
      __wrc_chunk=()
      __wrc_len=0
    fi
    __wrc_chunk+=("$__wrc_rt")
    __wrc_len=$((__wrc_len + ${#__wrc_rt} + 1))
  done
  if [[ ${#__wrc_chunk[@]} -gt 0 ]]; then
    walk_cache_roots "${__wrc_chunk[@]}"
  fi
}

split_items_to() {
  local -n __si_out="$1"
  local -
  set -f
  local IFS=$'\x1e'
  # shellcheck disable=SC2206  # false-positive: the split is intended, and globbing is off
  __si_out=($2)
}

append_install_record() {
  local __air_k="$1" __air_verdict="$2" __air_diff="$3" __air_miss="$4" __air_extra="$5"
  shift 5
  case "$__air_verdict" in
    match) n_match=$((n_match + 1)) ;;
    stale-content)
      n_stale=$((n_stale + 1))
      stale_ids+="${i_id[__air_k]}"$'\n'
      ;;
    not-at-head) n_not_checked=$((n_not_checked + 1)) ;;
    *) n_unverifiable=$((n_unverifiable + 1)) ;;
  esac

  local j_id j_scope j_version j_sha j_path j_verdict paths_json="" p jp np=0
  json_string_to j_id "${i_id[__air_k]}"
  json_string_to j_scope "${i_scope[__air_k]}"
  json_string_to j_version "${i_version[__air_k]}"
  json_string_to j_sha "${i_sha[__air_k]}"
  json_string_to j_path "${i_ipath[__air_k]}"
  json_string_to j_verdict "$__air_verdict"

  for p in "$@"; do
    [[ -n "$p" ]] || continue
    np=$((np + 1))
    [[ $np -le $MAX_REPORTED_PATHS ]] || break
    json_string_to jp "$p"
    [[ $np -eq 1 ]] || paths_json+=","
    paths_json+="$jp"
  done

  [[ -z "$records_json" ]] || records_json+=","
  records_json+="{\"id\":$j_id,\"scope\":$j_scope,\"version\":$j_version,\"gitCommitSha\":$j_sha"
  records_json+=",\"installPath\":$j_path,\"verdict\":$j_verdict"
  records_json+=",\"differing\":$__air_diff,\"missing_from_cache\":$__air_miss,\"extra_in_cache\":$__air_extra"
  if [[ -n "$install_loc_native" && -d "$install_loc_native/.changes/${i_id[__air_k]%@*}" ]]; then
    records_json+=",\"unreleased_changes\":true"
  else
    records_json+=",\"unreleased_changes\":false"
  fi
  records_json+=",\"paths\":[$paths_json]}"
}

emit_marketplace_report() {
  if [[ -n "$IDS_MODE" ]]; then
    printf '%s' "$stale_ids"
    return 0
  fi
  local j_mp j_scope_out
  json_string_to j_mp "$mp"
  json_string_to j_scope_out "$SCOPE"
  printf '{"marketplace":%s,"scope":%s,"checked":%d,"match":%d,"stale_content":%d,"unverifiable":%d,"not_checked":%d,"skipped_absent_project_paths":%d,"installs":[%s]}' \
    "$j_mp" "$j_scope_out" "$checked" "$n_match" "$n_stale" "$n_unverifiable" "$n_not_checked" "$n_skipped" "$records_json"
}

try_stat_cache_fast_path() {
  ((${#uniq_shas[@]} == 1)) || return 1

  local scan_start_sec="" stat_cache_file=""
  local expected_hdr="V1"$'\x1f'"$install_loc_native"$'\x1f'"$mp_last_updated"
  if ((WALK_WITH_STAT)) && [[ -n "$STAT_CACHE_DIR" ]]; then
    now_epoch_sec_to scan_start_sec
    local mp_stem=""
    encode_cache_stem_to mp_stem "$mp"
    stat_cache_file="$STAT_CACHE_DIR/$mp_stem.stat-v1.tsv"
  fi

  local -a b_full=() b_owner=() b_rel=() extra_probe=() specs=("${g_dir[@]}")
  local -A extra_seen=() diff_list=() miss_list=() extra_list=() n_differ_map=() n_missing_map=()
  local awk_rc=0 stat_cache_dirty=0 walk_used_stat=$WALK_WITH_STAT tree_rc=0
  local s="${uniq_shas[0]}"

  git -C "$install_loc_native" ls-tree -r -z "$s" -- "${specs[@]}" >"$SPOOL.tree.z" 2>/dev/null || tree_rc=$?
  if [[ "$tree_rc" != "0" ]]; then
    for ((k = 0; k < n; k++)); do
      [[ -n "${i_verdict[k]}" ]] || i_verdict[k]="no-source"
      append_install_record "$k" "${i_verdict[k]}" 0 0 0
    done
    emit_marketplace_report
    return 0
  fi

  local -a roots=()
  local -A root_seen=()
  local rt
  for ((k = 0; k < n; k++)); do
    [[ -z "${i_verdict[k]}" ]] || continue
    rt="${i_root[k]}"
    [[ -n "${root_seen[$rt]+set}" ]] || {
      root_seen["$rt"]=1
      roots+=("$rt")
    }
  done

  if [[ ${#roots[@]} -gt 0 ]]; then
    local walk_rc=0
    walk_roots_chunked "${roots[@]}" | sort -z >"$SPOOL.find.z"
    walk_rc=${PIPESTATUS[0]}
    if ((walk_used_stat && walk_rc != 0)) && [[ ! -s "$SPOOL.find.z" ]]; then
      walk_used_stat=0
      WALK_WITH_STAT=0
      walk_roots_chunked "${roots[@]}" | sort -z >"$SPOOL.find.z"
    fi
  else
    : >"$SPOOL.find.z"
  fi

  LC_ALL=C tr '\n\0' '\001\n' <"$SPOOL.tree.z" >"$SPOOL.tree"
  LC_ALL=C tr '\n\0' '\001\n' <"$SPOOL.find.z" >"$SPOOL.find"

  : >"$SPOOL.meta"
  for ((k = 0; k < n; k++)); do
    [[ -z "${i_verdict[k]}" ]] || continue
    printf 'M\037%d\037%s\037%s\037%s\037%s\n' \
      "$k" "${i_sha[k]}" "${i_srcdir[k]}" "${i_root[k]}" "${i_version[k]}" >>"$SPOOL.meta"
  done

  local cache_in="/dev/null"
  [[ -n "$stat_cache_file" && -f "$stat_cache_file" && -r "$stat_cache_file" ]] && cache_in="$stat_cache_file"
  : >"$SPOOL.hits"
  LC_ALL=C awk -F $'\x1f' \
    -v f_meta="$SPOOL.meta" \
    -v f_cache="$cache_in" \
    -v f_tree="$SPOOL.tree" \
    -v f_find="$SPOOL.find" \
    -v hdr="$expected_hdr" \
    -v use_stat="$walk_used_stat" \
    -v want_cache="$((walk_used_stat && ${#stat_cache_file} > 0 ? 1 : 0))" \
    -v hits_out="$SPOOL.hits" \
    -f "$script_src_dir/stat-cache-plan.awk" "$SPOOL.meta" "$cache_in" "$SPOOL.tree" "$SPOOL.find" >"$SPOOL.plan" || awk_rc=$?

  ((awk_rc == 0)) || return 1

  local ptag pk prel pfull ptblob psig one_hash link_target
  local -a b_expected=() b_file_sig=()
  local -A k_has_batch=()
  while IFS=$'\x1f' read -r ptag pk prel pfull ptblob psig; do
    if [[ "$ptag" == HASH ]] && ((! walk_used_stat)) && [[ -L "$pfull" ]]; then
      ptag=LINK
    fi
    case "$ptag" in
      DIRTY) stat_cache_dirty=1 ;;
      NOSRC) i_verdict["$pk"]="no-source-at-sha" ;;
      MISS)
        n_missing_map["$pk"]=$((${n_missing_map[$pk]:-0} + 1))
        miss_list["$pk"]+="$prel"$'\x1e'
        ;;
      EXTRA)
        extra_list["$pk"]+="$prel"$'\x1e'
        [[ -n "${extra_seen[$pfull]+set}" ]] || {
          extra_seen["$pfull"]=1
          extra_probe+=("$pfull")
        }
        ;;
      LINK)
        link_target=$(readlink "$pfull" 2>/dev/null)
        one_hash=""
        if git_to one_hash -C "$install_loc_native" hash-object --stdin < <(printf '%s' "$link_target"); then
          if [[ "$one_hash" != "$ptblob" ]]; then
            n_differ_map["$pk"]=$((${n_differ_map[$pk]:-0} + 1))
            diff_list["$pk"]+="$prel"$'\x1e'
          fi
        else
          n_missing_map["$pk"]=$((${n_missing_map[$pk]:-0} + 1))
          miss_list["$pk"]+="$prel"$'\x1e'
        fi
        ;;
      HASH)
        b_full+=("$pfull")
        b_owner+=("$pk")
        b_rel+=("$prel")
        b_expected+=("$ptblob")
        b_file_sig+=("$psig")
        k_has_batch["$pk"]=1
        ;;
      *) ;;
    esac
  done <"$SPOOL.plan"

  local -a verified_new_lines=()
  if [[ ${#b_full[@]} -gt 0 ]]; then
    local batch_in="" hash_out="" line hi=0 h_k h_rel h_exp filtered
    local -a hash_lines=()
    printf -v batch_in '%s\n' "${b_full[@]}"
    if git_to hash_out -C "$install_loc_native" hash-object --stdin-paths <<<"${batch_in%$'\n'}"; then
      split_lines_to hash_lines "$hash_out"
      for line in ${hash_lines+"${hash_lines[@]}"}; do
        [[ $hi -lt ${#b_full[@]} ]] || break
        h_k="${b_owner[hi]}"
        h_rel="${b_rel[hi]}"
        h_exp="${b_expected[hi]}"
        filtered="$line"
        [[ "$line" == "$h_exp" ]] ||
          git_to filtered -C "$install_loc_native" hash-object \
            --path "${i_srcdir[h_k]}/$h_rel" -- "${b_full[hi]}" 2>/dev/null ||
          filtered=""
        if [[ "$filtered" == "$h_exp" ]]; then
          [[ -z "${b_file_sig[hi]}" ]] || verified_new_lines+=("HF"$'\x1f'"$h_k"$'\x1f'"$h_rel"$'\x1f'"${b_file_sig[hi]}"$'\x1f'"$h_exp")
        else
          n_differ_map["$h_k"]=$((${n_differ_map[$h_k]:-0} + 1))
          diff_list["$h_k"]+="$h_rel"$'\x1e'
        fi
        hi=$((hi + 1))
      done
    fi
    if ((hi < ${#b_full[@]})); then
      for ((k = 0; k < n; k++)); do
        [[ -z "${i_verdict[k]}" && -n "${k_has_batch[$k]+set}" ]] || continue
        i_verdict[k]="hash-batch-misaligned"
      done
    fi
  fi

  local -A ignored=()
  if [[ ${#extra_probe[@]} -gt 0 ]]; then
    local -a ignored_recs=()
    printf '%s\0' "${extra_probe[@]}" |
      git -C "$install_loc_native" check-ignore -z --no-index --stdin >"$SPOOL" 2>/dev/null
    spool_records_to ignored_recs
    for line in ${ignored_recs+"${ignored_recs[@]}"}; do
      [[ -n "$line" ]] || continue
      ignored["$line"]=1
    done
  fi

  local verdict n_differ n_missing n_extra item probe
  local -a items=()
  for ((k = 0; k < n; k++)); do
    verdict="${i_verdict[k]}"
    local -a paths=()
    n_differ=0
    n_missing=0
    n_extra=0
    if [[ -z "$verdict" ]]; then
      n_differ=${n_differ_map[$k]:-0}
      n_missing=${n_missing_map[$k]:-0}
      split_items_to items "${diff_list[$k]:-}"
      for item in ${items+"${items[@]}"}; do
        paths+=("differs: $item")
      done
      split_items_to items "${miss_list[$k]:-}"
      for item in ${items+"${items[@]}"}; do
        paths+=("missing-from-cache: $item")
      done
      split_items_to items "${extra_list[$k]:-}"
      for item in ${items+"${items[@]}"}; do
        probe="${i_srcdir[k]}/$item"
        [[ -z "${ignored[$probe]+set}" ]] || continue
        n_extra=$((n_extra + 1))
        paths+=("extra-in-cache: $item")
      done
      if [[ $((n_differ + n_missing + n_extra)) -gt 0 ]]; then
        verdict="stale-content"
      else
        verdict="match"
      fi
      i_verdict[k]="$verdict"
    fi
    append_install_record "$k" "$verdict" "$n_differ" "$n_missing" "$n_extra" "${paths[@]:-}"
  done

  if ((walk_used_stat && stat_cache_dirty)) && [[ -n "$stat_cache_file" && "$scan_start_sec" =~ ^[0-9]+$ && "$install_loc_native" != *[$'\n\r\x01\x1f']* && "$mp_last_updated" != *[$'\n\r\x01\x1f']* ]]; then
    if ((${#verified_new_lines[@]} > 0)); then
      printf '%s\n' "${verified_new_lines[@]}" >>"$SPOOL.hits"
    fi
    : >"$SPOOL.ok"
    for ((k = 0; k < n; k++)); do
      case "${i_verdict[k]}" in
        match | stale-content)
          printf 'OK\037%d\037%s\037%s\037%s\037%s\n' \
            "$k" "${i_root[k]}" "${i_version[k]}" "${i_sha[k]}" "${i_srcdir[k]}" >>"$SPOOL.ok"
          ;;
        *) ;;
      esac
    done
    if [[ -d "$STAT_CACHE_DIR" ]] || (umask 077 && mkdir -p "$STAT_CACHE_DIR") 2>/dev/null; then
      local tmp_cache=""
      if tmp_cache=$(umask 077 && mktemp "$STAT_CACHE_DIR/.stat-cache.XXXXXX" 2>/dev/null); then
        if LC_ALL=C awk -F $'\x1f' -v f_ok="$SPOOL.ok" -v f_hits="$SPOOL.hits" -v hdr="$expected_hdr" -v now_sec="$scan_start_sec" -f "$script_src_dir/stat-cache-merge.awk" "$SPOOL.ok" "$SPOOL.hits" >"$tmp_cache" 2>/dev/null; then
          mv -f "$tmp_cache" "$stat_cache_file" 2>/dev/null || rm -f "$tmp_cache" 2>/dev/null || true
        else
          rm -f "$tmp_cache" 2>/dev/null || true
        fi
      fi
    fi
  fi

  emit_marketplace_report
  return 0
}
