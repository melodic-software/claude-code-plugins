# Shared review-findings emitter helpers (POSIX awk).
# Load ahead of a producer's .awk program: awk -f review-findings-emit.awk -f <producer>.awk
#
# Expected awk variables for root stripping (all optional; empty strings are ignored):
#   repo_root_pwd, repo_root, repo_root_alt

function yaml_implicit_typed(s,   l) {
  l = tolower(s)
  if (l ~ /^(true|false|yes|no|on|off|null|~)$/) return 1
  if (s ~ /^[+-]?[0-9]+$/) return 1
  if (s ~ /^[+-]?[0-9]*\.[0-9]+([eE][+-]?[0-9]+)?$/) return 1
  if (s ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/) return 1
  if (s ~ /^0[xXoObB][0-9a-fA-F_]+$/) return 1
  return 0
}

function yaml_scalar(s) {
  if (s ~ /^[-?:,\[\]{}#&*!|>%@`"\047]/ || s ~ /: / || s ~ / #/ || s ~ /^$/ || s ~ /[ \t]$/ || yaml_implicit_typed(s)) {
    gsub(/\\/, "\\\\", s)
    gsub(/"/, "\\\"", s)
    return "\"" s "\""
  }
  return s
}

function esc(s,   out, i, n, c, run) {
  if (index(s, "|") == 0) return s
  out = ""
  n = length(s)
  run = 0
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (c == "|" && run % 2 == 0) out = out "\\"
    out = out c
    run = (c == "\\") ? run + 1 : 0
  }
  return out
}

function is_win_absolute(p,   c1) {
  c1 = substr(p, 1, 1)
  if (c1 == "\\") return 1
  if (c1 !~ /^[A-Za-z]$/) return 0
  if (substr(p, 2, 1) != ":") return 0
  return (substr(p, 3, 1) == "/" || substr(p, 3, 1) == "\\")
}

function is_absolute(p) {
  if (substr(p, 1, 1) == "/") return 1
  return is_win_absolute(p)
}

function has_dotdot_segment(p) {
  return p ~ /(^|[\/\\])\.\.([\/\\]|$)/
}

function strip_root(p) {
  if (repo_root_pwd != "" && index(p, repo_root_pwd "/") == 1)
    return substr(p, length(repo_root_pwd) + 2)
  if (repo_root != "" && index(p, repo_root "/") == 1)
    return substr(p, length(repo_root) + 2)
  if (repo_root_alt != "" && index(p, repo_root_alt "/") == 1)
    return substr(p, length(repo_root_alt) + 2)
  return ""
}

function relativize(p,   r) {
  r = strip_root(p)
  return r != "" ? r : p
}

BEGIN {
  if (emit_helper == "esc") { printf "%s", esc(ENVIRON["V"]); exit 0 }
  if (emit_helper == "yaml_scalar") { printf "%s", yaml_scalar(ENVIRON["V"]); exit 0 }
}
