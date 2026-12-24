function stamp_init() {
  ISO_RE = "[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]"
  ISO_EDGE = "[^0-9a-z_]"
  SLASH_RE = "[0-9]+/[0-9]+/[0-9]+"
  SLASH_EDGE = "[^0-9a-z_/]"
  MONTH_RE = "(january|february|march|april|june|july|august|september|october|november|december)"
  ABBR_RE = "(jan|feb|mar|apr|jun|jul|aug|sep|oct|nov|dec)[^a-z]"
  WORD_EDGE = "[^a-z]"
}

function bmatch(s, re, edge) {
  if (!match(s, "(^|" edge ")" re)) return 0
  if (substr(s, RSTART, 1) ~ ("^" edge "$")) { RSTART++; RLENGTH-- }
  return 1
}

function may_form(w, worig,   ds, dl, cs, cl) {
  ds = 0; dl = 0
  if (match(w, /(^|[^a-z])may[^a-z]*[0-9]|[0-9][^a-z]*may/)) {
    ds = RSTART; dl = RLENGTH
    if (substr(w, ds, 1) !~ /[a-z0-9]/) { ds++; dl-- }
  }
  cs = 0; cl = 0
  if (match(worig, /May([^a-z]|$)/)) { cs = RSTART; cl = RLENGTH }
  if (ds > 0 && (cs == 0 || ds <= cs)) { RSTART = ds; RLENGTH = dl; return 1 }
  if (cs > 0) { RSTART = cs; RLENGTH = cl; return 1 }
  RSTART = 0; RLENGTH = -1
  return 0
}

function year_form(w,   off, s, pre, post) {
  off = 0
  while (match(substr(w, off + 1), /(19|20)[0-9][0-9]/)) {
    s = off + RSTART
    if (substr(w, 1, s - 1) ~ /[0-9]/) break
    pre = (s > 1) ? substr(w, s - 1, 1) : ""
    post = substr(w, s + 4, 1)
    if (pre !~ /[0-9a-z_]/ && post !~ /[0-9a-z_]/) {
      if (max_year != "" && substr(w, s, 4) + 0 > max_year) break
      RSTART = s; RLENGTH = 4
      if (substr(w, s + 4, 3) ~ /^-[0-9][0-9]/ && substr(w, s + 7, 1) !~ /[0-9]/) RLENGTH = 7
      return 1
    }
    off = s
  }
  RSTART = 0; RLENGTH = -1
  return 0
}

function next_keyword(low, off,   pos, kw, s) {
  while (1) {
    if (!match(substr(low, off + 1), \
      /(^|[^a-z-])(verified|re-verified|docs-verified|last-verified|checked|confirmed|probed|measured|read|as[ -]of|current as of)([^a-z]|$)/))
      return 0
    pos = off + RSTART + RLENGTH - 1
    kw = substr(low, off + RSTART, RLENGTH)
    s = off + RSTART
    if (kw ~ /_read|read_/ &&
        ((substr(kw, 1, 1) == "_" && s > 1 && substr(low, s - 1, 1) ~ /[a-z0-9]/) ||
         (substr(kw, length(kw), 1) == "_" && substr(low, pos + 1, 1) ~ /[a-z0-9]/))) {
      off = pos
      continue
    }
    kwlen = (kw ~ /read/) ? 30 : 60
    return pos
  }
}

function keyword_window(line,   low, pos, wlen) {
  low = tolower(line)
  pos = 0
  while ((pos = next_keyword(low, pos)) > 0) {
    wlen = kwlen
    win = substr(low, pos, wlen + 9)
    win_orig = substr(line, pos, wlen + 9)
    if (win !~ /[0-9]|jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec/) continue
    if ((bmatch(win, ISO_RE, ISO_EDGE) && RSTART <= wlen) ||
        (bmatch(win, SLASH_RE, SLASH_EDGE) && RSTART <= wlen) ||
        (bmatch(win, MONTH_RE, WORD_EDGE) && RSTART <= wlen) ||
        (may_form(win, win_orig) && RSTART <= wlen) ||
        (bmatch(win, ABBR_RE, WORD_EDGE) && RSTART <= wlen) ||
        (year_form(win) && RSTART <= wlen))
      return substr(win, 1, RSTART + RLENGTH - 1)
  }
  return ""
}
