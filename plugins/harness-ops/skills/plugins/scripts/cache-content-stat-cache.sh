# shellcheck shell=bash disable=SC2154,SC2034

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

  local -a b_full=() b_owner=() b_rel=() extra_probe=() specs=()
  local -A extra_seen=() diff_list=() miss_list=() extra_list=() n_differ_map=() n_missing_map=()
  local awk_rc=0 stat_cache_dirty=0 walk_used_stat=$WALK_WITH_STAT tree_rc=0
  local s="${uniq_shas[0]}"

  for ((gi = 0; gi < ${#g_sha[@]}; gi++)); do
    specs+=("${g_dir[gi]}")
  done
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
  awk_rc=0
  LC_ALL=C awk -F $'\x1f' \
    -v f_meta="$SPOOL.meta" \
    -v f_cache="$cache_in" \
    -v f_tree="$SPOOL.tree" \
    -v f_find="$SPOOL.find" \
    -v hdr="$expected_hdr" \
    -v use_stat="$walk_used_stat" \
    -v want_cache="$((walk_used_stat && ${#stat_cache_file} > 0 ? 1 : 0))" \
    -v hits_out="$SPOOL.hits" \
    '
    function check_ctrl(s) {
      if (index(s, "\001") > 0 || index(s, "\036") > 0 || index(s, "\037") > 0) exit 42
    }
    FILENAME == f_meta {
      if (NF != 6) exit 42
      k = $2; sha[k] = $3; sdir[k] = $4; root[k] = $5; ver[k] = $6
      check_ctrl(sdir[k]); check_ctrl(root[k]); check_ctrl(ver[k])
      ikey[k] = $5 "\037" $6 "\037" $3 "\037" $4
      ks[++nk] = k
      sdir_ks[$4] = (sdir_ks[$4] == "" ? k : sdir_ks[$4] " " k)
      sdir_set[$4] = 1
      root_ks[$5] = (root_ks[$5] == "" ? k : root_ks[$5] " " k)
      root_set[$5] = 1
      checked_ikey[ikey[k]] = 1
      next
    }
    FILENAME == f_cache {
      if (FNR == 1) {
        if ($0 == hdr) cache_ok = 1
        else { cache_ok = 0; dirty = 1 }
        next
      }
      if (!cache_ok) next
      if ($1 == "I") {
        ridx = $2; rwsec = $3
        if (rwsec !~ /^[0-9]+$/) next
        rk = $4 "\037" $5 "\037" $6 "\037" $7
        idx_key[ridx] = rk
        loaded_wsec[rk] = rwsec + 0
        if (!(rk in checked_ikey)) {
          pres_i[++npres_i] = ridx
          pres_hdr[ridx] = rwsec "\037" rk
          keep_pres[ridx] = 1
        }
      } else if ($1 == "F") {
        ridx = $2; rrel = $3; rsig = $4; rblob = $5
        rk = idx_key[ridx]
        if (rk == "" || rrel == "" || rsig == "" || rblob == "") next
        cached_sig[rk "\037" rrel] = rsig
        cached_blob[rk "\037" rrel] = rblob
        if (ridx in keep_pres) {
          pres_f[++npres_f] = ridx "\037" rrel "\037" rsig "\037" rblob
        }
      }
      next
    }
    FILENAME == f_tree {
      check_ctrl($0)
      if ($0 == "") next
      tb = index($0, "\t")
      if (tb == 0) next
      meta = substr($0, 1, tb - 1)
      if (index(meta, " blob ") == 0) next
      path_rel = substr($0, tb + 1)
      check_ctrl(path_rel)
      nparts = split(meta, mp_arr, " ")
      blob = mp_arr[nparts]
      n_own = 0
      if (path_rel in sdir_set) own[++n_own] = path_rel
      sl = path_rel
      while ((p = match(sl, /\/[^\/]*$/)) > 0) {
        sl = substr(sl, 1, p - 1)
        if (sl in sdir_set) own[++n_own] = sl
      }
      for (oi = 1; oi <= n_own; oi++) {
        o = own[oi]
        rel = substr(path_rel, length(o) + 2)
        tcount[o]++
        trel[o, tcount[o]] = rel
        tblob[o "\037" rel] = blob
      }
      next
    }
    FILENAME == f_find {
      if ($0 == "") next
      if (use_stat) {
        if (NF != 2) exit 42
        f = $1
        sig = $2
      } else {
        f = $0
        sig = ""
      }
      check_ctrl(f)
      sl = f
      fr = ""
      while ((p = match(sl, /\/[^\/]*$/)) > 0) {
        sl = substr(sl, 1, p - 1)
        if (sl in root_set) { fr = sl; break }
      }
      if (fr == "") next
      rel = substr(f, length(fr) + 2)
      n_rk = split(root_ks[fr], rk_arr, " ")
      for (ri = 1; ri <= n_rk; ri++) {
        k = rk_arr[ri]
        o = sdir[k]
        if (!(o in tcount)) continue
        tk = o "\037" rel
        if (!(tk in tblob)) {
          extra_n[k]++
          extra_rel[k, extra_n[k]] = rel
          continue
        }
        seen_file[k "\037" rel] = 1
        if (use_stat && substr(sig, 1, 2) == "l|") {
          print "LINK\037" k "\037" rel "\037" f "\037" tblob[tk]
          continue
        }
        if (use_stat && want_cache && index(rel, "\r") == 0) {
          ik = ikey[k]
          wsec = loaded_wsec[ik]
          if (wsec > 0 && cached_sig[ik "\037" rel] == sig) {
            split(sig, sp, "|")
            ms = sp[3]; sub(/\..*$/, "", ms)
            cs = sp[4]; sub(/\..*$/, "", cs)
            if (ms ~ /^[0-9]+$/ && cs ~ /^[0-9]+$/ && (ms + 0) < wsec && (cs + 0) < wsec && cached_blob[ik "\037" rel] == tblob[tk]) {
              hit_n[k]++
              hit_line[k, hit_n[k]] = rel "\037" sig "\037" tblob[tk]
              continue
            }
          }
        }
        print "HASH\037" k "\037" rel "\037" f "\037" tblob[tk] "\037" sig
        rehashed[k] = 1
        dirty = 1
      }
      next
    }
    END {
      if (want_cache && !cache_ok) dirty = 1
      for (ki = 1; ki <= nk; ki++) {
        k = ks[ki]
        o = sdir[k]
        if (!(o in tcount)) {
          print "NOSRC\037" k
          continue
        }
        if (want_cache && !(ikey[k] in loaded_wsec)) {
          dirty = 1
          rehashed[k] = 1
        }
        tc = tcount[o]
        for (ti = 1; ti <= tc; ti++) {
          rel = trel[o, ti]
          if (!((k "\037" rel) in seen_file)) {
            print "MISS\037" k "\037" rel
          }
        }
        ec = extra_n[k] + 0
        for (ei = 1; ei <= ec; ei++) {
          rel = extra_rel[k, ei]
          print "EXTRA\037" k "\037" rel "\037" o "/" rel
        }
      }
      if (dirty) {
        print "DIRTY"
        if (want_cache) {
          for (pi = 1; pi <= npres_i; pi++) {
            print "PI\037" pres_i[pi] "\037" pres_hdr[pres_i[pi]] > hits_out
          }
          for (pf = 1; pf <= npres_f; pf++) {
            print "PF\037" pres_f[pf] > hits_out
          }
          for (ki = 1; ki <= nk; ki++) {
            k = ks[ki]
            if (!(sdir[k] in tcount)) continue
            ik = ikey[k]
            print "KW\037" k "\037" (rehashed[k] ? 1 : 0) "\037" (loaded_wsec[ik] + 0) > hits_out
            hn = hit_n[k] + 0
            for (hi = 1; hi <= hn; hi++) {
              print "HF\037" k "\037" hit_line[k, hi] > hits_out
            }
          }
          close(hits_out)
        }
      }
    }
    ' "$SPOOL.meta" "$cache_in" "$SPOOL.tree" "$SPOOL.find" >"$SPOOL.plan" || awk_rc=$?

  ((awk_rc == 0)) || return 1

  local ptag prest pk prel pfull ptblob psig pprobe one_hash link_target pline
  local -a b_expected=() b_file_sig=()
  local -A k_has_batch=()
  while IFS= read -r pline; do
    [[ -n "$pline" ]] || continue
    ptag="${pline%%$'\x1f'*}"
    prest="${pline#*$'\x1f'}"
    case "$ptag" in
      DIRTY) stat_cache_dirty=1 ;;
      NOSRC) i_verdict["$prest"]="no-source-at-sha" ;;
      MISS)
        pk="${prest%%$'\x1f'*}"
        prel="${prest#*$'\x1f'}"
        n_missing_map["$pk"]=$((${n_missing_map[$pk]:-0} + 1))
        miss_list["$pk"]+="$prel"$'\x1e'
        ;;
      EXTRA)
        pk="${prest%%$'\x1f'*}"
        prest="${prest#*$'\x1f'}"
        prel="${prest%%$'\x1f'*}"
        pprobe="${prest#*$'\x1f'}"
        extra_list["$pk"]+="$prel"$'\x1e'
        [[ -n "${extra_seen[$pprobe]+set}" ]] || {
          extra_seen["$pprobe"]=1
          extra_probe+=("$pprobe")
        }
        ;;
      LINK)
        pk="${prest%%$'\x1f'*}"
        prest="${prest#*$'\x1f'}"
        prel="${prest%%$'\x1f'*}"
        prest="${prest#*$'\x1f'}"
        pfull="${prest%%$'\x1f'*}"
        ptblob="${prest#*$'\x1f'}"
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
        pk="${prest%%$'\x1f'*}"
        prest="${prest#*$'\x1f'}"
        prel="${prest%%$'\x1f'*}"
        prest="${prest#*$'\x1f'}"
        pfull="${prest%%$'\x1f'*}"
        prest="${prest#*$'\x1f'}"
        ptblob="${prest%%$'\x1f'*}"
        psig="${prest#*$'\x1f'}"
        if ((! walk_used_stat)) && [[ -L "$pfull" ]]; then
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
          continue
        fi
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
        if [[ "$line" == "$h_exp" ]]; then
          [[ -z "${b_file_sig[hi]}" ]] || verified_new_lines+=("HF"$'\x1f'"$h_k"$'\x1f'"$h_rel"$'\x1f'"${b_file_sig[hi]}"$'\x1f'"$h_exp")
        else
          filtered=""
          if git_to filtered -C "$install_loc_native" hash-object \
            --path "${i_srcdir[h_k]}/$h_rel" -- "${b_full[hi]}" 2>/dev/null &&
            [[ "$filtered" == "$h_exp" ]]; then
            [[ -z "${b_file_sig[hi]}" ]] || verified_new_lines+=("HF"$'\x1f'"$h_k"$'\x1f'"$h_rel"$'\x1f'"${b_file_sig[hi]}"$'\x1f'"$h_exp")
          else
            n_differ_map["$h_k"]=$((${n_differ_map[$h_k]:-0} + 1))
            diff_list["$h_k"]+="$h_rel"$'\x1e'
          fi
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

  local verdict n_differ n_missing n_extra d_rest d_item
  for ((k = 0; k < n; k++)); do
    verdict="${i_verdict[k]}"
    local -a paths=()
    n_differ=0
    n_missing=0
    n_extra=0
    if [[ -z "$verdict" ]]; then
      n_differ=${n_differ_map[$k]:-0}
      n_missing=${n_missing_map[$k]:-0}
      d_rest="${diff_list[$k]:-}"
      while [[ -n "$d_rest" ]]; do
        d_item="${d_rest%%$'\x1e'*}"
        d_rest="${d_rest#*$'\x1e'}"
        paths+=("differs: $d_item")
      done
      d_rest="${miss_list[$k]:-}"
      while [[ -n "$d_rest" ]]; do
        d_item="${d_rest%%$'\x1e'*}"
        d_rest="${d_rest#*$'\x1e'}"
        paths+=("missing-from-cache: $d_item")
      done
      d_rest="${extra_list[$k]:-}"
      while [[ -n "$d_rest" ]]; do
        d_item="${d_rest%%$'\x1e'*}"
        d_rest="${d_rest#*$'\x1e'}"
        pprobe="${i_srcdir[k]}/$d_item"
        [[ -z "${ignored[$pprobe]+set}" ]] || continue
        n_extra=$((n_extra + 1))
        paths+=("extra-in-cache: $d_item")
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
        if LC_ALL=C awk -F $'\x1f' -v f_ok="$SPOOL.ok" -v f_hits="$SPOOL.hits" -v hdr="$expected_hdr" -v now_sec="$scan_start_sec" '
          BEGIN { print hdr; next_idx = 0 }
          FILENAME == f_ok {
            k = $2; ik = $3 "\037" $4 "\037" $5 "\037" $6
            if (!(ik in seen_ik)) {
              seen_ik[ik] = 1
              ok_k[k] = ik
            }
            next
          }
          FILENAME == f_hits {
            if ($1 == "PI") {
              old_i = $2
              keep_map[old_i] = next_idx
              print "I\037" next_idx "\037" $3 "\037" $4 "\037" $5 "\037" $6 "\037" $7
              next_idx++
            } else if ($1 == "PF") {
              old_i = $2
              if (old_i in keep_map) {
                print "F\037" keep_map[old_i] "\037" $3 "\037" $4 "\037" $5
              }
            } else if ($1 == "KW") {
              k = $2; reh = $3 + 0; lw = $4 + 0
              if (k in ok_k) {
                k_idx[k] = next_idx
                wsec = (reh || lw <= 0) ? now_sec : lw
                print "I\037" next_idx "\037" wsec "\037" ok_k[k]
                next_idx++
              }
            } else if ($1 == "HF") {
              k = $2
              if (k in k_idx) {
                print "F\037" k_idx[k] "\037" $3 "\037" $4 "\037" $5
              }
            }
          }
        ' "$SPOOL.ok" "$SPOOL.hits" >"$tmp_cache" 2>/dev/null; then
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
