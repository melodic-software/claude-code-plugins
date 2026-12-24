function win_long(p,   out, cmd) {
  if (p in wincache) return wincache[p]
  out = ""
  if (cygpath_bin != "") {
    printf "%s\n", p > cygpath_io
    close(cygpath_io)
    cmd = cygpath_bin " -l -m -f " "\047" cygpath_io "\047" " 2>/dev/null"
    if ((cmd | getline out) <= 0) out = ""
    close(cmd)
  }
  if (out == "") { out = p; gsub(/\\/, "/", out) }
  wincache[p] = out
  return out
}

function relativize_in_repo(p) {
  if (is_win_absolute(p)) p = win_long(p)
  if (!is_absolute(p)) {
    sub(/^\.\//, "", p)
    sub(/^\.\\/, "", p)
    p = caller_pwd "/" p
  }
  gsub(/\/\.\//, "/", p)
  if (has_dotdot_segment(p)) return ""
  return strip_root(p)
}
