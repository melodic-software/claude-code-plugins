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
