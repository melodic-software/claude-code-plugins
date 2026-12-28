function assign(L,   i, l, k, f, fidx, nf_opt, has_base, base_work, opt_work, rem, best_f, best_ratio, ratio, cur, base_lo, base_hi, base_P, opt_lo, opt_hi, opt_P, d, num_dom, d_idx, di, thresh, target_l, best_m, m, has_media) {
  delete load; delete cnt; delete items; delete has
  delete serial_sec; delete wk; delete dom_work; delete dom_seen; delete dom_cnt; delete dom_list
  delete part_has_opt; delete fam_parts; delete fam_lo; delete fam_hi
  for (l = 0; l < L; l++) {
    load[l] = 0; cnt[l] = 0; serial_sec[l] = 0; dom_cnt[l] = 0; part_has_opt[l] = 0
    for (k = 0; k < workers; k++) wk[l, k] = 0
  }
  if (L == 1) {
    for (i = 1; i <= n; i++) place_suite(0, i)
  } else {
    nf_opt = 0; has_base = 0; base_work = 0; opt_work = 0; opt_cnt = 0
    for (fidx = 1; fidx <= nfam; fidx++) {
      f = fam_names[fidx]
      if (f == "base") { has_base = 1; base_work = fam_work[f] }
      else { nf_opt++; opt_work += fam_work[f]; opt_cnt += fam_cnt[f] }
    }
    if (has_base && nf_opt > 0) {
      opt_P = 1
      base_P = L - 1
      while (opt_P < opt_cnt && base_P > 1 && (opt_work / opt_P) > 0.85 * (base_work / base_P)) {
        opt_P++
        base_P--
      }
      if (base_P > fam_cnt["base"]) {
        opt_P += base_P - fam_cnt["base"]
        base_P = fam_cnt["base"]
      }
    } else if (has_base) {
      opt_P = 0; base_P = L
    } else {
      opt_P = L; base_P = 0
    }
    opt_lo = 0; opt_hi = opt_P - 1
    base_lo = opt_P; base_hi = L - 1
    if (opt_P > 0) {
      if (nf_opt <= opt_P && !pool_small_families) {
        for (fidx = 1; fidx <= nfam; fidx++) {
          f = fam_names[fidx]
          if (f != "base") fam_parts[f] = 1
        }
        rem = opt_P - nf_opt
        while (rem > 0) {
          best_f = ""; best_ratio = -1
          for (fidx = 1; fidx <= nfam; fidx++) {
            f = fam_names[fidx]
            if (f == "base" || fam_parts[f] >= fam_cnt[f]) continue
            ratio = fam_work[f] / fam_parts[f]
            if (ratio > best_ratio) { best_ratio = ratio; best_f = f }
          }
          if (best_f == "") break
          fam_parts[best_f]++
          rem--
        }
        cur = opt_lo
        for (fidx = 1; fidx <= nfam; fidx++) {
          f = fam_names[fidx]
          if (f == "base") continue
          fam_lo[f] = cur
          fam_hi[f] = cur + fam_parts[f] - 1
          cur += fam_parts[f]
        }
        for (i = 1; i <= n; i++) {
          if (fam[i] != "base") place_in_range(fam_lo[fam[i]], fam_hi[fam[i]], i)
        }
      } else {
        delete of_order; k = 0
        for (fidx = 1; fidx <= nfam; fidx++) {
          f = fam_names[fidx]
          if (f != "base") of_order[++k] = f
        }
        sort_by_work(of_order, k, fam_work)
        cur = opt_lo
        for (di = 1; di <= k; di++) {
          f = of_order[di]
          if (di == 1 && fam_work[f] > 1.2 * (opt_work / opt_P) && opt_P >= 3) {
            sub_p = int((opt_P * fam_work[f]) / opt_work + 0.5)
            if (sub_p < 2) sub_p = 2
            if (sub_p >= opt_P) sub_p = opt_P - 1
            for (i = 1; i <= n; i++) if (fam[i] == f) place_in_range(opt_lo, opt_lo + sub_p - 1, i)
            cur = opt_lo + sub_p
          } else {
            target_l = cur
            best_m = part_makespan(cur)
            for (l = cur + 1; l <= opt_hi; l++) {
              m = part_makespan(l)
              if (m < best_m || (m == best_m && load[l] < load[target_l])) { target_l = l; best_m = m }
            }
            for (i = 1; i <= n; i++) if (fam[i] == f) place_suite(target_l, i)
          }
        }
      }
    }
    if (base_P > 0) {
      if (base_P == 1) {
        for (i = 1; i <= n; i++) if (fam[i] == "base") place_suite(base_lo, i)
      } else {
        delete bd_order; num_dom = 0
        for (d in base_dom_work) bd_order[++num_dom] = d
        sort_by_work(bd_order, num_dom, base_dom_work)
        thresh = 1.15 * (base_work / base_P)
        for (d_idx = 1; d_idx <= num_dom; d_idx++) {
          d = bd_order[d_idx]
          if (base_dom_work[d] <= thresh) {
            target_l = base_lo
            best_load = load[base_lo]
            for (l = base_lo + 1; l <= base_hi; l++) {
              if (load[l] < best_load || (load[l] == best_load && part_makespan(l) < part_makespan(target_l))) {
                target_l = l
                best_load = load[l]
              }
            }
            for (i = 1; i <= n; i++) if (fam[i] == "base" && dom[i] == d) place_suite(target_l, i)
          }
        }
        for (d_idx = 1; d_idx <= num_dom; d_idx++) {
          d = bd_order[d_idx]
          if (base_dom_work[d] > thresh) {
            for (i = 1; i <= n; i++) if (fam[i] == "base" && dom[i] == d) place_in_range(base_lo, base_hi, i)
          }
        }
      }
    }
  }
  if (coinstall && lane == "bash") {
    has_media = -1
    for (l = 0; l < L; l++) if ((l, "media-and-video") in dom_seen) { has_media = l; break }
    if (has_media < 0) has_media = 0
    has[has_media, "animation"] = 1
    has[has_media, "demovideo"] = 1
    has[has_media, "mediarender"] = 1
  }
  return L
}
