function check_ctrl(s) {
  if (index(s, "\001") > 0 || index(s, "\036") > 0 || index(s, "\037") > 0) exit 42
}
FILENAME == f_meta {
  if (NF != 6) exit 42
  k = $2; sha[k] = $3; sdir[k] = $4; root[k] = $5; ver[k] = $6
  check_ctrl(sdir[k]); check_ctrl(root[k]); check_ctrl(ver[k])
  ikey[k] = $5 "\037" $6 "\037" $3 "\037" $4
  ks[++nk] = k
  sdir_set[$4] = 1
  root_ks[$5] = (root_ks[$5] == "" ? k : root_ks[$5] " " k)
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
    if (sl in root_ks) { fr = sl; break }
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
