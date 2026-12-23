#!/usr/bin/env bash
# Exit: 0 complete, 1 incomplete or malformed, 2 usage.
set -uo pipefail

usage() {
  cat <<'EOF'
collect-categories.sh — grade an audit-notes category ledger.

Usage:
  collect-categories.sh --notes <audit-notes.md>

Exit: 0 every required section is none, unresolved, not-applicable, or
findings with the required fields; 1 a section or field is missing or
malformed; 2 usage.
EOF
}

NOTES=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --notes)
      if [[ $# -lt 2 ]]; then
        echo "ERROR: --notes needs a file" >&2
        exit 2
      fi
      NOTES="$2"
      shift 2
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ -z "$NOTES" ]]; then
  echo "ERROR: --notes is required" >&2
  usage >&2
  exit 2
fi
if [[ ! -f "$NOTES" ]]; then
  echo "ERROR: notes file not found: $NOTES" >&2
  exit 2
fi

DIR="$(cd "$(dirname "$NOTES")" && pwd -P)"
CYGPATH_OK=0
if command -v cygpath >/dev/null 2>&1 &&
  converted="$(cygpath -u -- "$DIR" 2>/dev/null)" && [[ -n "$converted" ]] &&
  resolved="$(realpath -m -- "$converted" 2>/dev/null)" && [[ -n "$resolved" ]]; then
  DIR="$resolved"
  CYGPATH_OK=1
fi

awk -v dir="$DIR" -v cygpath_ok="$CYGPATH_OK" '
function trim(s) {
  sub(/\r$/, "", s)
  gsub(/^[[:space:]]+|[[:space:]]+$/, "", s)
  return s
}
function problem(msg) {
  print "problem: " msg
  bad = 1
}
function finding_problem(slug, extra) {
  problem(slug " section=" section " title=" title extra)
}
function check_source(label, val,    i, j, url, rest, path, span, r, n, line, found, cmd, esc) {
  if (val !~ /^[^ ]+ saved=[^ ]+ span=./) {
    finding_problem("research-" label "-shape")
    return 0
  }
  i = index(val, " saved=")
  url = substr(val, 1, i - 1)
  rest = substr(val, i + 7)
  j = index(rest, " span=")
  path = substr(rest, 1, j - 1)
  span = substr(rest, j + 6)
  if (span ~ /^".*"$/) span = substr(span, 2, length(span) - 2)
  if (span == "") {
    finding_problem("research-" label "-empty-span")
    return 0
  }
  esc = path
  gsub(/\047/, "\047\\\047\047", esc)
  if (cygpath_ok == 1) {
    cmd = "cygpath -u -- \047" esc "\047"
    esc = ""
    if ((cmd | getline esc) > 0 && esc != "") gsub(/\047/, "\047\\\047\047", esc)
    close(cmd)
    if (esc == "") {
      finding_problem("research-" label "-path-outside-packet")
      return 0
    }
  }
  cmd = "realpath -m -- \047" esc "\047"
  path = ""
  if ((cmd | getline path) <= 0 || path == "") {
    close(cmd)
    finding_problem("research-" label "-path-outside-packet")
    return 0
  }
  close(cmd)
  if (dir == "" || index(path, dir "/") != 1) {
    finding_problem("research-" label "-path-outside-packet")
    return 0
  }
  n = 0
  found = 0
  while ((r = (getline line < path)) > 0) {
    n++
    sub(/\r$/, "", line)
    if (index(line, span)) { found = 1; break }
  }
  close(path)
  if (r < 0) finding_problem("research-" label "-file-missing", " saved=" path)
  else if (n == 0) finding_problem("research-" label "-file-empty", " saved=" path)
  else if (!found) finding_problem("research-" label "-span-not-in-file", " saved=" path)
  else {
    sub(/[#?].*$/, "", url)
    sub(/\/+$/, "", url)
    return tolower(url)
  }
  return 0
}
function close_finding(    k, u, ok, research, verdict) {
  if (!finding_open) return
  research = field["research"]
  verdict = field["verdict"]
  if (field["evidence"] == "" && section != "Emitted findings")
    finding_problem("finding-missing-evidence")
  if ("remediation" in field || section == "Errors" || section == "Improvements" || section == "Quality of life") {
    if (research == "") finding_problem("finding-without-research")
    else if (research == "open-question") { }
    else if (research == "tier-0" || research == "tier-1") {
      delete seen_url
      if (field["primary"] == "") finding_problem("research-missing-primary")
      else if ((u = check_source("primary", field["primary"])) != 0) seen_url[u] = 1
      ok = 0
      for (k = 1; k <= ncorr; k++) {
        if ((u = check_source("corroborator", corr[k])) == 0) continue
        if (u in seen_url)
          finding_problem("research-corroborator-duplicate-url")
        else {
          seen_url[u] = 1
          ok++
        }
      }
      if (ok < 2) finding_problem("research-corroborators", " distinct-checked=" ok)
    } else finding_problem("research-bad-value", " value=" research)
  }
  if (section == "Standards alignment") {
    if (field["convention"] == "" || field["component"] == "")
      finding_problem("standards-finding-uncited")
  }
  if (section == "Emitted findings") {
    if (field["plugin-said"] == "") problem("emitted-missing-plugin-said title=" title)
    if (verdict != "confirmed" && verdict != "false" && verdict != "unvalidated")
      problem("emitted-bad-verdict title=" title " value=" verdict)
    if ((verdict == "false" || verdict == "confirmed") && field["basis"] == "")
      problem("emitted-" verdict "-without-basis title=" title)
  }
  finding_open = 0
}
function close_section() {
  if (section == "") return
  close_finding()
  if (marker != "" && items > 0) problem("section-mixed section=" section)
  else if (marker == "" && items == 0) problem("section-empty section=" section)
  seen[section] = 1
}
function reset_finding() {
  finding_open = 1
  items++
  delete field
  ncorr = 0
}
BEGIN {
  nreq = split("Errors|Improvements|Quality of life|Standards alignment|Emitted findings", req, "|")
  for (i = 1; i <= nreq; i++) graded[req[i]] = 1
}
{
  line = trim($0)
  if (line ~ /^## /) {
    close_section()
    marker = ""
    items = 0
    name = substr(line, 4)
    section = ""
    if (name == "Blindspots" || name == "Doc-worthy gotchas" || name == "Unverified claims") next
    if (!(name in graded)) problem("unknown-section name=" name)
    else {
      if (name in seen) problem("duplicate-section name=" name)
      section = name
    }
    next
  }
  if (section == "" || line == "") next
  if (line ~ /^### /) {
    if (marker != "") problem("section-mixed section=" section)
    close_finding()
    title = substr(line, 5)
    reset_finding()
    next
  }
  if (!finding_open && marker == "" && items == 0 &&
      (line == "none" || line == "unresolved" || line == "not-applicable")) {
    if ((line == "unresolved" && section != "Standards alignment") ||
        (line == "not-applicable" && section != "Emitted findings"))
      problem("marker-not-allowed section=" section " marker=" line)
    marker = line
    next
  }
  if (!finding_open) next
  split(line, kv, ":")
  key = kv[1]
  val = trim(substr(line, length(key) + 2))
  field[key] = val
  if (key == "corroborator") corr[++ncorr] = val
  else if (key == "remediation" && val == "") finding_problem("remediation-empty")
}
END {
  close_section()
  for (i = 1; i <= nreq; i++) if (!(req[i] in seen)) problem("missing-section name=" req[i])
  print (bad ? "status: incomplete" : "status: complete")
  exit bad
}
' "$NOTES"
