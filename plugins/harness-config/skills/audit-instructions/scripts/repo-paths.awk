function is_absolute(p) {
  if (substr(p, 1, 1) == "/") return 1
  return is_win_absolute(p)
}

function has_dotdot_segment(p) {
  if (p ~ /(^|\/)\.\.(\/|$)/) return 1
  if (p ~ /(^|\\)\.\.(\\|$)/) return 1
  if (p ~ /\/\.\.\\/) return 1
  if (p ~ /\\\.\.\//) return 1
  return 0
}

function is_win_absolute(p,   c1) {
  c1 = substr(p, 1, 1)
  if (c1 == "\\") return 1
  if (c1 !~ /^[A-Za-z]$/) return 0
  if (substr(p, 2, 1) != ":") return 0
  return (substr(p, 3, 1) == "/" || substr(p, 3, 1) == "\\")
}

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
  if (repo_root_pwd != "" && index(p, repo_root_pwd "/") == 1)
    return substr(p, length(repo_root_pwd) + 2)
  if (repo_root != "" && index(p, repo_root "/") == 1)
    return substr(p, length(repo_root) + 2)
  if (repo_root_alt != "" && index(p, repo_root_alt "/") == 1)
    return substr(p, length(repo_root_alt) + 2)
  return ""
}
