BEGIN {
  SQ = sprintf("%c", 39)
  Q  = "[\"" SQ "]"
  QC = "[\"" SQ ",]"
  NREQ = 3; REQ[1] = "GIT_DIR"; REQ[2] = "GIT_WORK_TREE"; REQ[3] = "GIT_CONFIG"
  MAXJOIN = 40
  HD_WORD = "^(\\\\?[A-Za-z_][A-Za-z0-9_]*|" SQ "[^" SQ "]*" SQ "|\"[^\"]*\")"
  QSPAN = "\"[^\"]*\"|" SQ "[^" SQ "]*" SQ
  HD_HEAD = 1
  QB = "[\"" SQ "`]"
  ASSIGN = "^[A-Za-z_][A-Za-z0-9_]*=(\"[^\"]*\"|" SQ "[^" SQ "]*" SQ "|[^ \t]*)[ \t]+"
  COMMAND_OVERRIDE = "^(awk|cat|cd|command|curl|cygpath|date|gh|git|grep|jq|mktemp|node|printf|python3|sed)$"
  if (functions != "") while ((getline line < functions) > 0) {
    gsub(/^[ \t]*(function[ \t]+)?|[ \t]*\(\).*/, "", line)
    if (line !~ COMMAND_OVERRIDE) TD_NAMES[line] = 1
  }
  TD_CD = "(^|[ \t;&|({])cd[ \t]+(-[^ \t]+[ \t]+)*\"?$"
  TD_PATTERN_OP = "^!?([A-Za-z_0-9]+|[@*])(\\[[^]]*\\])?[#%/^,]"
  TD_SPECIAL = "<<-?[ \t]*|\\\\.?|\"|[$][({]|[$]?" SQ "|[()#`}]"
  TD_MKTEMP = "^([^ \t]*/)?mktemp[ \t]([^)]*[ \t])?(-[A-Za-z]*d[A-Za-z]*|--directory)([ \t]|$)"
  TD_WRAPPED = "(\\|\\||&&)[ \t]*$"
  NOSYS_ON = "(GIT_CONFIG_NOSYSTEM" QB "?[ \t]*[=:][ \t]*" QB "?(1|true|yes)|GIT_CONFIG_SYSTEM" QB "?[ \t]*[=:])"
}

function g_ev(kind, ln, arg) {
  if (PJ_BODY && (kind == "S" || kind == "U")) kind = tolower(kind)
  if ((kind == "R" || kind == "F") && G_LAST == kind) return
  G_LAST = kind
  print "G\t" cur "\t" kind "\t" ln "\t" arg
}

function sh_command(t,   prev) {
  do {
    prev = t
    sub(/^[ \t]+/, "", t)
    sub(/^[({!][ \t]*/, "", t)
    sub(/^(if|then|do|else|elif|while|until|time|command|exec|builtin|eval)[ \t]+/, "", t)
    sub(ASSIGN, "", t)
    sub(/^env[ \t]+((-[^ \t]+|[A-Za-z_][A-Za-z0-9_]*=[^ \t]*)[ \t]+)*/, "", t)
  } while (t != prev)
  return t
}

function sh_runs_git(seg, data) {
  if (!index(seg, "git")) return 0
  if (!data && (seg ~ /\$\([ \t]*git([ \t)]|$)/ || seg ~ /`[ \t]*git[ \t]/)) return 1
  return sh_command(seg) ~ /^git([ \t]|$)/
}

function sh_global_env(seg, ln) {
  if (!index(seg, "GIT_CONFIG_")) return
  if (seg ~ /^[ \t]*(export|(declare|typeset)[ \t]+-[A-Za-z]*x[A-Za-z]*)[ \t]/) {
    if (seg ~ /[ \t]GIT_CONFIG_GLOBAL(=|[ \t]|$)/) g_ev("S", ln, "G")
    if (seg ~ ("[ \t]" NOSYS_ON)) g_ev("S", ln, "N")
  }
  if (seg ~ /^[ \t]*(do[ \t]+|then[ \t]+)?unset[ \t]/) {
    if (seg ~ /GIT_CONFIG_GLOBAL/) g_ev("U", ln, "G")
    if (seg ~ /GIT_CONFIG_NOSYSTEM/) g_ev("U", ln, "N")
  }
}

function sh_global(s, ln, data, loop,   t, parts, np, k, m) {
  if (!index(s, "git") && !index(s, "GIT_CONFIG_")) return
  t = s
  gsub(/\\[$`"]/, "", t)
  while (match(t, QSPAN)) {
    m = substr(t, RSTART, RLENGTH)
    if (substr(m, 1, 1) == SQ) m = "_"
    else if (m !~ /\$\(/ && m !~ /`/) { gsub(/[|;&]/, "_", m); sub(/^"/, "\002", m); sub(/"$/, "\002", m) }
    else m = "\001" substr(m, 2, RLENGTH - 2) "\001"
    t = substr(t, 1, RSTART - 1) m substr(t, RSTART + RLENGTH)
  }
  if (match(t, ("[\"" SQ "]"))) t = substr(t, 1, RSTART - 1)
  gsub(/\002/, "\"", t)
  np = split(t, parts, /[ \t]*(\|\|?|&&|;)[ \t]*/)
  for (k = 1; k <= np; k++) {
    if (!data) {
      sh_global_env(parts[k], ln)
      if (loop && parts[k] ~ /^[ \t]*(do[ \t]+)?unset[ \t]/) { g_ev("U", ln, "G"); g_ev("U", ln, "N") }
    }
    if (!sh_runs_git(parts[k], data)) continue
    TD_GIT[cur] = 1
    if (!(parts[k] ~ /GIT_CONFIG_GLOBAL=/ && parts[k] ~ NOSYS_ON)) g_ev("R", ln, "")
  }
}

function env_rhs(r) {
  sub(/^[ \t]+/, "", r)
  if (r ~ /\*\*[ \t]*(os[ \t]*\.[ \t]*)?environ/ || r ~ /\.\.\.[ \t]*process[ \t]*\.[ \t]*env/ ||
      r ~ /^(os[ \t]*\.[ \t]*)?environ[ \t]*\.[ \t]*copy/ || r ~ /^dict[ \t]*\([ \t]*(os[ \t]*\.[ \t]*)?environ[ \t]*[,)]/)
    return "inherit"
  if (r ~ /^[{]/ || r ~ /^dict[ \t]*\(/) {
    if (r ~ /environ[ \t]*\.[ \t]*items[ \t]*\(/ || r ~ /entries[ \t]*\([ \t]*process[ \t]*\.[ \t]*env/)
      return (r ~ /GIT_/ ? "fresh" : "inherit")
    return "fresh"
  }
  if (r ~ /environ|process[ \t]*\.[ \t]*env/)
    return (r ~ /GIT_/ ? "fresh" : "inherit")
  return ""
}

function env_class(nm) {
  if (nm ~ /^(os\.)?environ$|^process\.env$/) return "inherit"
  if (!(nm in ENVK)) return ""
  return (ENVG[nm] && ENVN[nm]) ? "full" : ENVK[nm]
}

function call_env(s, js,   v, nm, cls, t, c, best) {
  if (js) { if (!match(s, /[{,][ \t]*env[ \t]*(:|[,}])/)) return "none"
    if (substr(s, RSTART + RLENGTH - 1, 1) != ":") { s = "env"; RSTART = 1; RLENGTH = 0 } }
  else if (!match(s, /[(,][ \t]*env[ \t]*=[^=]/)) return "none"
  v = substr(s, RSTART + RLENGTH - (js ? 0 : 1))
  sub(/^[ \t]+/, "", v)
  if (v ~ /^[{]/ || v ~ /^dict[ \t]*\(/) {
    if (index(v, "GIT_CONFIG_GLOBAL") && v ~ NOSYS_ON) return "full"
    best = ""; t = v
    while (match(t, /(\.\.\.|\*\*)[ \t]*[A-Za-z_][A-Za-z0-9_.]*/)) {
      nm = substr(t, RSTART, RLENGTH); t = substr(t, RSTART + RLENGTH)
      sub(/^(\.\.\.|\*\*)[ \t]*/, "", nm)
      c = env_class(nm)
      if (c == "full") return "full"
      if (c == "") { if (best == "") best = "defer:" nm }
      else if (c == "inherit" && best !~ /^defer/) best = "inherit"
    }
    if (best != "") return best
    cls = env_rhs(v)
    return cls == "" ? "fresh" : cls
  }
  if (match(v, /^((self|this)\.)?[A-Za-z_][A-Za-z0-9_]*/)) {
    nm = substr(v, 1, RLENGTH)
    c = env_class(nm)
    return c == "" ? "defer:" nm : c
  }
  return "inherit"
}

function g_flush(   nm) {
  if (cur == "") return
  for (nm in ENVK) print "G\t" cur "\tK\t0\t" nm "=" env_class(nm)
}

function py_runs_git(s,   t) {
  if (!index(s, "git")) return 0
  t = s
  gsub(("([A-Za-z]*(Error|Exception|Expired)|which|assert[A-Za-z]*|skipTest|startswith|endswith|get|index|count|find|split|join|print)[ \t]*\\([ \t]*" Q "git" Q), "", t)
  return t ~ ("\\[[ \t]*" Q "git" Q "[ \t]*[],]") || t ~ ("\\([ \t]*" Q "git" Q "[ \t]*,") ||
         t ~ ("(run|call|check_output|check_call|Popen|system|popen|getoutput|getstatusoutput)[ \t]*\\([ \t]*" Q "git[ \t]")
}

function js_runs_git(s) {
  if (!index(s, "git")) return 0
  return s ~ ("(execFileSync|execFile|spawnSync|spawn|execa|execaSync|execFileAsync)[ \t]*\\([ \t]*" QB "git" QB "[ \t]*[,)]") ||
         s ~ ("(execSync|exec|execAsync)[ \t]*\\([ \t]*" QB "git[ \t]")
}

function pj_global(s, ln, js,   nm, rhs, cls, v, i, t) {
  PJ_BODY = (s ~ /^[ \t]/)
  if (match(s, /(Object[ \t]*\.[ \t]*assign[ \t]*\([ \t]*process[ \t]*\.[ \t]*env|environ[ \t]*\.[ \t]*update[ \t]*\()[ \t]*,?[ \t]*[A-Za-z_][A-Za-z0-9_.]*[ \t]*\)/)) {
    nm = substr(s, RSTART, RLENGTH)
    sub(/^.*[(,][ \t]*/, "", nm); sub(/[ \t]*\)$/, "", nm)
    if (env_class(nm) == "full") { g_ev("S", ln, "G"); g_ev("S", ln, "N") }
  }
  if (index(s, "GIT_CONFIG_")) {
    if (js) {
      if (s ~ ("process[ \t]*\\.[ \t]*env[ \t]*(\\.[ \t]*GIT_CONFIG_GLOBAL|\\[[ \t]*" QB "GIT_CONFIG_GLOBAL" QB "[ \t]*\\])[ \t]*(\\?\\?|\\|\\|)?=[^=]") ||
          (s ~ /Object[ \t]*\.[ \t]*assign[ \t]*\([ \t]*process[ \t]*\.[ \t]*env/ && index(s, "GIT_CONFIG_GLOBAL"))) g_ev("S", ln, "G")
      if (s ~ ("process[ \t]*\\.[ \t]*env[ \t]*(\\.[ \t]*GIT_CONFIG_NOSYSTEM|\\[[ \t]*" QB "GIT_CONFIG_NOSYSTEM" QB "[ \t]*\\])[ \t]*(\\?\\?|\\|\\|)?=[ \t]*" QB "?(1|true|yes)") ||
          (s ~ /Object[ \t]*\.[ \t]*assign[ \t]*\([ \t]*process[ \t]*\.[ \t]*env/ && s ~ NOSYS_ON)) g_ev("S", ln, "N")
      if (s ~ /delete[ \t]+process[ \t]*\.[ \t]*env[^;]*GIT_CONFIG_GLOBAL/) g_ev("U", ln, "G")
      if (s ~ /delete[ \t]+process[ \t]*\.[ \t]*env[^;]*GIT_CONFIG_NOSYSTEM/) g_ev("U", ln, "N")
    } else {
      if (s ~ ("environ[ \t]*\\[[ \t]*" Q "GIT_CONFIG_GLOBAL" Q "[ \t]*\\][ \t]*=[^=]") ||
          s ~ ("(environ[ \t]*\\.[ \t]*setdefault|setenv|putenv)[ \t]*\\([ \t]*" Q "GIT_CONFIG_GLOBAL" Q) ||
          ((s ~ /environ[ \t]*\.[ \t]*update[ \t]*\(/ || s ~ /patch[ \t]*\.[ \t]*dict[ \t]*\([ \t]*(os[ \t]*\.[ \t]*)?environ/) && index(s, "GIT_CONFIG_GLOBAL"))) g_ev("S", ln, "G")
      if (s ~ ("environ[ \t]*\\[[ \t]*" Q "GIT_CONFIG_NOSYSTEM" Q "[ \t]*\\][ \t]*=[ \t]*" Q "?(1|true|yes)") ||
          s ~ ("(environ[ \t]*\\.[ \t]*setdefault|setenv|putenv)[ \t]*\\([ \t]*" Q "GIT_CONFIG_NOSYSTEM" Q "[ \t]*,[ \t]*" Q "?(1|true|yes)") ||
          ((s ~ /environ[ \t]*\.[ \t]*update[ \t]*\(/ || s ~ /patch[ \t]*\.[ \t]*dict[ \t]*\([ \t]*(os[ \t]*\.[ \t]*)?environ/) && s ~ NOSYS_ON)) g_ev("S", ln, "N")
      if (pops_literal(s, "GIT_CONFIG_GLOBAL")) g_ev("U", ln, "G")
      if (pops_literal(s, "GIT_CONFIG_NOSYSTEM")) g_ev("U", ln, "N")
      for (v in LOOPVAR)
        if (pops_var(s, v)) {
          if (LOOPG[v]) g_ev("U", ln, "G")
          if (LOOPN[v]) g_ev("U", ln, "N")
        }
    }
    for (nm in ENVK)
      if (s ~ /(^|[^A-Za-z0-9_])(del|delete)[ \t]/ && (index(s, nm "[") || index(s, nm ".GIT_CONFIG")) || index(s, nm ".pop")) {
        if (index(s, "GIT_CONFIG_GLOBAL")) ENVG[nm] = 0
        if (index(s, "GIT_CONFIG_NOSYSTEM")) ENVN[nm] = 0
        if (s ~ /GIT_CONFIG_(GLOBAL|NOSYSTEM)/ && ENVK[nm] == "inherit") ENVK[nm] = "fresh"
      } else if (index(s, nm ".update") || index(s, nm "[") || index(s, nm ".setdefault") || index(s, nm ".GIT_CONFIG")) {
        if (index(s, "GIT_CONFIG_GLOBAL")) ENVG[nm] = 1
        if (s ~ NOSYS_ON || s ~ ("GIT_CONFIG_NOSYSTEM" Q "?[ \t]*\\][ \t]*=[ \t]*" Q "?(1|true|yes)")) ENVN[nm] = 1
      }
  }
  if (js ? match(s, /^[ \t]*((const|let|var)[ \t]+)?((this)\.)?[A-Za-z_][A-Za-z0-9_]*[ \t]*=[^=]/) \
         : match(s, /^[ \t]*((self)\.)?[A-Za-z_][A-Za-z0-9_]*[ \t]*=[^=]/)) {
    nm = substr(s, RSTART, RLENGTH - 1)
    rhs = substr(s, RSTART + RLENGTH - 1)
    sub(/^[ \t]*((const|let|var)[ \t]+)?/, "", nm)
    sub(/[ \t]*=$/, "", nm)
    cls = env_rhs(rhs)
    if (cls != "") {
      ENVK[nm] = cls
      ENVG[nm] = (index(rhs, "GIT_CONFIG_GLOBAL") > 0)
      ENVN[nm] = (rhs ~ NOSYS_ON)
      t = rhs
      while (match(t, /(\.\.\.|\*\*)[ \t]*[A-Za-z_][A-Za-z0-9_.]*/)) {
        v = substr(t, RSTART, RLENGTH); t = substr(t, RSTART + RLENGTH)
        sub(/^(\.\.\.|\*\*)[ \t]*/, "", v)
        if (v != nm && env_class(v) == "full") { ENVG[nm] = 1; ENVN[nm] = 1 }
      }
    } else delete ENVK[nm]
  }
  if (js ? js_runs_git(s) : py_runs_git(s)) {
    cls = call_env(s, js)
    if (cls == "fresh") { G_LAST = "B"; print "G\t" cur "\tB\t" ln "\t" }
    else if (cls ~ /^defer:/) { G_LAST = "D"; print "G\t" cur "\tD\t" ln "\t" substr(cls, 7) (s ~ /^[ \t]/ ? ":F" : "") }
    else if (cls != "full") g_ev(s ~ /^[ \t]/ ? "F" : "R", ln, "")
  }
  PJ_BODY = 0
}

function pj_join(s) {
  if (pending == "") pstart = FNR
  pending = (pending == "" ? s : pending " " s)
  depth += gsub(/[[({]/, "", s) - gsub(/[]})]/, "", s)
  joined++
  if (depth <= 0 || joined >= MAXJOIN) py_drain()
}

function hd_scan(s) {
  gsub(/<<</, "\003\003\003", s)
  HD_SCANNING = 1
  td_code(s, HD_OUTER, HD_KIND, HD_QUIET)
  HD_SCANNING = 0
}

function hd_open(s, strip,   d) {
  if (!match(s, HD_WORD)) return
  d = substr(s, 1, RLENGTH)
  sub(/^\\/, "", d)
  sub("^" Q, "", d)
  sub(Q "$", "", d)
  if (d != "") { HD_DELIM[++HD_N] = d; HD_STRIP[HD_N] = strip }
}

function hd_is_term(raw, delim, strip,   t) {
  t = raw
  if (strip) sub(/^\t+/, "", t)
  return t == delim
}

function hd_step(raw,   before) {
  if (HD_ACTIVE) {
    hd_line = 1
    if (hd_is_term(raw, HD_DELIM[HD_HEAD], HD_STRIP[HD_HEAD])) {
      HD_HEAD++
      if (HD_HEAD > HD_N) HD_ACTIVE = 0
    }
    return
  }
  hd_line = 0
  before = HD_N
  hd_scan(raw)
  if (HD_N > before) HD_ACTIVE = 1
}

function ident_write(s,   t) {
  if (!index(s, "user.")) return 0
  t = s
  gsub(/config[ \t]+(--[a-zA-Z-]+[ \t]+)*--(get|get-all|get-regexp|get-urlmatch|list)([ \t]+--[a-zA-Z-]+)*[ \t]+user\.(email|name)/, " ", t)
  return t ~ /config[ \t]+(--[a-zA-Z-]+[ \t]+)*user\.(email|name)([ \t]|$)/
}
function is_fixture(s,   argv) {
  if (!index(s, "git") && !index(s, "user.") && !index(s, "worktree")) return 0
  if (s ~ /git[a-zA-Z_]*[ \t]+(-[^ \t]+[ \t]+[^ \t]+[ \t]+)*(init|clone)([ \t]|$)/ ||
      s ~ /git_init[a-zA-Z_]*[ \t(]/ ||
      ident_write(s) ||
      s ~ /-c[ \t]+user\.(email|name)=/) return 1
  argv = s
  gsub(QC, " ", argv)
  if (argv ~ /(^|[^a-zA-Z_])git[ \t]*\(?[ \t]+(-[^ \t]+[ \t]+[^ \t]+[ \t]+)*(init|clone)([ \t]|$)/ ||
      ident_write(argv) ||
      argv ~ /-c[ \t]+user\.(email|name)=/ ||
      argv ~ /worktree[ \t]+add([ \t]|$)/) return 1
  return 0
}

function pops_literal(s, name) {
  if (!index(s, "environ") && !index(s, "delenv")) return 0
  return s ~ ("(environ[ \t]*\\.[ \t]*pop|delenv)[ \t]*\\([ \t]*" Q name Q) ||
         s ~ ("del[ \t]+os[ \t]*\\.[ \t]*environ[ \t]*\\[[ \t]*" Q name Q)
}

function pops_var(s, v) {
  if (!index(s, "environ") && !index(s, "delenv")) return 0
  return s ~ ("(environ[ \t]*\\.[ \t]*pop|delenv)[ \t]*\\([ \t]*" v "[ \t]*[,)]") ||
         s ~ ("del[ \t]+os[ \t]*\\.[ \t]*environ[ \t]*\\[[ \t]*" v "[ \t]*\\]")
}

function py_logical(s,   i, v, hdr, cname, islist) {
  if (is_fixture(s)) print "FIXTURE\t" cur
  if (match(s, /^[ \t]*[A-Za-z_][A-Za-z0-9_]*[ \t]*=/)) {
    cname = substr(s, RSTART, RLENGTH)
    sub(/^[ \t]+/, "", cname)
    sub(/[ \t]*=.*/, "", cname)
    islist = (s ~ /^[ \t]*[A-Za-z_][A-Za-z0-9_]*[ \t]*=[ \t]*[[(]/)
    for (i = 1; i <= NREQ; i++) CONST[cname, REQ[i]] = (islist && s ~ (Q REQ[i] Q))
  }
  if (match(s, /for[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]+in[ \t]*[[(]/)) {
    v = substr(s, RSTART, RLENGTH)
    sub(/^for[ \t]+/, "", v)
    sub(/[ \t]+in[ \t]*[[(]$/, "", v)
    LOOPVAR[v] = 1
    for (i = 1; i <= NREQ; i++) BOUND[v, REQ[i]] = (s ~ (Q REQ[i] Q))
    LOOPG[v] = (s ~ (Q "GIT_CONFIG_GLOBAL" Q))
    LOOPN[v] = (s ~ (Q "GIT_CONFIG_NOSYSTEM" Q))
  } else if (match(s, /for[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]+in[ \t]+[A-Za-z_][A-Za-z0-9_]*/)) {
    hdr = substr(s, RSTART, RLENGTH)
    v = hdr
    sub(/^for[ \t]+/, "", v)
    sub(/[ \t]+in[ \t]+.*/, "", v)
    cname = hdr
    sub(/^for[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]+in[ \t]+/, "", cname)
    LOOPVAR[v] = 1
    for (i = 1; i <= NREQ; i++) BOUND[v, REQ[i]] = CONST[cname, REQ[i]]
    LOOPG[v] = 0; LOOPN[v] = 0
  }
  for (i = 1; i <= NREQ; i++)
    if (pops_literal(s, REQ[i])) CLEARED[REQ[i]] = 1
  for (v in LOOPVAR)
    if (pops_var(s, v))
      for (i = 1; i <= NREQ; i++)
        if (BOUND[v, REQ[i]]) CLEARED[REQ[i]] = 1
  pj_global(s, pstart, 0)
}

function py_drain() {
  if (pending != "") {
    if (isjs) pj_global(pending, pstart, 1)
    else py_logical(pending)
    pending = ""; depth = 0; joined = 0
  }
}

function flush_py(   i) {
  if (cur == "") return
  for (i = 1; i <= NREQ; i++) if (!CLEARED[REQ[i]]) return
  print "CLEARS\t" cur
}

function is_cont(s,   t) {
  t = s
  sub(/[ \t]+$/, "", t)
  return t ~ /(^|[^\\])(\\\\)*\\$/
}

function env_clears(s,   i, ok) {
  if (s !~ /(^|[ \t;|&])env[ \t]/) return 0
  for (i = 1; i <= NREQ; i++) {
    ok = (s ~ ("-u[ \t]*" REQ[i] "([^A-Za-z0-9_]|$)") ||
          s ~ ("--unset=" REQ[i] "([^A-Za-z0-9_]|$)") ||
          s ~ ("--unset[ \t]+" REQ[i] "([^A-Za-z0-9_]|$)"))
    if (!ok) return 0
  }
  return 1
}

function unset_clears(s,   u, i) {
  if (s !~ /^[ \t]*unset[ \t]/) return 0
  u = s
  sub(/^[ \t]*unset[ \t]+/, "", u)
  sub(/;.*/, "", u)
  for (i = 1; i <= NREQ; i++)
    if (u !~ ("(^|[^A-Za-z0-9_])" REQ[i] "([^A-Za-z0-9_]|$)")) return 0
  return 1
}

function td_unquote(s, quote) {
  if (match(s, quote == SQ ? SQ : "(^|[^\\\\])(\\\\\\\\)*" SQ)) return substr(s, RSTART + RLENGTH)
  TD_QUOTE = quote
  return ""
}

function td_code(s, outer, kind, hidden,   c, text, out, dq, depth, tick, brace, quiet) {
  out = ""; dq = 0; depth = 0; tick = 0; TD_QUOTE = ""
  if (HD_SCANNING) {
    dq = HD_DQ; depth = HD_DEPTH; tick = HD_TICK
    if (HD_QUOTE != "") s = td_unquote(s, HD_QUOTE)
  }
  while (match(s, TD_SPECIAL)) {
    text = substr(s, 1, RSTART - 1)
    c = substr(s, RSTART, RLENGTH)
    s = substr(s, RSTART + RLENGTH)
    brace = !dq && depth && kind[depth] ~ /^[{]/
    quiet = TD_BLANK && (dq || (depth && hidden[depth]))
    if (!quiet) out = out text
    if (c == "\"") dq = !dq
    else if (c == "`" && tick && tick == depth) { c = ")"; tick = 0; dq = outer[depth--] }
    else if (c == "`" || c ~ /^[$][({]$/) {
      hidden[depth + 1] = (c == "${") && (dq || (depth && hidden[depth]))
      outer[++depth] = dq; dq = 0
      kind[depth] = (c != "${") ? "(" : (!outer[depth] || s ~ TD_PATTERN_OP) ? "{quotes" : "{"
      if (c == "`") { tick = depth; c = "$(" }
      else if (c == "${" && quiet) c = ""
    }
    else if (c == "}") { if (brace) dq = outer[depth--]; if (quiet) c = "" }
    else if (dq) c = "_"
    else if (c == SQ || c == "$" SQ) {
      if (!brace || kind[depth] == "{quotes") s = td_unquote(s, c)
      c = "_"
    }
    else if (brace) c = "_"
    else if (c == "(") {
      kind[depth + 1] = (out ~ /\($/ || (depth && kind[depth] == "((")) ? "((" : "("
      outer[++depth] = 0; hidden[depth] = 0
    }
    else if (c ~ /^<</) { if (HD_SCANNING && !(depth && kind[depth] == "((")) hd_open(s, c ~ /^<<-/) }
    else if (c == ")") { if (depth) dq = outer[depth--] }
    else if (c == "#") {
      if (out == "" || out ~ /[ \t;]$/) { s = ""; c = "" }
    }
    else c = "_"
    out = out c
  }
  if (HD_SCANNING) { HD_DQ = dq; HD_DEPTH = depth; HD_TICK = tick; HD_QUOTE = TD_QUOTE }
  TD_UNCLOSED = depth
  return out (TD_BLANK && (dq || (depth && hidden[depth])) ? "" : s)
}

function td_flat(s) {
  TD_BLANK = 1
  s = td_code(s)
  TD_BLANK = 0
  while (gsub(/[$<>]?\([^()]*\)/, "_", s)) continue
  gsub(/[0-9]*[<>]&[0-9-]*|&>>?/, " ", s)
  return s
}

function td_close(s,   depth, at) {
  depth = 1; at = 0
  while (match(s, /[()]/)) {
    at += RSTART
    if (substr(s, RSTART, 1) == "(") depth++
    else if (--depth == 0) return at
    s = substr(s, RSTART + 1)
  }
  return at + length(s) + 1
}

function td_word(s) {
  sub(/^[ \t]+/, "", s)
  return (match(s, /^[A-Za-z_][A-Za-z0-9_:]*/) && substr(s, RLENGTH + 1, 1) != "=") ? substr(s, 1, RLENGTH) : ""
}

function td_next(   sep) {
  if (!match(TD_REST, /\|\||&&|[;|&)]/)) { TD_PART = TD_REST; TD_REST = ""; return "" }
  TD_PART = substr(TD_REST, 1, RSTART - 1)
  sep = substr(TD_REST, RSTART, RLENGTH)
  TD_REST = substr(TD_REST, RSTART + RLENGTH)
  return sep
}

function td_commands(s,   n, k, sep, after, word) {
  TD_REST = td_flat(s)
  n = 0; sep = "&&"
  while (TD_REST != "") {
    after = td_next()
    if (TD_PART ~ /^[ \t]*(([}]|fi|esac|done)([ \t].*)?)?$/) continue
    TD_PART = sh_command(TD_PART)
    word = (TD_PART ~ TD_MKTEMP) ? "mktemp" : td_word(TD_PART)
    if (sep != "&&" && !(sep == "||" && word ~ /^(mktemp|exit|return|false)$/)) for (k = 1; k <= n; k++) TD_LOST[k] = 1
    if (word in TD_NAMES || (word == "mktemp" && TD_PART ~ TD_MKTEMP)) { TD_ORIGIN[++n] = word; TD_LOST[n] = 0 }
    sep = after
  }
  return n
}

function td_feed(s,   sep, after, word) {
  TD_REST = td_flat(s); sep = ";"
  while (TD_BLOCK && TD_REST != "") {
    after = td_next()
    while (TD_BLOCK && TD_PART ~ /[^ \t]/) {
      sub(/^[ \t]+/, "", TD_PART)
      if (TD_PART ~ /^(if|case|for|while|until|select)[ \t]/) { TD_DEPTH++; break }
      if (sub(/^[{]/, "", TD_PART)) { TD_DEPTH++; continue }
      if (TD_PART ~ /^([}]|fi|esac|done)([ \t]|$)/) { if (--TD_DEPTH == 0) TD_BLOCK = 0; break }
      if (sub(/^(else|elif)([ \t]+|$)/, "", TD_PART)) { if (TD_DEPTH == 1) TD_BLOCK = 0; continue }
      if (sub(/^(then|do)([ \t]+|$)/, "", TD_PART)) continue
      if (TD_DEPTH == 1 && sep == ";" && (word = td_word(TD_PART)) != "") TD_STOPS[TD_BLOCK] = TD_STOPS[TD_BLOCK] " " word
      break
    }
    if (TD_PART ~ /[^ \t]/ || after != ";") sep = after
  }
}

function td_open(rest) {
  TD_BLOCK = ++TD_GUARDS; TD_DEPTH = 1
  td_feed(rest)
  return TD_GUARDS
}

function td_guard(line, head, rest, opener,   before, value) {
  before = ""
  if (opener == "$") {
    if (!match(head, /(^|[ \t;&|({!])[A-Za-z_][A-Za-z0-9_]*=("[^"]*|[^ \t"]*)$/)) return 0
    value = substr(head, RSTART)
    if (index(value, "$(")) return 0
    before = substr(head, 1, RSTART)
    if (before ~ /(^|[ \t;&|({])(local|declare|typeset|readonly|export)[ \t]+([^;&|]*[ \t])?$/) return 0
    value = (value ~ /="[^"]*$/ && match(rest, /^[^"]*"/)) ? substr(rest, 1, RLENGTH) : ""
    rest = substr(rest, length(value) + 1)
    if (match(rest, /^[^ \t;&|]+/)) { value = value substr(rest, 1, RLENGTH); rest = substr(rest, RLENGTH + 1) }
    if (index(value, "$(")) return 0
  } else if (line !~ /^[ \t]*(IFS=[^ \t]*[ \t]+)?read[ \t][^;&|]*<[ \t]*<\([^;&|]*\)[ \t]*\|\|/) return 0
  rest = td_flat(rest)
  if (before ~ /![ \t]*$/) {
    if (before !~ /^[ \t]*(el)?if[ \t]+(.*\|\|[ \t]*)?![ \t]*$/ || before ~ /&&/) return 0
    if (!match(rest, /;[ \t]*then([ \t]|$)/) || substr(rest, 1, RSTART) ~ /&&/) return 0
    if (!TD_THEN) TD_THEN = td_open(substr(rest, RSTART + RLENGTH))
    return TD_THEN
  }
  sub(/^[ \t]*(&&[^;|&]*)*/, "", rest)
  if (!sub(/^\|\|[ \t]*/, "", rest)) return 0
  if (sub(/^[{]/, "", rest)) return td_open(rest)
  TD_REST = rest; td_next()
  TD_STOPS[++TD_GUARDS] = td_word(TD_PART)
  return TD_GUARDS
}

function td_read_names(head,   w, n, k, names) {
  if (!match(head, /(^|[ \t;&|({!])read[ \t][^;&|<]*<[ \t]*$/)) return ""
  n = split(substr(head, RSTART + 1, RLENGTH - 1), w, /[ \t<]+/)
  names = ""
  for (k = 2; k <= n; k++) if (w[k] ~ /^[A-Za-z_][A-Za-z0-9_]+$|^[A-Za-z]$/) names = names " " w[k]
  return names
}

function td_captures(line, ln,   head, tail, end, opener, n, k, j, m, var, guard, names) {
  head = ""; tail = line; TD_THEN = 0
  while (match(tail, /[$<]\(/)) {
    opener = substr(tail, RSTART, 1)
    head = head substr(tail, 1, RSTART - 1)
    tail = substr(tail, RSTART + RLENGTH)
    if (substr(tail, 1, 1) == "(") { head = head opener "("; continue }
    end = td_close(tail)
    if (n = td_commands(substr(tail, 1, end - 1))) {
      var = ""
      if (match(head, /[A-Za-z_][A-Za-z0-9_]*=("[^"]*|[^ \t"]*)$/)) { var = substr(head, RSTART); sub(/=.*/, "", var) }
      guard = td_guard(line, head, substr(tail, end + 1), opener)
      m = (FN == "") ? 0 : split(var != "" ? var : td_read_names(head), names, " ")
      for (k = 1; k <= n; k++) {
        TD_CAND[++TD_N] = cur "\t" ln "\t" TD_ORIGIN[k] "\t" var "\t" FN "\t" (TD_LOST[k] ? 0 : guard) "\t" (head ~ TD_CD)
        for (j = 1; j <= m; j++) { TD_FROM[names[j]] = TD_FROM[names[j]] " " TD_ORIGIN[k]; TD_HOT = 1; td_leak(names[j]) }
      }
    }
    head = head opener "("
  }
}

function td_locals(line,   n, w, k, ref) {
  n = split(td_flat(line), w, /[ \t]+/)
  ref = 0
  for (k = 1; k <= n; k++) {
    if (w[k] ~ /^-/) { if (w[k] ~ /n/) ref = 1 }
    else if (!ref && match(w[k], /^[A-Za-z_][A-Za-z0-9_]*/)) TD_LOCAL[substr(w[k], 1, RLENGTH)] = 1
  }
}

function td_leak(name) {
  if (!(name in TD_LOCAL)) TD_LEAK[cur, FN] = 1
}

function td_taint(line,   v, name, rhs) {
  if (!match(line, /^[ \t]*(local[ \t]+)?[A-Za-z_][A-Za-z0-9_]*=/)) return
  name = substr(line, RSTART, RLENGTH - 1)
  rhs = substr(line, RSTART + RLENGTH)
  sub(/^[ \t]*(local[ \t]+)?/, "", name)
  for (v in TD_FROM)
    if (v != name && TD_FROM[v] != "" && td_reads(rhs, v)) { TD_FROM[name] = TD_FROM[name] TD_FROM[v]; td_leak(name) }
}

function td_reads(s, v,   at) {
  while (at = index(s, v)) {
    if ((at > 1 && substr(s, at - 1, 1) == "$") || (at > 2 && substr(s, at - 2, 2) == "${"))
      if (substr(s, at + length(v), 1) !~ /[A-Za-z0-9_]/) return 1
    s = substr(s, at + length(v))
  }
  return 0
}

function td_prints(line,   v) {
  gsub(/[0-9&]*>[ \t]*\/dev\/null/, "", line)
  if (line !~ /(^|[ \t;&|({])(printf|echo|pwd|cygpath)([ \t);]|$)/ || line ~ />[^&]/) return
  for (v in TD_FROM)
    if (TD_FROM[v] != "" && td_reads(line, v)) {
      if (line ~ /printf[ \t]+-v[ \t]/) TD_LEAK[cur, FN] = 1
      else TD_YIELD[cur, FN] = TD_YIELD[cur, FN] TD_FROM[v]
    }
}

function td_candidate(line,   w) {
  if (index(line, "mktemp")) return 1
  while (match(line, /([$<]\(|`)[ \t]*[A-Za-z_][A-Za-z0-9_:]*/)) {
    w = substr(line, RSTART, RLENGTH)
    sub(/^[$<(`]+[ \t]*/, "", w)
    if (w in TD_NAMES) return 1
    line = substr(line, RSTART + RLENGTH)
  }
  return 0
}

function td_logical(s, ln,   line, name, k, n) {
  if (TD_OPEN != "") {
    TD_OPEN = TD_OPEN (TD_OPEN ~ /[ \t(;|&]$/ ? " " : ";") s
    s = td_code(TD_OPEN)
    if ((TD_UNCLOSED || s ~ TD_WRAPPED) && ++TD_OPEN_N < MAXJOIN) return
    s = TD_OPEN; ln = TD_OPEN_LN; TD_OPEN = ""
  }
  if (TD_BLOCK) td_feed(s)
  line = s
  if (index(s, "()") && match(s, /^[ \t]*(function[ \t]+)?[A-Za-z_][A-Za-z0-9_:]*[ \t]*\(\)[ \t]*[{(]/)) {
    name = substr(s, RSTART, RLENGTH)
    line = substr(s, RSTART + RLENGTH)
    FN_SUBSHELL = (name ~ /\($/)
    sub(/^[ \t]*(function[ \t]+)?/, "", name)
    sub(/[ \t]*\(\).*/, "", name)
    match(s, /^[ \t]*/)
    FN = name; FN_END = substr(s, 1, RLENGTH)
    FN_ONELINE = (line ~ /[})][ \t]*$/)
    split("", TD_FROM); split("", TD_LOCAL); TD_HOT = 0
    TD_DEF[cur, FN] = 1
  } else if (FN != "" && (index(s, FN_END "}") == 1 || index(s, FN_END ")") == 1)) FN = ""
  if (FN != "" && line ~ /^[ \t]*(local|declare|typeset)[ \t]/) td_locals(line)
  if (td_candidate(line)) {
    line = td_code(line)
    if (line ~ TD_WRAPPED || (TD_UNCLOSED && line ~ /[$<]\([ \t]*[A-Za-z_]/)) {
      if (TD_OPEN_N < MAXJOIN) { TD_OPEN = TD_UNCLOSED ? s : line; TD_OPEN_LN = ln; TD_OPEN_N = 0; return }
      TD_OPEN_N = 0
    }
    td_captures(line, ln)
  }
  if (FN != "") {
    if (index(line, "exit") && !FN_SUBSHELL && td_flat(line) ~ /(^|[ \t;&|])exit([ \t;]|$)/) TD_EXITS[cur, FN] = 1
    if ((index(line, "mktemp") || td_word(line) in TD_NAMES) && line !~ /(^|[^0-9])1?>[^&]/) {
      n = td_commands(line)
      for (k = 1; k <= n; k++) TD_YIELD[cur, FN] = TD_YIELD[cur, FN] " " TD_ORIGIN[k]
    }
    if (TD_HOT && index(line, "$")) { line = td_code(line); td_taint(line); td_prints(line) }
    if (FN_ONELINE) FN = ""
  }
}

function td_nearest(file, base,   dir, f, n, j) {
  dir = file
  n = split(TD_BY_BASE[base], f, " ")
  while (n) {
    if (!sub(/[^\/]*\/?$/, "", dir)) dir = ""
    for (j = 1; j <= n; j++) if (f[j] != file && index(f[j], dir) == 1) return f[j]
    if (dir == "") return ""
  }
  return ""
}

function td_link(   file, n, k, b, near) {
  for (file in TD_SOURCES) {
    n = split(TD_SOURCES[file], b, " ")
    for (k = 1; k <= n; k++) {
      near = td_nearest(file, b[k])
      if (near != "") TD_HELPERS[file] = TD_HELPERS[file] " " near
    }
  }
}

function td_closure(file, queue,   n, i, k, m, h, seen) {
  queue[n = 1] = file; seen[file] = 1
  for (i = 1; i <= n; i++) {
    m = split(TD_HELPERS[queue[i]], h, " ")
    for (k = 1; k <= m; k++) if (!(h[k] in seen)) { seen[h[k]] = 1; queue[++n] = h[k] }
  }
  return n
}

function td_suites(   file, n, i, queue, runs_git) {
  for (file in TD_FILES) {
    if (file !~ /\.test\.sh$/) continue
    n = td_closure(file, queue)
    runs_git = 0
    for (i = 1; i <= n; i++) {
      TD_SUITES[queue[i]] = TD_SUITES[queue[i]] " " file
      if (queue[i] in TD_GIT) runs_git = 1
    }
    if (runs_git) for (i = 1; i <= n; i++) TD_GIT_TEST[queue[i]] = 1
  }
  for (file in TD_FILES) {
    if (file in TD_SUITES || !(file in TD_HELPERS)) continue
    n = td_closure(file, queue)
    for (i = 2; i <= n; i++) TD_SHIPPED[queue[i]] = 1
  }
}

function td_has(file, name, table,   root, r, k, n, i, queue) {
  r = split(file " " (file in TD_SUITES ? TD_SUITES[file] : ""), root, " ")
  for (k = 1; k <= r; k++) {
    n = td_closure(root[k], queue)
    for (i = 1; i <= n; i++) {
      if ((queue[i], name) in table) return 1
      if ((queue[i], name) in TD_DEF) { if (k == 1) return 0; break }
    }
  }
  return 0
}

function td_ends(file, fn, guard,   n, k, stop) {
  n = split(TD_STOPS[guard], stop, " ")
  for (k = 1; k <= n; k++) {
    if (stop[k] == "exit") return 1
    if (stop[k] == "return") { if (file in TD_SHIPPED || (file !~ /\.test\.sh$/ && fn != "" && !((file, fn) in TD_LEAK))) return 1 }
    else if (stop[k] in TD_ENDERS && td_has(file, stop[k], TD_EXITS)) return 1
  }
  return 0
}

function td_resolve(   key, k, n, o, grew, p, c) {
  td_link()
  td_suites()
  for (key in TD_EXITS) { split(key, p, SUBSEP); TD_ENDERS[p[2]] = 1 }
  TD_PRINTS["mktemp"] = 1
  do {
    grew = 0
    for (key in TD_YIELD) {
      if (key in TD_TEMP) continue
      split(key, p, SUBSEP)
      n = split(TD_YIELD[key], o, " ")
      for (k = 1; k <= n; k++)
        if (o[k] in TD_PRINTS && (o[k] == "mktemp" || td_has(p[1], o[k], TD_TEMP))) {
          TD_TEMP[key] = 1; TD_PRINTS[p[2]] = 1; grew = 1; break
        }
    }
  } while (grew)
  for (k = 1; k <= TD_N; k++) {
    split(TD_CAND[k], c, "\t")
    if (!(c[1] in TD_SUITES) || !(c[3] in TD_PRINTS) || !(c[7] || c[1] in TD_GIT_TEST)) continue
    if (c[3] != "mktemp" && !td_has(c[1], c[3], TD_TEMP)) continue
    if (td_ends(c[1], c[5], c[6])) continue
    print "T\t" c[1] "\t" c[2] ": " (c[4] == "" ? "" : c[4] "=") "$(" c[3] (c[3] == "mktemp" ? " -d)" : ")")
  }
}

function sh_logical(s,   rest, path, fixture, n, i, segs) {
    n = split(s, segs, /[ \t]*(\|\||&&|;)[ \t]*/)
  sh_global(s, SH_LN, SH_DATA_ONLY, s ~ /GIT_CONFIG_([^A-Za-z0-9_]|$)/ && s ~ /unset/)
  for (i = 1; i <= n; i++) {
    fixture = is_fixture(segs[i])
    if (fixture) { print "FIXTURE\t" cur; TD_GIT[cur] = 1 }
    if (SH_DATA_ONLY) continue
    if (unset_clears(segs[i])) SH_UNSET = 1
    if (env_clears(segs[i])) SH_ENV = 1
    else if (fixture) SH_ENV_GAP = 1
  }
  if (SH_DATA_ONLY) return
  td_logical(sh_raw, SH_LN)
  if (s ~ /^[ \t]*(source|\.)[ \t]+/) {
    rest = s
    sub(/^[ \t]*(source|\.)[ \t]+/, "", rest)
    if (match(rest, /[^ \t"();|&]*\.sh/)) {
      path = substr(rest, RSTART, RLENGTH)
      g_ev("C", SH_LN, path)
      sub(/.*\//, "", path)
      if (path != "") { print "SOURCE\t" cur "\t" path; TD_SOURCES[cur] = TD_SOURCES[cur] " " path }
    }
  }
}

function sh_drain() {
  if (sh_pending != "") { SH_LN = sstart; sh_logical(sh_pending); sh_pending = ""; sh_raw = ""; sh_joined = 0 }
}

function sh_flush() {
  sh_drain()
  if (TD_OPEN != "") { TD_OPEN_N = MAXJOIN; td_logical("", TD_OPEN_LN) }
  if (cur != "" && (SH_UNSET || (SH_ENV && !SH_ENV_GAP))) print "CLEARS\t" cur
}

FILENAME != cur {
  py_drain(); flush_py(); sh_flush(); g_flush()
  cur = FILENAME
  split("", CLEARED); split("", BOUND); split("", LOOPVAR); split("", CONST)
  pending = ""; depth = 0; joined = 0
  sh_pending = ""; sh_raw = ""; sh_joined = 0
  SH_UNSET = 0; SH_ENV = 0; SH_ENV_GAP = 0
  TD_OPEN = ""; TD_OPEN_N = 0
  FN = ""; TD_BLOCK = 0; TD_HOT = 0; split("", TD_FROM)
  TD_FILES[FILENAME] = 1
  td_base = FILENAME; sub(/.*\//, "", td_base)
  TD_BY_BASE[td_base] = TD_BY_BASE[td_base] " " FILENAME
  split("", HD_DELIM); split("", HD_STRIP)
  HD_DQ = 0; HD_DEPTH = 0; HD_TICK = 0; HD_QUOTE = ""; HD_N = 0; HD_HEAD = 1; HD_ACTIVE = 0; hd_line = 0; SH_DATA_ONLY = 0
  G_LAST = ""; split("", ENVK); split("", ENVG); split("", ENVN); split("", LOOPG); split("", LOOPN)
  ispy = (FILENAME ~ /\.py$/)
  isjs = (FILENAME ~ /\.(mjs|cjs|js|ts)$/)
}
{
  line = $0; gsub(/\r/, "", line); code = line
  if (isjs) sub(/(^|[ \t])\/\/.*/, "", code)
  else sub(/#.*/, "", code)
  hd_line = 0
  if (!ispy && !isjs) hd_step(line)
}
isjs {
  if (line ~ /^[ \t]*\/\/[ \t]*fixture-isolation-scope:[ \t]*[^ \t]/) print "SCOPE\t" FILENAME
  if (pending == "" && code !~ /([[(,]|[=:(,][ \t]*\{)[ \t]*$/) { pstart = FNR; pending = code; py_drain(); next }
  pj_join(code)
  next
}
!hd_line && line ~ /^[ \t]*#[ \t]*fixture-isolation-scope:[ \t]*[^ \t]/ { print "SCOPE\t" FILENAME }

ispy {
  pj_join(code)
  next
}

hd_line {
  sh_drain()
  SH_DATA_ONLY = 1
  SH_LN = FNR
  sh_logical(code)
  SH_DATA_ONLY = 0
  next
}

{
  piece = code
  cont = is_cont(code)
  if (cont) sub(/[ \t]*\\[ \t]*$/, "", piece)
  if (sh_pending == "") { sstart = FNR; sh_raw = "" }
  sh_pending = (sh_pending == "" ? piece : sh_pending " " piece)
  if (cont) sub(/[ \t]*\\[ \t]*$/, "", line)
  sh_raw = (sh_raw == "" ? line : sh_raw " " line)
  sh_joined++
  if (!cont || sh_joined >= MAXJOIN) sh_drain()
}
END { py_drain(); flush_py(); sh_flush(); g_flush(); td_resolve() }
