#!/usr/bin/env bash
# shellcheck shell=bash

# shellcheck source=toml-awk.sh
source "$(dirname "${BASH_SOURCE[0]}")/toml-awk.sh"

# shellcheck disable=SC2016 # an awk program: $0 belongs to awk, not the shell.
_py_awk_common='
function norm(n) { n = tolower(n); gsub(/[-_.]+/, "-", n); return n }
function pkg(n, d) { printf "pkg\t%s\t%s\n", norm(n), tidy(d) }
function path(p, d, n) { printf "path\t%s\t%s\t%s\n", p, tidy(d), norm(n) }
function pep508(s, decl,    t, name, rest, u) {
  t = s
  sub(/[[:space:]]*;.*$/, "", t)
  t = trim(t)
  if (!match(t, /^[A-Za-z0-9]([A-Za-z0-9._-]*[A-Za-z0-9])?/)) { unread(decl); return }
  name = substr(t, 1, RLENGTH)
  rest = substr(t, RLENGTH + 1)
  sub(/^[[:space:]]*\[[^]]*\]/, "", rest)
  rest = trim(rest)
  if (rest ~ /^@/) {
    u = trim(substr(rest, 2))
    if (u ~ /^file:/) { sub(/^file:/, "", u); path(u, decl, name) }
    else pkg(name, decl)
  } else if (rest == "" || rest ~ /^([<>=!~(]|===)/) pkg(name, decl)
  else unread(decl)
}
'

# shellcheck disable=SC2016 # an awk program: $0 belongs to awk, not the shell.
_py_toml_awk="$_toml_awk_common$_py_awk_common"'
function elem(mode, value, item) {
  if (mode == "deps") pep508(value, item)
  else elem_row(mode, value, item)
}
function finish() {
  if (acc_kind == "dyn") {
    if (index(acc, dq "dependencies" dq) || index(acc, sq "dependencies" sq)) unread("dynamic = " acc)
  } else if (acc_kind == "tbl") unread(acc)
  else elems(acc, acc_kind)
  acc = ""
}
function start_array(kind, k, v, s) {
  if (v !~ /^\[/) { if (kind != "dyn") unread(s); return }
  acc_kind = kind
  acc_key = k
  acc = v
  if (depth(acc) <= 0) finish()
}
function named_table(k, v, s, mode,    p) {
  if (mode == "poetry" && k == "python") return
  if (depth(v) > 0) { acc_kind = "tbl"; acc_key = k; acc = s; return }
  if (v ~ /^\{/) {
    if (match(v, "[{,][[:space:]]*path[[:space:]]*=[[:space:]]*(\"[^\"]*\"|" sq "[^" sq "]*" sq ")")) {
      p = substr(v, RSTART, RLENGTH)
      sub(/^[^=]*=[[:space:]]*/, "", p)
      path(substr(p, 2, length(p) - 2), s, k)
    } else if (mode == "uv") {
      if (match(v, "[{,][[:space:]]*workspace[[:space:]]*=")) unread(s)
    } else pkg(k, s)
    return
  }
  if (mode == "uv") { if (v ~ /^\[/) unread(s); return }
  if (unquote(v) != "") pkg(k, s)
  else unread(s)
}
{
  if (s ~ /^\[\[/) { sec = "[[]]"; next }
  if (s ~ /^\[/) {
    sec = s
    sub(/^\[[[:space:]]*/, "", sec)
    sub(/[[:space:]]*\].*$/, "", sec)
    gsub(/[[:space:]"]/, "", sec)
    gsub(sq, "", sec)
    if (sec ~ /^tool\.poetry(\.group\.[^.]+)?\.dependencies\.[^.]+$/) unread("[" sec "]")
    next
  }
  if (!match(s, /^("[^"]*"|[A-Za-z0-9_.-]+)[[:space:]]*=/)) next
  k = trim(substr(s, 1, RLENGTH - 1))
  v = trim(substr(s, RLENGTH + 1))
  gsub(/^"|"$/, "", k)
  if (sec == "project") {
    if (k == "name" && unquote(v) != "") print "name\t" unquote(v)
    else if (k == "dependencies") start_array("deps", k, v, s)
    else if (k == "dynamic") start_array("dyn", k, v, s)
    else if (k == "optional-dependencies") unread(s)
  } else if (sec == "tool.poetry") {
    if (k == "name" && unquote(v) != "") print "name\t" unquote(v)
  } else if (sec == "project.optional-dependencies" || sec == "dependency-groups") start_array("deps", k, v, s)
  else if (sec == "tool.uv.workspace" && (k == "members" || k == "exclude")) start_array(k == "members" ? "member" : "exclude", k, v, s)
  else if (sec ~ /^tool\.poetry(\.group\.[^.]+)?\.dependencies$/) named_table(k, v, s, "poetry")
  else if (sec == "tool.uv.sources") named_table(k, v, s, "uv")
}
END { if (acc != "") unread("<unterminated array: " acc_key ">") }
'

# shellcheck disable=SC2016 # an awk program: $0 belongs to awk, not the shell.
_py_req_awk="$_manifest_awk_common$_py_awk_common"'
function pathlike(t) { return t ~ /^(\.\.?(\/|$)|\/)/ }
function local_path(t, decl) {
  sub(/#.*$/, "", t)
  sub(/\[[^]]*\]$/, "", t)
  path(trim(t), decl, "")
}
{
  line = $0
  sub(/\r$/, "", line)
  while (line ~ /\\$/) {
    sub(/\\$/, "", line)
    if ((getline more) > 0) { sub(/\r$/, "", more); line = line more } else break
  }
  sub(/(^|[[:space:]])#.*$/, "", line)
  gsub(/[[:space:]]+--hash=[^[:space:]]+/, "", line)
  line = trim(line)
  if (line == "") next
  if (match(line, /^(-r|--requirement)[[:space:]=]*/)) {
    t = substr(line, RLENGTH + 1)
    if (t == "") unread(line)
    else printf "include\t%s\t%s\n", t, tidy(line)
  } else if (match(line, /^(-e|--editable)[[:space:]=]*/)) {
    t = substr(line, RLENGTH + 1)
    if (t ~ /:\/\//) {
      if (match(t, /#egg=[A-Za-z0-9._-]+/)) pkg(substr(t, RSTART + 5, RLENGTH - 5), line)
      else unread(line)
    } else {
      sub(/^file:/, "", t)
      if (pathlike(t)) local_path(t, line)
      else unread(line)
    }
  } else if (line ~ /^-(i|f|c)([[:space:]=]|$)|^--(index-url|extra-index-url|find-links|trusted-host|no-index|pre|prefer-binary|no-binary|only-binary|require-hashes|use-feature|constraint)([[:space:]=]|$)/) next
  else if (line ~ /^-/) unread(line)
  else if (pathlike(line)) local_path(line, line)
  else pep508(line, line)
}
'

py_project_records() {
  [[ -r "$1" ]] || return 0
  awk "$_py_toml_awk" "$1"
}

py_requirements_records() {
  [[ -r "$1" ]] || return 0
  awk "$_py_req_awk" "$1"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'python-references.sh is sourced by collectors; it is not a command.\n' >&2
  exit 2
fi
