function jesc(s,   out, i, c) {
  if (s !~ /[\\"\001-\037]/) return s
  out = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    out = out (c in esc ? esc[c] : c)
  }
  return out
}

function trim(s) {
  sub(/^[ \t\r]+/, "", s)
  sub(/[ \t\r]+$/, "", s)
  return s
}

function first_url(s,   m) {
  if (match(s, /https?:\/\/[^][ \t()<>"`{}]+/)) {
    m = substr(s, RSTART, RLENGTH)
    sub(/[.,;:!?]+$/, "", m)
    return m
  }
  return ""
}

function first_iso(s) {
  if (match(s, /[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/))
    return substr(s, RSTART, RLENGTH)
  return ""
}

function flush_fence() {
  if (!fence_open) return
  nf++
  f_url[nf] = fence_url
  f_date[nf] = fence_date
  f_start[nf] = fence_start
  f_end[nf] = fence_end
  fence_open = 0
}

function note_comment(start, end, text,   body, u) {
  body = text
  sub(/^[ \t]*<!--/, "", body)
  sub(/-->[ \t]*$/, "", body)
  body = trim(body)
  if (substr(body, 1, 1) == "/") {
    if (fence_open) { fence_end = end; flush_fence() }
    return
  }
  u = first_url(text)
  if (u == "") return
  flush_fence()
  fence_open = 1
  fence_url = u
  fence_date = first_iso(text)
  fence_start = start
  fence_end = end
}

function emit_file(   i, sep) {
  if (current == "") return
  flush_fence()
  if (emitted) printf(",\n")
  emitted = 1
  printf("      {\n")
  printf("        \"file\": \"%s\",\n", jesc(current))

  printf("        \"urls\": [")
  for (i = 1; i <= nu; i++) {
    sep = (i == 1) ? "\n" : ",\n"
    printf("%s          {\"url\": \"%s\", \"line\": %d, \"in_code_fence\": %s}", \
      sep, jesc(u_val[i]), u_line[i], u_fenced[i] ? "true" : "false")
  }
  printf("%s],\n", nu ? "\n        " : "")

  printf("        \"fences\": [")
  for (i = 1; i <= nf; i++) {
    sep = (i == 1) ? "\n" : ",\n"
    printf("%s          {\"source_url\": \"%s\", \"date\": %s, \"start_line\": %d, \"end_line\": %d}", \
      sep, jesc(f_url[i]), \
      f_date[i] == "" ? "null" : ("\"" jesc(f_date[i]) "\""), \
      f_start[i], f_end[i])
  }
  printf("%s],\n", nf ? "\n        " : "")

  printf("        \"stamp_lines\": [")
  for (i = 1; i <= ns; i++) {
    sep = (i == 1) ? "\n" : ",\n"
    printf("%s          {\"line\": %d, \"text\": \"%s\"}", sep, s_line[i], jesc(s_text[i]))
  }
  printf("%s],\n", ns ? "\n        " : "")

  printf("        \"quote_lines\": [")
  for (i = 1; i <= nq; i++) {
    sep = (i == 1) ? "\n" : ",\n"
    printf("%s          {\"line\": %d, \"kind\": \"blockquote\"}", sep, q_line[i])
  }
  printf("%s]\n", nq ? "\n        " : "")
  printf("      }")

  tot_urls += nu; tot_fences += nf; tot_stamps += ns; tot_quotes += nq
}

function reset_file(name) {
  current = name
  nu = 0; nf = 0; ns = 0; nq = 0
  delete u_val; delete u_line; delete u_fenced
  delete f_url; delete f_date; delete f_start; delete f_end
  delete s_line; delete s_text
  delete q_line
  in_code = 0; in_comment = 0; fence_open = 0
  comment_text = ""; comment_start = 0
}

function open_group(g) {
  printf("%s    {\n", g == 1 ? "\n" : ",\n")
  printf("      \"dir\": \"%s\",\n", jesc(gdir[g]))
  printf("      \"files\": [\n")
  emitted = 0
}

function close_group() {
  printf("\n      ]\n    }")
}

function advance_to(k,   j) {
  for (j = done_k + 1; j <= k; j++) {
    if (fgroup[j] == cur_g) continue
    if (cur_g) close_group()
    cur_g = fgroup[j]
    open_group(cur_g)
  }
  if (k > done_k) done_k = k
}

function finish() {
  if (cur_g) printf("\n  ")
  printf("],\n")
  printf("  \"counts\": {\"directories\": %d, \"files\": %d, \"urls\": %d, \"fences\": %d, \"stamp_lines\": %d, \"quote_lines\": %d}\n", \
    ng, nfiles, tot_urls, tot_fences, tot_stamps, tot_quotes)
  printf("}\n")
}

BEGIN {
  emitted = 0; current = ""; cur_g = 0; done_k = 0; nfiles = 0
  for (k = 1; k < 32; k++) esc[sprintf("%c", k)] = sprintf("\\u%04x", k)
  esc["\\"] = "\\\\"; esc["\""] = "\\\""; esc["\t"] = "\\t"; esc["\r"] = "\\r"
  stamp_init()
  ng = split(sizes, gsize, " ")
  a = 1
  for (g = 1; g <= ng; g++) {
    gdir[g] = ARGV[a]; ARGV[a] = ""; a++
    for (m = 1; m <= gsize[g]; m++) {
      nfiles++; fname[nfiles] = ARGV[a]; fgroup[nfiles] = g; a++
    }
  }
  guard_operands()
  printf("{\n")
  printf("  \"directories\": [")
  if (nfiles == 0) { finish(); skip_end = 1; exit }
}

FNR == 1 {
  emit_file(); current = ""
  name = operand_name(FILENAME)
  for (k = done_k + 1; k < nfiles && fname[k] != name; k++) ;
  advance_to(k)
  reset_file(name)
}

{
  line = $0

  if (in_comment) {
    comment_text = comment_text " " line
    if (line ~ /-->/) {
      note_comment(comment_start, FNR, comment_text)
      in_comment = 0
      comment_text = ""
    }
    next
  }

  if (line ~ /<!--/) {
    if (line ~ /-->/) {
      note_comment(FNR, FNR, line)
    } else {
      in_comment = 1
      comment_start = FNR
      comment_text = line
    }
    next
  }

  if (line ~ /^[ \t]*(```|~~~)/) { in_code = !in_code; next }

  if (!in_code && line ~ /^[ \t]*>/) {
    nq++; q_line[nq] = FNR
  }

  rest = line
  while (match(rest, /https?:\/\/[^][ \t()<>"`{}]+/)) {
    url = substr(rest, RSTART, RLENGTH)
    sub(/[.,;:!?]+$/, "", url)
    nu++
    u_val[nu] = url; u_line[nu] = FNR; u_fenced[nu] = in_code
    rest = substr(rest, RSTART + RLENGTH)
  }

  if (!in_code && keyword_window(line) != "") {
    ns++; s_line[ns] = FNR; s_text[ns] = trim(line)
  }
}

END {
  if (skip_end) exit
  emit_file(); current = ""
  advance_to(nfiles)
  if (cur_g) close_group()
  finish()
}
