# GENERATED from plugins/testing/skills/audit/scripts/retry-config-scan.awk by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
BEGIN {
  nlines = 0
  exempt = 0
  EXEMPT_ERE = "cant-fail-ok:"
}

{
  raw = $0
  sub(/\r$/, "", raw)
  nlines++
  RAWL[nlines] = raw
  MASKL[nlines] = KIND == "pytest" ? raw : mask_js(raw)
  if (raw ~ EXEMPT_ERE) exempt = 1
}

END {
  if (KIND == "pytest") pytest_scan()
  else if (KIND == "vitest") vitest_scan()
  else if (KIND == "jest") jest_scan()
  else { printf "E\tunknown KIND '%s'\n", KIND; exit 2 }
  printf "C\t1\n"
}

function emit(kind, line, detail) {
  gsub(/[\t\r\n]/, " ", detail)
  if (length(detail) > 200) detail = substr(detail, 1, 197) "..."
  printf "%s\tflaky-passes-suite\t%d\t%s\n", kind, line, detail
}

function is_int(v) { return v ~ /^-?[0-9]+$/ }


function pytest_sections() {
  if (NAME == "setup.cfg") return "|tool:pytest|"
  if (NAME == "pyproject.toml") return "|tool.pytest|tool.pytest.ini_options|"
  return "|pytest|"
}

function pytest_scan(    want, i, s, in_sec, sec, key, val, kl, j, toml, n, m, t, k, vl, part, tok, tl, nt, rv, rl, fv, fl, pv, pl, src) {
  want = pytest_sections()
  toml = NAME ~ /\.toml$/
  in_sec = 0
  rv = ""; rl = 0; src = ""
  fl = 0; pl = 0
  for (i = 1; i <= nlines; i++) {
    s = RAWL[i]
    if (s ~ /^[[:space:]]*\[[^]]*\][[:space:]]*(#.*)?$/) {
      sec = s
      sub(/^[[:space:]]*\[[[:space:]]*/, "", sec)
      sub(/[[:space:]]*\].*$/, "", sec)
      gsub(/["']/, "", sec)
      in_sec = index(want, "|" sec "|") > 0
      continue
    }
    if (!in_sec) continue
    if (s ~ /^[[:space:]]*([#;]|$)/) continue
    if (!match(s, toml ? "^[[:space:]]*[A-Za-z_][A-Za-z0-9_.-]*[[:space:]]*=" : "^[A-Za-z_][A-Za-z0-9_.-]*[[:space:]]*[=:]")) continue
    key = trim(substr(s, 1, RLENGTH - 1))
    val = substr(s, RLENGTH + 1)
    kl = i
    if (key != "addopts" && key != "reruns") continue
    if (toml) {
      j = i
      while (!toml_closed(val) && j < nlines) { j++; val = val "\n" RAWL[j] }
      i = j
    } else {
      while (i < nlines && RAWL[i + 1] ~ /^[[:space:]]+[^[:space:]]/ && RAWL[i + 1] !~ /^[[:space:]]*[#;]/) { i++; val = val "\n" RAWL[i] }
    }
    if (key == "reruns") {
      t = val
      sub(/[[:space:]]*[#;].*$/, "", t)
      t = trim(t)
      gsub(/^["']|["']$/, "", t)
      if (src != "addopts") { rv = t; rl = kl; src = "ini" }
      continue
    }
    n = split(val, vl, "\n")
    nt = 0
    for (j = 1; j <= n; j++) {
      t = vl[j]
      if (toml) sub(/#[^"']*$/, "", t)
      gsub(/[][",']/, " ", t)
      m = split(t, part, /[[:space:]]+/)
      for (k = 1; k <= m; k++) if (part[k] != "") { nt++; tok[nt] = part[k]; tl[nt] = kl + j - 1 }
    }
    for (k = 1; k <= nt; k++) {
      if (tok[k] == "--fail-on-flaky") { fv = 1; fl = tl[k] }
      else if (tok[k] == "-pno:rerunfailures" || (tok[k] == "no:rerunfailures" && k > 1 && tok[k - 1] == "-p")) { pv = 1; pl = tl[k] }
      else if (tok[k] ~ /^--(force-)?reruns=/) { rv = tok[k]; sub(/^[^=]*=/, "", rv); rl = tl[k]; src = "addopts"; RFLAG = tok[k]; sub(/=.*/, "", RFLAG) }
      else if ((tok[k] == "--reruns" || tok[k] == "--force-reruns") && k < nt) { rv = tok[k + 1]; rl = tl[k]; src = "addopts"; RFLAG = tok[k] }
    }
  }
  if (pv) { emit("D", pl, "plugin-disabled"); return }
  if (rl == 0 || (is_int(rv) && rv + 0 <= 0)) { emit("D", rl ? rl : 1, "retries-not-configured"); return }
  if (fv) { emit("D", fl, "key-set"); return }
  if (src == "addopts") t = RFLAG " " rv " in addopts at line " rl
  else t = "reruns = " rv " at line " rl
  emit(exempt ? "X" : "F", rl, t " with --fail-on-flaky absent from addopts")
}

function toml_closed(v,    i, n, c, d, q, c3) {
  d = 0; q = ""; n = length(v)
  for (i = 1; i <= n; i++) {
    c = substr(v, i, 1); c3 = substr(v, i, 3)
    if (q != "") {
      if (length(q) == 3 && c3 == q) { q = ""; i += 2 }
      else if (length(q) == 1 && c == "\\" && q == "\"") i++
      else if (length(q) == 1 && c == q) q = ""
      continue
    }
    if (c3 == "'''" || c3 == "\"\"\"") { q = c3; i += 2; continue }
    if (c == "\"" || c == "'") { q = c; continue }
    if (c == "#") { while (i <= n && substr(v, i, 1) != "\n") i++; continue }
    if (c == "[" || c == "{") d++
    else if (c == "]" || c == "}") d--
  }
  return d <= 0 && q == ""
}


function vitest_scan(    i, j, s, rawline, c, d, seg_start, seg_colon, key, val, ve, obj, k, r, under, ret_n, first, pending) {
  d = 0; obj = 0
  ret_n = 0
  pending = ""
  OBJ[0] = 0; PARENT[0] = ""
  for (i = 1; i <= nlines; i++) {
    s = MASKL[i]
    rawline = RAWL[i]
    seg_start = 1; seg_colon = 0
    for (j = 1; j <= length(s); j++) {
      c = substr(s, j, 1)
      if (c == "{" || c == "[") {
        d++; obj++; OBJ[d] = obj; PARENT[d] = pending; pending = ""
        seg_start = j + 1; seg_colon = 0
        continue
      }
      if (c == "}" || c == "]") {
        if (d > 0) d--
        pending = ""
        seg_start = j + 1; seg_colon = 0
        continue
      }
      if (c == "," || c == ";") { pending = ""; seg_start = j + 1; seg_colon = 0; continue }
      if (substr(s, j, 3) == "...") {
        for (r = 1; r <= ret_n; r++) if (R_OBJ[r] == OBJ[d]) R_SPREAD[r] = 1
        j += 2; continue
      }
      if (c == ":" && !seg_colon) {
        seg_colon = 1
        key = substr(rawline, seg_start, j - seg_start)
        gsub(/[[:space:]]/, "", key)
        gsub(/['"`]/, "", key)
        if (key !~ /^[A-Za-z_$][A-Za-z0-9_$]*$/) continue
        pending = key
        under = 0
        for (k = d; k >= 1; k--) if (PARENT[k] == "test") { under = 1; break }
        if (!under) continue
        if (key == "retry" || (key == "count" && PARENT[d] == "retry")) {
          ve = value_end(s, j + 1)
          val = trim(substr(rawline, j + 1, ve - j))
          if (val == "") val = continued_value(i)
          if (key == "retry" && val ~ /^\{/) continue
          ret_n++
          R_LINE[ret_n] = i; R_VAL[ret_n] = val; R_KEY[ret_n] = key == "count" ? "retry.count" : "retry"
          R_OBJ[ret_n] = OBJ[d]; R_SPREAD[ret_n] = 0
          R_FIRE[ret_n] = !is_int(val) || val + 0 > 0
        }
      }
    }
  }
  first = 0
  for (r = 1; r <= ret_n; r++) if (R_FIRE[r] && !R_SPREAD[r]) { first = r; break }
  if (!first) {
    for (r = 1; r <= ret_n; r++) if (R_FIRE[r]) { emit("D", R_LINE[r], "spread-undecidable"); return }
    emit("D", ret_n ? R_LINE[1] : 1, "retries-not-configured"); return
  }
  val = R_KEY[first] ": " R_VAL[first] " at line " R_LINE[first]
  if (ret_n > 1) val = val "; " ret_n " retry occurrence(s)"
  emit(exempt ? "X" : "F", R_LINE[first], val " under a test key; Vitest has no option that fails a run on a retry-earned pass")
}

function continued_value(i,   k, ve) {
  for (k = i + 1; k <= nlines; k++) {
    if (MASKL[k] ~ /^[[:space:]]*$/) continue
    ve = value_end(MASKL[k], 1)
    return trim(substr(RAWL[k], 1, ve))
  }
  return ""
}

function value_end(s, from,   k, n, c, ld) {
  ld = 0; n = length(s)
  for (k = from; k <= n; k++) {
    c = substr(s, k, 1)
    if (c == "{" || c == "[" || c == "(") { ld++; continue }
    if (c == "}" || c == "]" || c == ")") { if (ld == 0) return k - 1; ld--; continue }
    if (c == "," && ld == 0) return k - 1
  }
  return n
}


function jest_scan(    i, s, r, ve, arg, seen, kind) {
  seen = 0
  for (i = 1; i <= nlines; i++) {
    s = MASKL[i]; r = RAWL[i]
    while (match(s, /(^|[^A-Za-z0-9_$.])jest[[:space:]]*\.[[:space:]]*retryTimes[[:space:]]*\(/)) {
      s = substr(s, RSTART + RLENGTH); r = substr(r, RSTART + RLENGTH)
      ve = value_end(s, 1)
      arg = trim(substr(r, 1, ve))
      if (arg == "" && s ~ /^[[:space:]]*$/) arg = continued_value(i)
      seen = 1
      if (is_int(arg) && arg + 0 <= 0) { emit("D", i, "retries-not-configured"); continue }
      kind = (RAWL[i] ~ EXEMPT_ERE || (i > 1 && RAWL[i - 1] ~ EXEMPT_ERE)) ? "X" : "F"
      emit(kind, i, "jest.retryTimes(" arg ") at line " i "; Jest has no option that fails a run on a retry-earned pass")
    }
  }
  if (!seen) emit("D", 1, "retries-not-configured")
}
