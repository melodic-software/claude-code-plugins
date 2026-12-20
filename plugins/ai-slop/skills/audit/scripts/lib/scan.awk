BEGIN {
  for (j = 0; j < 256; j++) ORD[sprintf("%c", j)] = j
  n_minor = split("a an the and but or nor for so yet as at by if in into is it its not of off on onto over per than to up via vs with from", minor_list, " ")
  for (i_minor = 1; i_minor <= n_minor; i_minor++) MINOR[minor_list[i_minor]] = 1
  EM_DASH = "\342\200\224"
  CURLY_APOS = "\342\200\231"
  EMOJI_F0 = "\360\237"
  UTF8_E2 = "\342"
  UTF8_E280 = "\342\200"
  UTF8_NBSP = "\302\240"
  n_excl = 0
  n_prules = 0
  n_drules = 0
  n_all = 0
  total_files = 0
  declined_files = 0
  processed_targets = 0
  emitted_candidates = 0
  repo_root = ""
  repo_prefix = ""
  wording_combo_built = 0
  wording_combo = ""
  has_anchored_wording = 0
}

function find_glob_class_end(g, start, n,   j, cj, sep, k) {
  j = start + 1
  if (j <= n && (substr(g, j, 1) == "!" || substr(g, j, 1) == "^")) j++
  if (j <= n && substr(g, j, 1) == "]") j++
  while (j <= n) {
    cj = substr(g, j, 1)
    if (cj == "]") return j
    if (cj == "[" && j < n) {
      sep = substr(g, j + 1, 1)
      if (sep == ":" || sep == "." || sep == "=") {
        k = index(substr(g, j + 2), sep "]")
        if (k > 0) {
          j = j + 2 + k + 1
          continue
        }
      }
    }
    j++
  }
  return 0
}

function glob_to_ere(g,   out, i, n, c, close_pos) {
  out = "^"
  n = length(g)
  for (i = 1; i <= n; i++) {
    c = substr(g, i, 1)
    if (c == "\\") {
      if (i < n) {
        i++
        c = substr(g, i, 1)
      }
      if (index(".+(){}|^$[]?*\\", c) > 0) out = out "\\" c
      else out = out c
    } else if (c == "*") {
      while (i < n && substr(g, i + 1, 1) == "*") i++
      out = out ".*"
    } else if (c == "?") {
      out = out "."
    } else if (c == "[") {
      close_pos = find_glob_class_end(g, i, n)
      if (close_pos > 0) {
        if (substr(g, i + 1, 1) == "!") {
          out = out "[^" substr(g, i + 2, close_pos - i - 1)
        } else {
          out = out substr(g, i, close_pos - i + 1)
        }
        i = close_pos
      } else {
        out = out "\\["
      }
    } else if (index(".+(){}|^$", c) > 0) {
      out = out "\\" c
    } else {
      out = out c
    }
  }
  return out "$"
}

function find_ere_class_end(ere, start, n,   j, cj, sep, k) {
  j = start + 1
  if (j <= n && substr(ere, j, 1) == "^") j++
  if (j <= n && substr(ere, j, 1) == "]") j++
  while (j <= n) {
    cj = substr(ere, j, 1)
    if (cj == "]") return j
    if (cj == "[" && j < n) {
      sep = substr(ere, j + 1, 1)
      if (sep == ":" || sep == "." || sep == "=") {
        k = index(substr(ere, j + 2), sep "]")
        if (k > 0) {
          j = j + 2 + k + 1
          continue
        }
      }
    }
    j++
  }
  return 0
}

function fold_ci_class(body,   p, blen, neg, has_rb, has_dash, has_caret, out, c1, c2, o1, o2, lo, hi, sep, k, cname) {
  blen = length(body)
  p = 1
  neg = ""
  has_rb = 0
  has_dash = 0
  has_caret = 0
  out = ""
  if (p <= blen && substr(body, p, 1) == "^") {
    neg = "^"
    p++
  }
  while (p <= blen) {
    c1 = substr(body, p, 1)
    if (c1 == "[" && p < blen) {
      sep = substr(body, p + 1, 1)
      if (sep == ":" || sep == "." || sep == "=") {
        k = index(substr(body, p + 2), sep "]")
        if (k > 0) {
          cname = substr(body, p + 2, k - 1)
          if (sep == ":" && cname == "upper") out = out "[:lower:]"
          else if (sep != ":") out = out "[" sep tolower(cname) sep "]"
          else out = out substr(body, p, k + 3)
          p = p + 2 + k + 1
          continue
        }
      }
    }
    if (p + 2 <= blen && substr(body, p + 1, 1) == "-") {
      c2 = substr(body, p + 2, 1)
      o1 = ORD[c1]
      o2 = ORD[c2]
      if (o1 <= o2) {
        if (o2 < 65 || o1 > 90) {
          out = out (c1 == "\\" ? "\\\\" : c1) "-" (c2 == "\\" ? "\\\\" : c2)
        } else if (o1 >= 65 && o2 <= 90) {
          out = out tolower(c1) "-" tolower(c2)
        } else {
          if (o1 < 65) {
            out = out (o1 < 64 ? ((c1 == "\\" ? "\\\\" : c1) "-@") : "@")
          }
          lo = (o1 > 65) ? o1 : 65
          hi = (o2 < 90) ? o2 : 90
          out = out (lo < hi ? sprintf("%c-%c", lo + 32, hi + 32) : sprintf("%c", lo + 32))
          if (o2 > 90) {
            if (o2 == 91) out = out "["
            else if (o2 == 92) out = out "[\\\\"
            else {
              has_rb = 1
              out = out "[\\\\"
              if (o2 == 94) has_caret = 1
              else if (o2 > 94) out = out "^-" (c2 == "\\" ? "\\\\" : c2)
            }
          }
        }
        p += 3
        continue
      }
    }
    if (c1 == "-") has_dash = 1
    else if (c1 == "]") has_rb = 1
    else if (c1 == "^") has_caret = 1
    else if (c1 == "\\") out = out "\\\\"
    else out = out tolower(c1)
    p++
  }
  if (has_caret) {
    if (out != "" || has_rb) out = out "^"
    else if (has_dash) { out = "-^"; has_dash = 0 }
    else out = "\\^"
  }
  return "[" neg (has_rb ? "]" : "") out (has_dash ? "-" : "") "]"
}

function fold_ci_ere(ere,   out, i, n, c, next_c, close_pos) {
  out = ""
  n = length(ere)
  for (i = 1; i <= n; i++) {
    c = substr(ere, i, 1)
    if (c == "\\" && i < n) {
      next_c = substr(ere, i + 1, 1)
      if (ORD[next_c] >= 65 && ORD[next_c] <= 90) out = out tolower(next_c)
      else out = out "\\" next_c
      i++
    } else if (c == "[") {
      close_pos = find_ere_class_end(ere, i, n)
      if (close_pos > 0) {
        out = out fold_ci_class(substr(ere, i + 1, close_pos - i - 1))
        i = close_pos
      } else {
        out = out c
      }
    } else {
      out = out tolower(c)
    }
  }
  return out
}

function match_glob_pair(file, rel, e1, e2) {
  if (substr(e1, 1, 2) == "^/" && file ~ e1) return 1
  if (rel ~ e1) return 1
  if (e2 != "" && rel ~ e2) return 1
  return 0
}

function is_target_excluded(file, rel,   i) {
  for (i = 1; i <= n_excl; i++) {
    if (match_glob_pair(file, rel, EXCL_E1[i], EXCL_E2[i])) return 1
  }
  return 0
}

function is_rule_allowed(slug, file, rel,   n, i) {
  n = ALLOW_N[slug] + 0
  for (i = 1; i <= n; i++) {
    if (match_glob_pair(file, rel, ALLOW_E1[slug, i], ALLOW_E2[slug, i])) return 1
  }
  return 0
}

function rel_of(file) {
  if (repo_prefix != "" && index(file, repo_prefix) == 1) {
    return substr(file, length(repo_prefix) + 1)
  }
  return file
}

function fence_char(s) {
  if (substr(s, 1, 3) == "```") return "`"
  if (substr(s, 1, 3) == "~~~") return "~"
  return ""
}

function marker_len(s,   n) {
  if (s ~ /^[-*+]/) return 1
  n = 0
  while (n < 9 && substr(s, n + 1, 1) ~ /^[0-9]$/) n++
  if (n > 0 && (substr(s, n + 1, 1) == "." || substr(s, n + 1, 1) == ")")) return n + 1
  return 0
}

function stripped(s,   t) {
  t = s
  if (index(t, "`") > 0) gsub(/`[^`]*`/, "", t)
  if (index(t, "<!-- ") > 0) gsub(/<!-- ai-slop-ignore(-file|-start|-end)?(:[^>]*)? -->/, "", t)
  if (index(t, "\000") > 0) {
    gsub(/\000/, "", t)
    had_nul = 1
  }
  return t
}

function line_step(raw, lno,   has_cmt, ind, rest, fc, fi, ml, sp) {
  has_cmt = (index(raw, "<!-- ") > 0)
  if (!has_cmt && !gen_line && fence == "" && !ignored && index(raw, "```") == 0 && index(raw, "~~~") == 0) {
    np++
    P_LN[np] = lno
    if (index(raw, "`") > 0 || index(raw, "\000") > 0) P_TXT[np] = stripped(raw)
    else P_TXT[np] = raw
    return 0
  }
  if (has_cmt && raw ~ /^[[:space:]]*<!-- ai-slop-ignore-file(:[^>]*)? -->[[:space:]]*$/) {
    stopped = 1
    return 1
  }
  if (gen_line) {
    if (has_cmt && raw ~ /^[[:space:]]*<!-- END GENERATED:[^>]*-->[[:space:]]*$/) gen_line = 0
    return 0
  }
  if (substr(raw, 1, 1) == " ") {
    ind = 1
    while (substr(raw, ind + 1, 1) == " ") ind++
    rest = substr(raw, ind + 1)
  } else {
    ind = 0
    rest = raw
  }
  if (fence != "" && fence_ind > 0 && rest != "" && ind < fence_ind) fence = ""
  fc = fence_char(rest)
  fi = 0
  if (fc == "" && ind <= 3 && (index(rest, "```") > 0 || index(rest, "~~~") > 0)) {
    ml = marker_len(rest)
    if (ml > 0) {
      sp = 0
      while (substr(rest, ml + sp + 1, 1) == " ") sp++
      if (sp >= 1 && sp <= 4) {
        fc = fence_char(substr(rest, ml + sp + 1))
        if (fc != "") fi = ind + ml + sp
      }
    }
  }
  if (fence == "") {
    if (fc != "" && ind <= 3) { fence = fc; fence_ind = fi; fence_line = lno; return 0 }
  } else {
    if (fence_char(rest) == fence && ind <= fence_ind + 3) fence = ""
    return 0
  }
  if (has_cmt) {
    if (raw ~ /^[[:space:]]*<!-- BEGIN GENERATED:[^>]*-->[[:space:]]*$/) { gen_line = lno; return 0 }
    if (raw ~ /^[[:space:]]*<!-- ai-slop-ignore-start(:[^>]*)? -->[[:space:]]*$/) { ignored = 1; return 0 }
    if (raw ~ /^[[:space:]]*<!-- ai-slop-ignore-end(:[^>]*)? -->[[:space:]]*$/) { ignored = 0; return 0 }
  }
  if (ignored) {
    n_doc++
    D_LN[n_doc] = lno
    D_TXT[n_doc] = stripped(raw)
    return 0
  }
  if (has_cmt && raw ~ /<!-- ai-slop-ignore(:[^>]*)? -->/ && raw !~ /`<!-- ai-slop-ignore(:[^>]*)? -->/) {
    n_doc++
    D_LN[n_doc] = lno
    D_TXT[n_doc] = stripped(raw)
    return 0
  }
  np++
  P_LN[np] = lno
  P_TXT[np] = stripped(raw)
  return 0
}

function strip_quote_text(st, text, track_flag,   q, before, after) {
  if (text ~ /^[ ]?[ ]?[ ]?>/) {
    if (track_flag) quote_stripped_any = 1
    return 0
  }
  if (OPEN[st] && (text ~ /^[[:space:]]*$/ || text ~ /^[[:space:]]*(#|[-*+] |[0-9]+\. |\|)/)) OPEN[st] = 0
  if (OPEN[st]) {
    if (track_flag) quote_stripped_any = 1
    q = index(text, "\"")
    if (q == 0) { SQ_TXT = ""; return 1 }
    text = substr(text, q + 1)
    OPEN[st] = 0
  }
  if (index(text, "\"") > 0) {
    if (track_flag) quote_stripped_any = 1
    gsub(/"[^"]*"/, "", text)
    q = index(text, "\"")
    if (q > 0) {
      before = (q > 1) ? substr(text, q - 1, 1) : " "
      after = substr(text, q + 1, 1)
      if (before ~ /[[:space:](\[{]/ && after ~ /[^[:space:]]/) {
        text = substr(text, 1, q - 1)
        OPEN[st] = 1
      } else {
        text = substr(text, 1, q - 1) substr(text, q + 1)
      }
    }
  }
  SQ_TXT = text
  return 1
}

function is_heading(text) {
  return (index(text, "#") > 0 && text ~ /^[ ]?[ ]?[ ]?#+[[:space:]]/ && text !~ /^[ ]*#######/)
}

function word_of(t) {
  gsub(/^[^A-Za-z0-9]+|[^A-Za-z0-9]+$/, "", t)
  sub(/\047s$/, "", t)
  return t
}

function learn_names_arr(arr, n,   i, j, m, text, a, prev) {
  for (i = 1; i <= n; i++) {
    text = arr[i]
    if (is_heading(text)) continue
    if (index(text, "](") > 0) gsub(/\]\([^)]*\)/, "]", text)
    m = split(text, a, /[[:space:]]+/)
    prev = ""
    for (j = 1; j <= m; j++) {
      if (a[j] == "") continue
      if (prev ~ /[a-z0-9,;]$/ && a[j] ~ /^[*_(\[]*[A-Z]/) NAME[word_of(a[j])] = 1
      prev = a[j]
    }
  }
}

function title_cased(text,   a, m, i, w, first, hits) {
  sub(/^[[:space:]]*#+[[:space:]]+/, "", text)
  if (index(text, "](") > 0) gsub(/\]\([^)]*\)/, "]", text)
  if (index(text, "<") > 0) gsub(/<[^>]*>/, " ", text)
  m = split(text, a, /[[:space:]]+/)
  first = 1; hits = 0
  for (i = 1; i <= m; i++) {
    if (a[i] == "") continue
    w = word_of(a[i])
    if (a[i] ~ /^[*_]*\(/) first = 1
    if (w == "") { first = 1; continue }
    if (first && w ~ /[0-9]/) continue
    if (!first && !(tolower(w) in MINOR) && w !~ /[0-9_.@\/]/ && w !~ /[A-Z].*[A-Z]/ && length(w) > 1) {
      if (w ~ /^[a-z]/) return 0
      if (!(w in NAME) && !(i < m && word_of(a[i + 1]) ~ /^[0-9]+$/)) hits++
    }
    first = (a[i] ~ /[:.?!]$/)
  }
  return hits > 0
}

function match_w(s, ere,   pos, rest, c_before, c_after, mstart, mlen) {
  pos = 1
  rest = s
  while (match(rest, ere)) {
    mstart = pos + RSTART - 1
    mlen = RLENGTH
    if (mlen == 0) {
      pos = mstart + 1
      if (pos > length(s)) return 0
      rest = substr(s, pos)
      continue
    }
    c_before = (mstart > 1) ? substr(s, mstart - 1, 1) : ""
    c_after = (mstart + mlen <= length(s)) ? substr(s, mstart + mlen, 1) : ""
    if (c_before !~ /[A-Za-z0-9_]/ && c_after !~ /[A-Za-z0-9_]/) return 1
    pos = mstart + 1
    if (pos > length(s)) return 0
    rest = substr(s, pos)
  }
  return 0
}

function count_w(s, ere,   pos, rest, c_before, c_after, mstart, mlen, cnt) {
  cnt = 0
  pos = 1
  rest = s
  while (match(rest, ere)) {
    mstart = pos + RSTART - 1
    mlen = RLENGTH
    if (mlen == 0) {
      pos = mstart + 1
      if (pos > length(s)) break
      rest = substr(s, pos)
      continue
    }
    c_before = (mstart > 1) ? substr(s, mstart - 1, 1) : ""
    c_after = (mstart + mlen <= length(s)) ? substr(s, mstart + mlen, 1) : ""
    if (c_before !~ /[A-Za-z0-9_]/ && c_after !~ /[A-Za-z0-9_]/) {
      cnt++
      pos = mstart + mlen
    } else {
      pos = mstart + 1
    }
    if (pos > length(s)) break
    rest = substr(s, pos)
  }
  return cnt
}

function match_prule(idx, txt, lc_txt,   slug, target) {
  slug = P_SLUG[idx]
  if (slug == "rule-em-dash") return (index(txt, EM_DASH) > 0)
  if (slug == "rule-utm-params") {
    if (!index(txt, "utm_")) return 0
    return (txt ~ P_ERE[idx])
  }
  if (slug == "rule-negative-parallelism") {
    if (!index(lc_txt, "not just") && !index(lc_txt, "not only") && !index(lc_txt, "not simply") && !index(lc_txt, "not merely") && !(index(lc_txt, "isn") && index(lc_txt, "it\047s"))) return 0
    return (lc_txt ~ P_ERE[idx])
  }
  if (slug == "rule-challenges-conclusion") {
    if (!index(lc_txt, "challenge") && !index(lc_txt, "hurdle")) return 0
    return (lc_txt ~ P_ERE[idx])
  }
  target = P_CI[idx] ? lc_txt : txt
  if (P_WORD[idx]) return match_w(target, P_ERE[idx])
  return (target ~ P_ERE[idx])
}

function blob_might_match(idx, blob, lc_blob,   slug) {
  slug = P_SLUG[idx]
  if (slug == "rule-em-dash") return (index(blob, EM_DASH) > 0)
  if (slug == "rule-emoji-formatting") return (index(blob, EMOJI_F0) > 0 || index(blob, UTF8_E2) > 0)
  if (slug == "rule-curly-artifacts") return (index(blob, UTF8_E280) > 0 || index(blob, UTF8_NBSP) > 0)
  if (slug == "rule-utm-params") return (index(blob, "utm_") > 0)
  if (slug == "rule-negative-parallelism") {
    return ((index(lc_blob, "not just") > 0 || index(lc_blob, "not only") > 0 || index(lc_blob, "not simply") > 0 || index(lc_blob, "not merely") > 0 || (index(lc_blob, "isn") > 0 && index(lc_blob, "it\047s") > 0)) && (lc_blob ~ P_ERE[idx]))
  }
  if (slug == "rule-challenges-conclusion") {
    return ((index(lc_blob, "challenge") > 0 || index(lc_blob, "hurdle") > 0) && (lc_blob ~ P_ERE[idx]))
  }
  if (!P_NO_ANCHOR[idx]) return 1
  return ((P_CI[idx] ? lc_blob : blob) ~ P_ERE[idx])
}

function build_wording_combo(   i) {
  if (wording_combo_built) return
  wording_combo_built = 1
  wording_combo = ""
  has_anchored_wording = 0
  for (i = 1; i <= n_prules; i++) {
    if (P_CLASS[i] != "wording" || DISABLED[P_SLUG[i]] || P_ERE[i] == "") continue
    if (P_SLUG[i] == "rule-negative-parallelism" || P_SLUG[i] == "rule-challenges-conclusion") continue
    if (!P_NO_ANCHOR[i] || !P_CI[i]) {
      has_anchored_wording = 1
      continue
    }
    wording_combo = (wording_combo == "") ? P_ERE[i] : (wording_combo "|" P_ERE[i])
  }
}

function join_lines(arr, n,   i, chunk, out) {
  out = ""
  chunk = ""
  for (i = 1; i <= n; i++) {
    chunk = (chunk == "") ? arr[i] : (chunk "\n" arr[i])
    if (i % 64 == 0) {
      out = (out == "") ? chunk : (out "\n" chunk)
      chunk = ""
    }
  }
  if (chunk != "") out = (out == "") ? chunk : (out "\n" chunk)
  return out
}

function format_excerpt(s,   n, i, b, need) {
  sub(/^\t+/, "", s)
  sub(/\t+$/, "", s)
  s = substr(s, 1, 80)
  n = length(s)
  for (i = 0; i < 4 && n - i >= 1; i++) {
    b = ORD[substr(s, n - i, 1)]
    if (b < 128) break
    if (b >= 192) {
      need = (b >= 240) ? 4 : (b >= 224) ? 3 : 2
      if (i + 1 < need) s = substr(s, 1, n - i - 1)
      break
    }
  }
  gsub(/\|/, "/", s)
  return s
}

function json_escape(s,   out, i, n, c) {
  if (s !~ /[\\"\001-\037]/) return s
  out = ""
  n = length(s)
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (c == "\\") out = out "\\\\"
    else if (c == "\"") out = out "\\\""
    else if (c == "\t") out = out "\\t"
    else if (c == "\n") out = out "\\n"
    else if (c == "\r") out = out "\\r"
    else if (c ~ /[\001-\037]/) continue
    else out = out c
  }
  return out
}

function valid_rel_path(p) {
  if (p == "") return 0
  if (substr(p, 1, 1) == "/") return 0
  if (index(p, "\\") > 0) return 0
  if (p ~ /^[A-Za-z]:/) return 0
  if (p ~ /(^|\/)\.\.(\/|$)/) return 0
  return 1
}

function emit_finding(slug, rel, lno, fired, ex,   jrel, jfired, jex, loc, sep) {
  FINDINGS[slug]++
  if (json_mode) {
    jrel = json_escape(rel)
    jfired = json_escape(fired)
    jex = json_escape(ex)
    if (valid_rel_path(rel)) {
      loc = sprintf("{\"path\":\"%s\",\"line\":%d}", jrel, lno)
    } else {
      loc = "{\"path\":\".\"}"
    }
    sep = (emitted_candidates > 0) ? "," : ""
    emitted_candidates++
    printf "%s{\"id\":\"%s\",\"dimension\":\"%s\",\"summary\":\"%s\",\"locations\":[%s],\"evidence\":\"%s\",\"rung\":3,", \
      sep, json_escape(slug ":" rel ":" lno), slug, json_escape(rel ":" lno " trips ai-slop/audit/" slug " (" fired ")"), \
      loc, json_escape("fired=" fired "; excerpt: " ex)
    printf "\"confidence\":\"medium-low\",\"metrics\":{\"path\":\"%s\",\"line\":%d,\"fired\":\"%s\",\"excerpt\":\"%s\"},\"size_hint\":\"S\",\"human_gated\":false}", \
      jrel, lno, jfired, jex
  } else {
    printf "Finding: rule=ai-slop/audit/%s file=%s line=%d fired=%s excerpt=%s\n", slug, rel, lno, fired, ex
  }
}

function decline_all(cause,   i, slug) {
  for (i = 1; i <= n_all; i++) {
    slug = ALL_RULES[i]
    DECLINED[slug]++
    if (cause == "config") DECL_CONFIG[slug]++
    else if (cause == "marker") DECL_MARKER[slug]++
  }
}

function count_words(arr, n,   i, t, w, tmp) {
  w = 0
  for (i = 1; i <= n; i++) {
    t = arr[i]
    gsub(/^[[:space:]]+|[[:space:]]+$/, "", t)
    if (t != "") w += split(t, tmp, /[[:space:]]+/)
  }
  return w
}

function process_target(file,   rel, r, raw, ln, in_fm, fm_n, i, nx, nw, ndw, nh, ndh, nch, ncdh, idx, slug, cls, label, kept, full, dm, lno, ex_txt, words, words_computed, need_title, hits, first_ln, dstr, fired, thresh, p_blob, q_blob, w_blob, q_lc_blob, w_lc_blob, d_blob, dw_blob, dw_lc_blob, has_quote_chars, any_combo_w, any_combo_q, may_w, may_q, w_lc_ready, q_lc_ready) {
  build_wording_combo()
  rel = rel_of(file)
  if (is_target_excluded(file, rel)) {
    declined_files++
    decline_all("config")
    if (!json_mode) printf "Declined: file=%s cause=excluded-glob\n", rel
    return
  }
  total_files++

  fence = ""; fence_ind = 0; fence_line = 0; gen_line = 0; ignored = 0; stopped = 0
  ln = 0; np = 0; n_doc = 0; had_nul = 0; quote_stripped_any = 0
  in_fm = 0; fm_n = 0
  split("", P_LN); split("", P_TXT); split("", D_LN); split("", D_TXT)
  split("", FM_BUF); split("", FM_LN)

  while ((r = (getline raw < file)) > 0) {
    ln++
    if (ln == 1 && raw ~ /^(\357\273\277)?---[ \t]*\r?$/) {
      in_fm = 1
      fm_n = 1
      FM_BUF[1] = raw
      FM_LN[1] = 1
      continue
    }
    if (in_fm) {
      if (raw ~ /^(---|\.\.\.)[ \t]*\r?$/) {
        in_fm = 0
        fm_n = 0
        continue
      }
      fm_n++
      FM_BUF[fm_n] = raw
      FM_LN[fm_n] = ln
      continue
    }
    if (line_step(raw, ln)) break
  }
  if (r < 0) printf "detect.sh: %s: cannot be read; scanned as empty\n", file > "/dev/stderr"
  close(file)

  if (in_fm && fm_n > 0) {
    for (i = 1; i <= fm_n; i++) {
      if (line_step(FM_BUF[i], FM_LN[i])) break
    }
  }

  if (fence != "" && !stopped) {
    printf "detect.sh: %s: code fence opened at line %d is never closed; the rest of the file was read as code\n", file, fence_line > "/dev/stderr"
  }
  if (gen_line && !stopped) {
    printf "detect.sh: %s: generated region opened at line %d is never closed; the rest of the file was skipped\n", file, gen_line > "/dev/stderr"
  }
  if (stopped) {
    declined_files++
    decline_all("marker")
    if (!json_mode) printf "Declined: file=%s cause=file-marker\n", rel
    return
  }
  if (had_nul) printf "detect.sh: %s: NUL bytes dropped from the scanned text\n", file > "/dev/stderr"

  split("", Q_TXT); split("", W_LN); split("", W_TXT)
  split("", X_BY_LN); split("", DW_TXT); split("", DW_LC)
  split("", H_IDX); split("", CAND_H); split("", CAND_DH); split("", NAME)

  p_blob = join_lines(P_TXT, np)
  nx = (index(p_blob, CURLY_APOS) > 0) ? 1 : 0
  if (nx) {
    q_blob = p_blob
    gsub(CURLY_APOS, "\047", q_blob)
    for (i = 1; i <= np; i++) {
      Q_TXT[i] = P_TXT[i]
      if (index(Q_TXT[i], CURLY_APOS) > 0) gsub(CURLY_APOS, "\047", Q_TXT[i])
    }
  } else {
    q_blob = p_blob
  }

  has_quote_chars = (index(q_blob, "\"") > 0 || index(q_blob, ">") > 0)
  if (has_quote_chars) {
    nw = 0
    OPEN["p"] = 0
    for (i = 1; i <= np; i++) {
      raw = nx ? Q_TXT[i] : P_TXT[i]
      if (!OPEN["p"] && index(raw, "\"") == 0 && index(raw, ">") == 0) {
        nw++
        W_LN[nw] = P_LN[i]
        W_TXT[nw] = raw
      } else if (strip_quote_text("p", raw, 1)) {
        nw++
        W_LN[nw] = P_LN[i]
        W_TXT[nw] = SQ_TXT
      }
    }
    w_blob = quote_stripped_any ? join_lines(W_TXT, nw) : q_blob
  } else {
    nw = np
    for (i = 1; i <= np; i++) {
      W_LN[i] = P_LN[i]
      W_TXT[i] = nx ? Q_TXT[i] : P_TXT[i]
    }
    w_blob = q_blob
  }

  if (nx) {
    OPEN["x"] = 0
    for (i = 1; i <= np; i++) {
      if (strip_quote_text("x", P_TXT[i], 0)) {
        X_BY_LN[P_LN[i]] = SQ_TXT
      }
    }
  }

  ndw = 0
  d_blob = ""
  dw_blob = ""
  dw_lc_blob = ""
  if (n_doc > 0) {
    d_blob = join_lines(D_TXT, n_doc)
    OPEN["d"] = 0
    for (i = 1; i <= n_doc; i++) {
      raw = D_TXT[i]
      if (index(raw, CURLY_APOS) > 0) gsub(CURLY_APOS, "\047", raw)
      if (strip_quote_text("d", raw, 0)) {
        ndw++
        DW_TXT[ndw] = SQ_TXT
        DW_LC[ndw] = tolower(SQ_TXT)
      }
    }
    dw_blob = join_lines(DW_TXT, ndw)
    dw_lc_blob = tolower(dw_blob)
  }

  q_lc_blob = tolower(q_blob)
  w_lc_blob = quote_stripped_any ? tolower(w_blob) : q_lc_blob

  need_title = (!DISABLED["rule-title-case"] && !is_rule_allowed("rule-title-case", file, rel))
  nh = 0
  ndh = 0
  if (need_title && (index(w_blob, "#") > 0 || (ndw > 0 && index(dw_blob, "#") > 0))) {
    nch = 0
    ncdh = 0
    for (i = 1; i <= nw; i++) {
      if (index(W_TXT[i], "#") > 0 && is_heading(W_TXT[i]) && title_cased(W_TXT[i])) CAND_H[++nch] = i
    }
    for (i = 1; i <= ndw; i++) {
      if (index(DW_TXT[i], "#") > 0 && is_heading(DW_TXT[i]) && title_cased(DW_TXT[i])) CAND_DH[++ncdh] = i
    }
    if (nch > 0 || ncdh > 0) {
      learn_names_arr(W_TXT, nw)
      if (ndw > 0) learn_names_arr(DW_TXT, ndw)
      for (i = 1; i <= nch; i++) {
        if (title_cased(W_TXT[CAND_H[i]])) H_IDX[++nh] = CAND_H[i]
      }
      for (i = 1; i <= ncdh; i++) {
        if (title_cased(DW_TXT[CAND_DH[i]])) ndh++
      }
    }
  }

  any_combo_w = (has_anchored_wording || (wording_combo != "" && (w_lc_blob ~ wording_combo)))
  any_combo_q = (quote_stripped_any && (has_anchored_wording || (wording_combo != "" && (q_lc_blob ~ wording_combo))))
  w_lc_ready = 0
  q_lc_ready = 0

  for (idx = 1; idx <= n_prules; idx++) {
    slug = P_SLUG[idx]
    if (DISABLED[slug]) continue
    if (is_rule_allowed(slug, file, rel)) {
      DECLINED[slug]++
      DECL_CONFIG[slug]++
      continue
    }
    cls = P_CLASS[idx]
    label = P_LABEL[idx]
    if (cls == "heading") {
      if (ndh > 0) {
        DECLINED[slug] += ndh
        DECL_MARKER[slug] += ndh
      }
      for (i = 1; i <= nh; i++) {
        lno = W_LN[H_IDX[i]]
        ex_txt = (nx && (lno in X_BY_LN)) ? X_BY_LN[lno] : W_TXT[H_IDX[i]]
        emit_finding(slug, rel, lno, label, format_excerpt(ex_txt))
      }
      continue
    }
    if (P_ERE[idx] == "") continue
    if (cls == "typography") {
      if (n_doc > 0 && blob_might_match(idx, d_blob, tolower(d_blob))) {
        dm = 0
        for (i = 1; i <= n_doc; i++) {
          if (match_prule(idx, D_TXT[i], tolower(D_TXT[i]))) dm++
        }
        if (dm > 0) {
          DECLINED[slug] += dm
          DECL_MARKER[slug] += dm
        }
      }
      if (np > 0 && blob_might_match(idx, p_blob, q_lc_blob)) {
        for (i = 1; i <= np; i++) {
          if (match_prule(idx, P_TXT[i], P_CI[idx] ? tolower(P_TXT[i]) : "")) {
            emit_finding(slug, rel, P_LN[i], label, format_excerpt(P_TXT[i]))
          }
        }
      }
    } else {
      if (ndw > 0 && blob_might_match(idx, dw_blob, dw_lc_blob)) {
        dm = 0
        for (i = 1; i <= ndw; i++) {
          if (match_prule(idx, DW_TXT[i], DW_LC[i])) dm++
        }
        if (dm > 0) {
          DECLINED[slug] += dm
          DECL_MARKER[slug] += dm
        }
      }
      if (slug == "rule-negative-parallelism" || slug == "rule-challenges-conclusion") {
        may_w = (nw > 0 && blob_might_match(idx, w_blob, w_lc_blob))
        may_q = (quote_stripped_any && np > 0 && blob_might_match(idx, q_blob, q_lc_blob))
      } else {
        may_w = (nw > 0 && any_combo_w && blob_might_match(idx, w_blob, w_lc_blob))
        may_q = (quote_stripped_any && np > 0 && any_combo_q && blob_might_match(idx, q_blob, q_lc_blob))
      }
      kept = 0
      if (may_w) {
        if (!w_lc_ready) {
          for (i = 1; i <= nw; i++) W_LC[i] = tolower(W_TXT[i])
          w_lc_ready = 1
        }
        for (i = 1; i <= nw; i++) {
          if (match_prule(idx, W_TXT[i], W_LC[i])) {
            kept++
            lno = W_LN[i]
            ex_txt = (nx && (lno in X_BY_LN)) ? X_BY_LN[lno] : W_TXT[i]
            emit_finding(slug, rel, lno, label, format_excerpt(ex_txt))
          }
        }
      }
      if (may_q) {
        if (!q_lc_ready) {
          for (i = 1; i <= np; i++) Q_LC[i] = tolower(nx ? Q_TXT[i] : P_TXT[i])
          q_lc_ready = 1
        }
        full = 0
        for (i = 1; i <= np; i++) {
          if (match_prule(idx, (nx ? Q_TXT[i] : P_TXT[i]), Q_LC[i])) full++
        }
        if (full > kept) {
          DECLINED[slug] += (full - kept)
          DECL_QUOTE[slug] += (full - kept)
        }
      }
    }
  }

  words_computed = 0
  words = 0
  for (idx = 1; idx <= n_drules; idx++) {
    slug = D_SLUG[idx]
    if (DISABLED[slug]) continue
    if (is_rule_allowed(slug, file, rel)) {
      if (w_blob ~ /[^[:space:]]/) {
        DECLINED[slug]++
        DECL_CONFIG[slug]++
      }
      continue
    }
    if (ndw > 0 && (!D_NO_ANCHOR[idx] || (dw_lc_blob ~ D_ERE[idx]))) {
      if (D_NO_ANCHOR[idx] && index(D_ERE[idx], "[[:space:]]") == 0) {
        dm = count_w(dw_lc_blob, D_ERE[idx])
      } else {
        dm = 0
        for (i = 1; i <= ndw; i++) dm += count_w(DW_LC[i], D_ERE[idx])
      }
      if (dm > 0) {
        DECLINED[slug] += dm
        DECL_MARKER[slug] += dm
      }
    }
    may_w = (nw > 0 && (!D_NO_ANCHOR[idx] || (w_lc_blob ~ D_ERE[idx])))
    may_q = (quote_stripped_any && np > 0 && (!D_NO_ANCHOR[idx] || (q_lc_blob ~ D_ERE[idx])))
    if (!may_w && !may_q) continue
    if (w_blob !~ /[^[:space:]]/) continue

    kept = 0
    first_ln = 0
    if (may_w) {
      if (D_NO_ANCHOR[idx] && index(D_ERE[idx], "[[:space:]]") == 0) {
        kept = count_w(w_lc_blob, D_ERE[idx])
      } else {
        if (!w_lc_ready) {
          for (i = 1; i <= nw; i++) W_LC[i] = tolower(W_TXT[i])
          w_lc_ready = 1
        }
        for (i = 1; i <= nw; i++) {
          hits = count_w(W_LC[i], D_ERE[idx])
          if (hits > 0) {
            if (first_ln == 0) first_ln = W_LN[i]
            kept += hits
          }
        }
      }
    }
    if (may_q) {
      if (D_NO_ANCHOR[idx] && index(D_ERE[idx], "[[:space:]]") == 0) {
        full = count_w(q_lc_blob, D_ERE[idx])
      } else {
        if (!q_lc_ready) {
          for (i = 1; i <= np; i++) Q_LC[i] = tolower(nx ? Q_TXT[i] : P_TXT[i])
          q_lc_ready = 1
        }
        full = 0
        for (i = 1; i <= np; i++) full += count_w(Q_LC[i], D_ERE[idx])
      }
      if (full > kept) {
        DECLINED[slug] += (full - kept)
        DECL_QUOTE[slug] += (full - kept)
      }
    }
    if (kept < density_min_hits) continue
    if (!words_computed) {
      words = count_words(W_TXT, nw)
      words_computed = 1
    }
    if (words == 0) continue
    thresh = D_THRESH[idx]
    dstr = sprintf("%.1f", (kept * 1000) / words)
    if ((dstr + 0) >= (thresh + 0)) {
      if (first_ln == 0) {
        if (!w_lc_ready) {
          for (i = 1; i <= nw; i++) W_LC[i] = tolower(W_TXT[i])
          w_lc_ready = 1
        }
        for (i = 1; i <= nw; i++) {
          if (match_w(W_LC[i], D_ERE[idx])) {
            first_ln = W_LN[i]
            break
          }
        }
      }
      fired = sprintf("density %s/1000 words, threshold %s (%d hits in %d words)", dstr, thresh, kept, words)
      emit_finding(slug, rel, (first_ln > 0 ? first_ln : 1), fired, "density rule")
    }
  }
}

{
  t1 = index($0, "\t")
  if (t1 == 0) next
  kind = substr($0, 1, t1 - 1)
  rest = substr($0, t1 + 1)
  if (kind == "FILE") {
    processed_targets++
    process_target(rest)
  } else if (kind == "REPO_ROOT") {
    repo_root = rest
    if (repo_root == "") repo_prefix = ""
    else repo_prefix = (substr(repo_root, length(repo_root), 1) == "/") ? repo_root : (repo_root "/")
  } else if (kind == "EXCL_GLOB") {
    n_excl++
    EXCL_E1[n_excl] = glob_to_ere(rest)
    EXCL_E2[n_excl] = (substr(rest, 1, 3) == "**/") ? glob_to_ere(substr(rest, 4)) : ""
  } else if (kind == "DISABLED") {
    DISABLED[rest] = 1
  } else if (kind == "ALLOW") {
    t2 = index(rest, "\t")
    if (t2 == 0) next
    s = substr(rest, 1, t2 - 1)
    g = substr(rest, t2 + 1)
    an = ++ALLOW_N[s]
    ALLOW_E1[s, an] = glob_to_ere(g)
    ALLOW_E2[s, an] = (substr(g, 1, 3) == "**/") ? glob_to_ere(substr(g, 4)) : ""
  } else if (kind == "PRULE") {
    n_prules++
    t2 = index(rest, "\t"); P_SLUG[n_prules] = substr(rest, 1, t2 - 1); rest = substr(rest, t2 + 1)
    t2 = index(rest, "\t"); P_LABEL[n_prules] = substr(rest, 1, t2 - 1); rest = substr(rest, t2 + 1)
    t2 = index(rest, "\t"); P_CI[n_prules] = substr(rest, 1, t2 - 1) + 0; rest = substr(rest, t2 + 1)
    t2 = index(rest, "\t"); P_WORD[n_prules] = substr(rest, 1, t2 - 1) + 0; rest = substr(rest, t2 + 1)
    t2 = index(rest, "\t"); P_CLASS[n_prules] = substr(rest, 1, t2 - 1); rest = substr(rest, t2 + 1)
    P_ERE[n_prules] = P_CI[n_prules] ? fold_ci_ere(rest) : rest
    P_NO_ANCHOR[n_prules] = (index(P_ERE[n_prules], "^") == 0 && index(P_ERE[n_prules], "$") == 0) ? 1 : 0
    ALL_RULES[++n_all] = P_SLUG[n_prules]
  } else if (kind == "DRULE") {
    n_drules++
    t2 = index(rest, "\t"); D_SLUG[n_drules] = substr(rest, 1, t2 - 1); rest = substr(rest, t2 + 1)
    t2 = index(rest, "\t"); D_THRESH[n_drules] = substr(rest, 1, t2 - 1); rest = substr(rest, t2 + 1)
    D_ERE[n_drules] = fold_ci_ere(rest)
    D_NO_ANCHOR[n_drules] = (index(D_ERE[n_drules], "^") == 0 && index(D_ERE[n_drules], "$") == 0) ? 1 : 0
    ALL_RULES[++n_all] = D_SLUG[n_drules]
  }
}

END {
  if (json_mode) {
    if (emitted_candidates > 0) printf "\n"
    printf "META\t%d\t%d\t%d\n", total_files, declined_files, processed_targets
  } else {
    total_findings = 0
    for (i = 1; i <= n_all; i++) {
      slug = ALL_RULES[i]
      dis = (DISABLED[slug] ? 1 : 0)
      n_found = FINDINGS[slug] + 0
      printf "Summary rule=ai-slop/audit/%s findings=%d declined=%d declined_marker=%d declined_quote=%d declined_config=%d disabled=%d\n", \
        slug, n_found, DECLINED[slug] + 0, DECL_MARKER[slug] + 0, DECL_QUOTE[slug] + 0, DECL_CONFIG[slug] + 0, dis
      total_findings += n_found
    }
    printf "Summary total: %d findings across %d files scanned (%d files declined)\n", total_findings, total_files, declined_files
    printf "META\t%d\t%d\t%d\n", total_files, declined_files, processed_targets
  }
}
