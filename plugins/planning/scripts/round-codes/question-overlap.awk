BEGIN {
  sw_n = split("a about after again all also am an and another any are as at be because been before being between both but by can could did do does doing done down each else every few for from get gets give given go goes going good got had has have having he her here hers him his how if in into is it its just keep keeps kept know known last less let like long made make makes may me more most much must my need needs never new next no none nor not now of off often on once one only or other our out over own per put same say says see seen set shall she should since so some still such take takes than that the their them then there these they thing things think this those through time to too two under until up us use used uses very want wants was way we well were what when where whether which while who why will with within without would yet you your", sw_a, " ")
  for (sw_i = 1; sw_i <= sw_n; sw_i++) stop[sw_a[sw_i]] = 1
}

function stem_word(w) {
  w = tolower(w)
  if (length(w) > 4 && w ~ /ies$/) sub(/ies$/, "y", w)
  else if (length(w) > 4 && w ~ /ied$/) sub(/ied$/, "y", w)
  else if (length(w) > 5 && w ~ /ing$/) sub(/ing$/, "", w)
  else if (length(w) > 4 && w ~ /ed$/) sub(/ed$/, "", w)
  else if (length(w) > 3 && w ~ /s$/ && w !~ /(ss|us|is)$/) sub(/s$/, "", w)
  return w
}

function tokenize_into(text, out_arr,    s, n, parts, i, p, st, cnt) {
  delete out_arr
  s = tolower(text)
  gsub(/[^a-z0-9]+/, " ", s)
  n = split(s, parts, " ")
  cnt = 0
  for (i = 1; i <= n; i++) {
    p = parts[i]
    if (length(p) < 3 || p ~ /^[0-9]+$/ || (p in stop)) continue
    st = stem_word(p)
    if (length(st) < 3 || (st in stop)) continue
    if (!(st in out_arr)) {
      out_arr[st] = 1
      cnt++
    }
  }
  return cnt
}

function set_qtitle(qid, title_text, topic_text) {
  if (qid == "") return
  if (!(qid in seen_q)) {
    seen_q[qid] = 1
    n_q++
    q_list[n_q] = qid
  }
  if (title_text != "") q_raw_title[qid] = title_text
  if (topic_text != "") q_raw_topic[qid] = topic_text
}

function prep_qwords(    i, qid, full_t, warr, w, k) {
  if (qwords_ready) return
  qwords_ready = 1
  for (i = 1; i <= n_q; i++) {
    qid = q_list[i]
    full_t = q_raw_title[qid] " " q_raw_topic[qid]
    qw_cnt[qid] = tokenize_into(full_t, warr)
    k = 0
    for (w in warr) {
      qw[qid, w] = 1
      k++
      qw_item[qid, k] = w
    }
    qt_cnt[qid] = tokenize_into(q_raw_topic[qid], warr)
    for (w in warr) qt[qid, w] = 1
  }
}

function check_later_line(line, lno,    ni, items, k, iw, icnt, qi, oj, tot, dist, w) {
  ni = split(after_label(line), items, /[,;]/)
  for (k = 1; k <= ni; k++) {
    icnt = tokenize_into(items[k], iw)
    if (icnt == 0) continue
    for (qi = 1; qi <= n_q; qi++) {
      oj = q_list[qi]
      if (oj == first_round_q) continue
      tot = 0
      dist = 0
      for (w in iw) {
        if ((oj, w) in qw) {
          tot++
          if (first_round_q == "" || !((first_round_q, w) in qw)) dist++
        }
      }
      if (dist >= 1 && (tot >= 2 || dist * 2 >= icnt)) {
        missing++
        printf "preview=%d:later:%s\n", lno, oj
        break
      }
    }
  }
}

function check_single_overlap(line, lno, cur_q,    lw, lcnt, qi, oj, m, w, dj_size, tot, dist, ttot, tdist) {
  if (line ~ /^[^ -~]*[ \t]*(\*\*|__)?(Context|Alternatives)(\*\*|__)?:[ \t]*$/) return
  if (tolower(line) ~ /something else that would change/) return
  lcnt = tokenize_into(line, lw)
  if (lcnt == 0) return
  for (qi = 1; qi <= n_q; qi++) {
    oj = q_list[qi]
    if (oj == cur_q) continue
    if ((cur_q in round_q_ord) && (oj in round_q_ord) && round_q_ord[oj] <= round_q_ord[cur_q]) continue
    dj_size = 0
    for (m = 1; m <= qw_cnt[oj]; m++) {
      w = qw_item[oj, m]
      if (!((cur_q, w) in qw)) dj_size++
    }
    tot = 0
    dist = 0
    ttot = 0
    tdist = 0
    for (w in lw) {
      if ((oj, w) in qw) {
        tot++
        if (!((cur_q, w) in qw)) dist++
      }
      if ((oj, w) in qt) {
        ttot++
        if (!((cur_q, w) in qw)) tdist++
      }
    }
    if ((qt_cnt[oj] > 0 && tdist >= 1 && (ttot >= 2 || qt_cnt[oj] == 1)) ||
      dist >= 2 ||
      (dj_size == 1 && dist == 1 && tot >= 2)) {
      missing++
      printf "preview=%d:overlap:%s\n", lno, oj
      return
    }
  }
}
