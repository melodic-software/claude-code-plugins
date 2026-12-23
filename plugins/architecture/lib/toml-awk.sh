#!/usr/bin/env bash
# shellcheck shell=bash

# shellcheck disable=SC2016 # an awk program: $0 belongs to awk, not the shell.
# shellcheck disable=SC2034 # read by the manifest readers that source this file.
_manifest_awk_common='
BEGIN { sq = "\047"; dq = "\"" }
function trim(s) { sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
function tidy(d) { gsub(/\t/, " ", d); return d }
function unread(d) { printf "unread\t%s\n", tidy(d) }
'

# The program that loads this defines elem(mode, value, item) and finish().
# shellcheck disable=SC2016 # an awk program: $0 belongs to awk, not the shell.
# shellcheck disable=SC2034 # read by the manifest readers that source this file.
_toml_awk_common="$_manifest_awk_common"'
function count(s, d) { return gsub(d, "", s) }
function cut_comment(s,    i, c, q, n) {
  q = ""; n = length(s)
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (q != "") { if (c == "\\" && q == dq) i++; else if (c == q) q = "" }
    else if (c == dq || c == sq) q = c
    else if (c == "#") return substr(s, 1, i - 1)
  }
  return s
}
function depth(s,    i, c, q, n, d) {
  q = ""; d = 0; n = length(s)
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (q != "") { if (c == "\\" && q == dq) i++; else if (c == q) q = "" }
    else if (c == dq || c == sq) q = c
    else if (c == "[" || c == "{") d++
    else if (c == "]" || c == "}") d--
  }
  return d
}
function unquote(v) {
  if (v ~ /^"[^"]*"$/ || v ~ ("^" sq "[^" sq "]*" sq "$")) return substr(v, 2, length(v) - 2)
  return ""
}
function elem_row(mode, value, item) { printf "%s\t%s\t%s\n", mode, value, tidy((mode == "member" ? "members" : mode) " " item) }
function elems(text, mode,    i, c, q, n, start, item) {
  text = trim(text)
  sub(/^\[/, "", text)
  sub(/\]$/, "", text)
  n = length(text)
  i = 1
  while (i <= n) {
    c = substr(text, i, 1)
    if (c ~ /[[:space:],]/) { i++; continue }
    if (c != dq && c != sq) { unread(trim(substr(text, i))); return }
    q = c
    start = i
    for (i++; i <= n; i++) {
      c = substr(text, i, 1)
      if (c == "\\" && q == dq) i++
      else if (c == q) break
    }
    item = substr(text, start, i - start + 1)
    elem(mode, substr(item, 2, length(item) - 2), item)
    i++
  }
}
{
  line = $0
  sub(/\r$/, "", line)
  if (inml != "") { if (count(line, inml) % 2 == 1) inml = ""; next }
  s = trim(cut_comment(line))
  if (count(s, dq dq dq) % 2 == 1) inml = dq dq dq
  else if (count(s, sq sq sq) % 2 == 1) inml = sq sq sq
  if (acc != "") {
    acc = acc " " s
    if (depth(acc) <= 0) { gsub(/[[:space:]]+/, " ", acc); finish() }
    next
  }
  if (s == "") next
}
'

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'toml-awk.sh is sourced by the manifest readers; it is not a command.\n' >&2
  exit 2
fi
