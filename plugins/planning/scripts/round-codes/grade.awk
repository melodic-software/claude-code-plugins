function emphasis(line, lno, allow_bold,    t) {
  if (line ~ /^[ \t]*>/) return
  t = line
  gsub(/`[^`]*`/, "", t)
  gsub(/[^ \t()`]*[\/.][^ \t()`]*:[0-9][0-9,-]*/, "", t)
  if (!allow_bold && (t ~ /\*\*[^ *]/ || t ~ /(^|[^A-Za-z0-9_])__[^ _]/)) {
    missing++
    printf "emphasis=%d\n", lno
    return
  }
  gsub(/\*\*|__/, "", t)
  if (t ~ /(^|[^*A-Za-z0-9])\*[^ *]([^*]*[^ *])?\*([^*A-Za-z0-9]|$)/ ||
    t ~ /(^|[^A-Za-z0-9_])_[^ _]([^_]*[^ _])?_([^A-Za-z0-9_]|$)/ || t ~ /~~/) {
    missing++
    printf "emphasis=%d\n", lno
  }
}

FNR == 1 && NR > 1 && in_fence { exit 4 }

{
  sub(/\r$/, "")
  if (quoted_fence($0) || in_fence) next
}

FILENAME == ledger_file {
  if ($0 ~ /^#+[ \t]/) {
    in_matrix = ($0 ~ /^##[ \t]+Terminology matrix[ \t]*$/)
    in_register = ($0 ~ /^##[ \t]+Open-question register[ \t]*$/)
  }
  if (in_matrix && $0 ~ /^[ \t]*\|/) {
    t = $0
    sub(/^[ \t]*\|[ \t]*/, "", t)
    sub(/[ \t]*\|.*/, "", t)
    gsub(/[`*_]/, "", t)
    t = tolower(t)
    if (t != "" && t != "term" && t !~ /^[-: ]+$/) add_term(t)
    next
  }
  if ($0 ~ /^[ \t]*- [QCFSP][0-9]+[ \t]*\|/) {
    c = $0
    sub(/^[ \t]*- /, "", c)
    sub(/[ \t]*\|.*/, "", c)
    add_code(c, 0)
    if (in_register && c ~ /^Q[0-9]+$/) {
      nf = split($0, rcols, "|")
      if (nf >= 4) {
        rst = tolower(rcols[2])
        gsub(/^[ \t]+|[ \t]+$/, "", rst)
        rtitle = rcols[4]
        gsub(/^[ \t]+|[ \t]+$/, "", rtitle)
        if (rst == "open" && rtitle != "") set_qtitle(c, rtitle, "")
      }
    }
    in_gloss = 0
    next
  }
  if ($0 ~ /^\*\*Session shorthand:\*\*[ \t]*$/) { in_gloss = 1; next }
  if (in_gloss) {
    if ($0 ~ /^[ \t]*$/) next
    if ($0 !~ /^[ \t]*- [^:]+:/) { in_gloss = 0; next }
    t = $0
    sub(/^[ \t]*- /, "", t)
    sub(/:.*/, "", t)
    gsub(/[`*_]/, "", t)
    gsub(/^[ \t]+|[ \t]+$/, "", t)
    add_code(tolower(t), 1)
  }
  next
}

pass == 1 {
  p1_q = question_id($0)
  if (p1_q != "") {
    add_code(p1_q, 0)
    if (first_round_q == "") first_round_q = p1_q
    if (!(p1_q in round_q_ord)) round_q_ord[p1_q] = ++n_round_q
    p1_topic = ""
    p1_title = $0
    sub(/^[^A-Za-z0-9]*Q[0-9]+/, "", p1_title)
    if (match(p1_title, /^ \([^()]*\):/)) {
      p1_topic = substr(p1_title, 3, RLENGTH - 4)
      p1_title = substr(p1_title, RLENGTH + 1)
    } else {
      sub(/^[.):][ \t]*/, "", p1_title)
    }
    gsub(/[`*_]/, "", p1_title)
    gsub(/^[ \t]+|[ \t]+$/, "", p1_title)
    set_qtitle(p1_q, p1_title, p1_topic)
    p1_block = p1_q
    p1_in_ctx = 0
    next
  }
  if (p1_block != "") {
    if (has_label($0, "Context")) {
      p1_in_ctx = 1
      p1_after = after_label($0)
      if (p1_after ~ /[^ \t]/) extract_ctx_terms(p1_after)
    } else if (is_answer($0)) {
      p1_in_ctx = 0
    } else if (p1_in_ctx) {
      extract_ctx_terms($0)
    }
  }
  next
}

function close_block(    i, combined) {
  if (!block_line) return
  if (block_answers != 1) {
    missing++
    printf "missing=%d:%s\n", block_line, (block_answers ? "single-recommendation" : "recommendation")
  }
  for (i = 1; i <= n_terms; i++) {
    if (tused[i] && !tctx[i]) {
      missing++
      printf "undefined=%d:%s\n", block_line, term[i]
    }
  }
  if (nr_line && !settles) {
    missing++
    printf "missing=%d:answer-settles\n", nr_line
  }
  if (rec_line) {
    if (basis_line || evid_line) {
      combined = basis_text " " evid_text
      if ((basis_line && is_uncheckable_basis(tolower(basis_text))) ||
        (evid_line && is_uncheckable_basis(tolower(evid_text))) ||
        !has_checkable_basis(combined)) {
        missing++
        printf "basis=%d:uncheckable\n", (basis_line ? basis_line : evid_line)
      }
    } else if (!has_checkable_basis(rec_text) && !ctx_has_source) {
      missing++
      printf "basis=%d:missing\n", rec_line
    }
    if (why_line && !why_cost) {
      missing++
      printf "missing=%d:why-cost\n", why_line
    }
    if (ctx_open_fact && !has_flips) {
      missing++
      printf "missing=%d:flips-if\n", rec_line
    }
    if (has_ctx && !ctx_today && block_title !~ /(^|[^a-z])((do|does) [^?]* mean( [^?]*)?\?|agree (a|the) term)([^a-z]|$)/) {
      printf "check=%d:today-line\n", block_line
    }
  }
}

{
  if (pacing == "single") prep_qwords()
  if (!block_line && has_label($0, "Scope check")) has_scope++
  if (block_line && is_answer($0)) block_answers++
}

{
  c = question_id($0)
  emphasis($0, FNR, c != "" || is_answer($0))
  if (c != "") {
    close_block()
    block_line = FNR
    block_id = c
    block_answers = 0
    nr_line = 0
    settles = 0
    rec_line = 0
    rec_text = ""
    basis_line = 0
    basis_text = ""
    evid_line = 0
    evid_text = ""
    has_flips = 0
    why_line = 0
    why_cost = 0
    ctx_has_source = 0
    ctx_open_fact = 0
    ctx_today = 0
    has_ctx = 0
    block_title = tolower($0)
    in_alt = 0
    delete ctx_line_sourced
    delete ctx_paths
    delete seen_ctx_path
    n_ctx_paths = 0
    delete used
    delete tused
    delete tctx
    in_ctx = 0
    if (++n_blocks > 1) printf "check=%d:own-context-terms\n", FNR
  }
  if (block_line) {
    if (has_label($0, "Context")) { in_ctx = 1; has_ctx = 1 }
    else if (is_answer($0)) in_ctx = 0
    if (has_label($0, "Alternatives") || $0 ~ /([ \t]|^)Alternatives:/) in_alt = 1
    if (in_ctx) {
      ctx_body = $0
      if (has_label($0, "Context")) ctx_body = after_label($0)
      if (ctx_body ~ /[^ \t]/) {
        csrc = is_ctx_line_sourced(ctx_body)
        if (csrc == 1) {
          ctx_has_source = 1
          record_ctx_paths(ctx_body)
        }
        if (match(ctx_body, /^[ \t]*[0-9]+[.)][ \t]+/)) {
          ck = substr(ctx_body, 1, RLENGTH)
          gsub(/[^0-9]/, "", ck)
          ctx_line_sourced[ck + 0] = csrc
        }
        clow = tolower(ctx_body)
        if (clow ~ /(^|[^a-z])(today|currently|at present|as it stands|right now|already|existing|exists?|there is no|there's no|(has|have) no|nothing)([^a-z]|$)/) ctx_today = 1
        if (clow ~ /(^|[^a-z])(not[ \t]+yet[ \t]+(known|verified|confirmed|measured|checked)|not[ \t]+known[ \t]+whether|unknown[ \t]+whether|unclear[ \t]+whether|unverified[ \t]+whether|uncertain[ \t]+whether|(has|have)[ \t]+not[ \t]+been[ \t]+(verified|confirmed|measured|checked)|do[ \t]+not[ \t]+know[ \t]+whether|don't[ \t]+know[ \t]+whether|none[ \t]+of[ \t]+your[ \t]+answers[ \t]+so[ \t]+far[ \t]+says[ \t]+whether)([^a-z]|$)/) {
          ctx_open_fact = 1
        }
      }
    }
    if (has_label($0, "No recommendation")) { nr_line = FNR; settles = 0 }
    else if (nr_line && has_label($0, "Your answer settles")) settles = 1
    if (has_label($0, "My recommendation")) {
      rec_line = FNR
      rec_text = after_label($0)
      printf "check=%d:existing-control\n", FNR
    }
    if (has_item_label($0, "Basis")) {
      if (!basis_line) basis_line = FNR
      basis_text = basis_text " " after_label($0)
    }
    if (has_item_label($0, "Evidence")) {
      if (!evid_line) evid_line = FNR
      evid_text = evid_text " " after_label($0)
    }
    if (rec_line && !in_alt && !why_line && has_item_label($0, "Why")) {
      why_line = FNR
      if (states_cost(after_label(tolower($0)))) why_cost = 1
    }
    if (rec_line && !in_alt && $0 ~ /^([^ -~]*[ \t]*|[ \t]*[-*+][ \t]+)(\*\*|__)?Costs?(\*\*|__)?:[ \t]*[^ \t]/) why_cost = 1
    if (has_item_label($0, "Flips if") || has_item_label($0, "Would change if")) {
      has_flips = 1
      if (has_item_label($0, "Flips if")) printf "check=%d:flips-if-fact\n", FNR
      if (is_uncheckable_flip(after_label($0))) {
        missing++
        printf "flips-if=%d:uncheckable\n", FNR
      }
    }
    if (pacing == "single" && (in_ctx || in_alt)) {
      check_single_overlap($0, FNR, block_id)
    }
    hay = tolower($0)
    for (i = 1; i <= n_terms; i++) {
      if (has_term(hay, term[i])) {
        tused[i] = 1
        if (in_ctx && defines_term(hay, term[i])) tctx[i] = 1
      }
    }
  } else if (pacing == "single" && $0 !~ /^[ \t]*$/) {
    if ($0 ~ /^[^ -~]*[ \t]*(#+[ \t]+)?(\*\*|__)?Round[ \t]+[0-9]/) restate_ok = 1
    else if (label_shaped($0) && !header_ok($0)) {
      missing++
      printf "extra=%d:single-header\n", FNR
    }
    else if (has_label($0, "Term")) {}
    else if (has_label($0, "Later")) {
      restate_ok = 0
      check_later_line($0, FNR)
    }
    else if (header_ok($0) || $0 ~ /^[^ -~]*[ \t]*---+[ \t]*$/) restate_ok = 0
    else if (restate_ok) restate_ok = 0
    else {
      missing++
      printf "extra=%d:single-header\n", FNR
    }
  } else if (label_shaped($0) && !header_ok($0)) {
    missing++
    printf "extra=%d:header\n", FNR
  }
  grade($0, FNR)
}

END {
  if (in_fence) exit 4
  close_block()
  if (cap && n_blocks > cap) {
    missing++
    printf "over-cap=%d\n", n_blocks
  }
  if (pacing == "single") print "check=1:single-pacing"
  if (has_scope != 1) { missing++; print "missing=1:" (has_scope ? "single-scope-check" : "scope-check") }
  printf "codes=%d bare=%d status=%s structure=%d\n", n_codes, bare, ((bare || missing) ? "fail" : "ok"), missing
  exit ((bare || missing) ? 1 : 0)
}
