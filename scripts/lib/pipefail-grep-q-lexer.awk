function emit(ch,   j) {
  o[++k] = ch; ol[k] = line; si[k] = EP++
  ek[k] = ch != "_" ? "c" : inexp() ? "n" : EK
  EK = "n"
  dp[k] = 0
  for (j = 2; j <= sp; j++) if (ft[j] != "D" && ft[j] != "S" && ft[j] != "E") dp[k]++
}
function inexp(   j) {
  for (j = 1; j <= sp; j++) if (ft[j] == "B" || ft[j] == "A") return 1
  return 0
}
function push(t, d) { ft[++sp] = t; fd[sp] = d }
function wordstart(p,   c) {
  if (p <= 1) return 1
  c = substr(S, p - 1, 1)
  return index(" \t\n;&|()", c) > 0
}
function heredoc_op(p,   j, ch, q, delim, dash) {
  emit("_"); emit("_")
  j = p + 2; dash = 0
  if (substr(S, j, 1) == "-") { dash = 1; emit("_"); j++ }
  while ((ch = substr(S, j, 1)) == " " || ch == "\t") { emit(" "); j++ }
  delim = ""
  while (j <= len) {
    ch = substr(S, j, 1)
    if (index(" \t\n;|&<>()", ch)) break
    if (ch == "\047" || ch == "\"") {
      q = ch; emit("_"); j++
      while (j <= len && (ch = substr(S, j, 1)) != q && ch != "\n") { delim = delim ch; emit("_"); j++ }
      if (ch == q) { emit("_"); j++ }
      continue
    }
    if (ch == "\\") { emit("_"); j++; ch = substr(S, j, 1) }
    delim = delim ch; emit("_"); j++
  }
  if (delim != "" && delim !~ /^[0-9]/) { hd[++hn] = delim; hdash[hn] = dash }
  return j - 1
}
function heredoc_bodies(p,   h, e, body, cmp) {
  for (h = 1; h <= hn; h++) {
    while (p < len) {
      e = index(substr(S, p + 1), "\n")
      if (e == 0) { p = len; break }
      body = substr(S, p + 1, e - 1)
      p += e
      emit("\n"); line++
      cmp = body
      if (hdash[h]) sub(/^\t+/, "", cmp)
      if (cmp == hd[h]) break
    }
  }
  hn = 0
  return p
}
function subst_open(p,   n1, n2) {
  n1 = substr(S, p + 1, 1); n2 = substr(S, p + 2, 1)
  if (n1 == "(" && n2 == "(") { push("A", 2); emit("_"); emit("_"); emit("_"); return p + 2 }
  if (n1 == "(") { push("C", 1); emit("$"); emit("("); return p + 1 }
  if (n1 == "{") { push("B", 1); emit("_"); emit("_"); return p + 1 }
  return 0
}
function lex(   i, c, t, nc, r) {
  k = 0; line = 1; sp = 0; hn = 0; incomment = 0; EK = "n"; VR = 0
  push("C", 0)
  len = length(S)
  for (i = 1; i <= len; i++) {
    c = substr(S, i, 1); t = ft[sp]; EP = i
    if (VR && !(t == "D" && c ~ /[A-Za-z0-9_]/)) VR = 0
    if (c == "\n") {
      emit("\n"); line++; incomment = 0
      if (hn > 0 && (t == "C" || t == "T")) i = heredoc_bodies(i)
      continue
    }
    if (incomment) { emit(" "); continue }
    if (t == "S") { EK = c == "\047" ? "x" : "l"; emit("_"); if (c == "\047") sp--; continue }
    if (t == "E") {
      if (c == "\\") { EK = "x"; emit("_"); i++; if (substr(S, i, 1) == "\n") { emit("\n"); line++ } else { EK = "l"; emit("_") }; continue }
      EK = c == "\047" ? "x" : "l"; emit("_"); if (c == "\047") sp--; continue
    }
    if (t == "A") {
      if (c == "(") fd[sp]++
      else if (c == ")") { fd[sp]--; if (fd[sp] <= 0) sp-- }
      emit("_"); continue
    }
    if (c == "\\") {
      nc = substr(S, i + 1, 1); i++
      if (nc == "\n") {
        if (t == "C" || t == "T") { emit(" "); emit(" ") } else { emit("_"); emit("\n") }
        line++
      } else if ((t == "C" || t == "T") && nc ~ /[A-Za-z0-9_]/) {
        emit("\\"); emit(nc)
      } else { EK = "x"; emit("_"); EK = "l"; emit("_") }
      continue
    }
    if (t == "D" || t == "B") {
      if (VR) { emit("_"); continue }
      if (c == "$" && (r = subst_open(i))) { i = r; continue }
      if (t == "D" && c == "$") {
        nc = substr(S, i + 1, 1)
        if (nc ~ /[A-Za-z_]/) { VR = 1; emit("_"); continue }
        if (nc ~ /[0-9@*#?$!-]/) { emit("_"); i++; EP = i; emit("_"); continue }
      }
      if (c == "`") { push("T", 0); emit("_"); continue }
      if (t == "D" && c == "\"") { sp--; EK = "x"; emit("_"); continue }
      if (t == "B") {
        if (c == "}") { sp--; emit("_"); continue }
        if (c == "\"") { push("D", 0); emit("_"); continue }
        if (c == "\047" && ft[sp - 1] != "D") { push("S", 0); emit("_"); continue }
      }
      EK = "l"; emit("_"); continue
    }
    if (t == "T" && c == "`") { sp--; emit("_"); continue }
    if (c == "#" && wordstart(i)) { incomment = 1; emit(" "); continue }
    if (c == "\047") { push("S", 0); EK = "x"; emit("_"); continue }
    if (c == "\"") { push("D", 0); EK = "x"; emit("_"); continue }
    if (c == "`") { push("T", 0); emit("_"); continue }
    if (c == "$") {
      nc = substr(S, i + 1, 1)
      if (nc == "\047") { push("E", 0); EK = "x"; emit("_"); EK = "x"; emit("_"); i++; continue }
      if (nc == "\"") { push("D", 0); EK = "x"; emit("_"); EK = "x"; emit("_"); i++; continue }
      if ((r = subst_open(i))) { i = r; continue }
      emit("$"); continue
    }
    if (c == "(") { fd[sp]++; emit(c); continue }
    if (c == ")") {
      emit(c)
      if (fd[sp] > 0) fd[sp]--
      if (sp > 1 && t == "C" && fd[sp] == 0) sp--
      continue
    }
    if (c == "<" && substr(S, i + 1, 1) == "<") {
      if (substr(S, i + 2, 1) == "<") { emit("_"); emit("_"); emit("_"); i += 2; continue }
      i = heredoc_op(i); continue
    }
    emit(c)
  }
}
function skipws(y, nl) {
  while (y <= k && (o[y] == " " || o[y] == "\t" || (nl && o[y] == "\n"))) y++
  return y
}
function readword(y) {
  W = ""
  while (y <= k && index(" \t\n;|&()", o[y]) == 0) { W = W o[y]; y++ }
  return y
}
function unquoted(a, b,   y, r) {
  r = ""
  for (y = a; y < b; y++) {
    if (dp[y] > dp[a]) r = r "_"
    else if (ek[y] == "c") r = r o[y]
    else if (ek[y] == "l") r = r substr(S, si[y], 1)
    else if (ek[y] == "n") r = r "_"
  }
  return r
}
function early_exit(z,   w, zs, ch, ci, name) {
  while (1) {
    z = skipws(z, 0)
    if (z > k || index("\n;|&)", o[z])) return 0
    zs = z; z = readword(z)
    if (W == "") { z++; continue }
    w = unquoted(zs, z)
    if (w == "--") return 0
    if (substr(w, 1, 2) == "--") {
      name = w; sub(/=.*/, "", name)
      if (name ~ /^--(quiet|silent|files-with-matches|files-without-match|max-count)$/) return 1
      if (w !~ /=/ && name ~ /^--(regexp|file|after-context|before-context|context|devices|directories|label|include|exclude|exclude-dir|exclude-from|group-separator|binary-files)$/) {
        z = skipws(z, 0); z = readword(z)
      }
      continue
    }
    if (substr(w, 1, 1) == "-" && length(w) > 1) {
      for (ci = 2; ci <= length(w); ci++) {
        ch = substr(w, ci, 1)
        if (index("qlLm", ch)) return 1
        if (index("efABCdD", ch)) {
          if (ci == length(w)) { z = skipws(z, 0); z = readword(z) }
          break
        }
      }
    }
  }
}
function scan(file,   x, y, y2, w, gl, text) {
  lex()
  for (x = 1; x <= k; x++) {
    if (o[x] != "|") continue
    if (x > 1 && (o[x - 1] == "|" || o[x - 1] == ">")) continue
    if (x < k && o[x + 1] == "|") continue
    y = x + 1
    if (o[y] == "&") y++
    y = skipws(y, 1)
    for (;;) {
      gl = ol[y]; y2 = readword(y); w = W
      if (w == "" && o[y] == "(") { y = skipws(y + 1, 1); continue }
      if (w !~ /^([A-Za-z_][A-Za-z0-9_]*=|-)/ && w != "command" && w != "env" && w != "!" && w != "{") break
      y = skipws(y2, 0)
    }
    sub(/^\\/, "", w); sub(/^.*\//, "", w)
    if (w != "grep" && w != "egrep" && w != "fgrep") continue
    if (!early_exit(y2)) continue
    text = L[gl]; sub(/^[ \t]+/, "", text); sub(/[ \t]+$/, "", text)
    printf "PIPED EARLY-EXIT GREP: %s:%d: %s\n", file, gl, text
  }
}
function finish(   li) {
  S = ""
  for (li = 1; li <= n; li++) S = S L[li] "\n"
  if (index(S, "grep")) scan(cur)
}
FNR == 1 {
  if (NR > 1 && n > 0) finish()
  n = 0; cur = FILENAME
}
{ sub(/\r$/, ""); L[++n] = $0 }
END { if (n > 0) finish() }
