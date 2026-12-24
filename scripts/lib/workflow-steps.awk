function trim(s) { sub(/^[[:blank:]]+/, "", s); sub(/[[:blank:]]+$/, "", s); return s }
function indent_of(s,   t) { t = s; sub(/[^[:blank:]].*$/, "", t); return length(t) }
function key_indent(s,   i) { i = indent_of(s); if (substr(s, i + 1, 2) == "- ") { return i + 2 } return i }
function uncommented(s,   l) {
  l = trim(s)
  if (substr(l, 1, 1) == "#") { return "" }
  sub(/[[:blank:]]+#.*$/, "", l)
  return l
}

function scan_scalar(   l, id, rest) {
  l = trim($0)
  if (l !~ /steps\.[A-Za-z_][A-Za-z0-9_-]*\.outcome/) { return }
  if (l ~ /^[A-Za-z0-9_-]+=[$][{][{] .*steps\.[A-Za-z_][A-Za-z0-9_-]*\.outcome [}][}]$/) {
    match(l, /steps\.[A-Za-z_][A-Za-z0-9_-]*\.outcome [}][}]$/)
    id = substr(l, RSTART + 6, RLENGTH - 6 - 11)
    rest = substr(l, 1, RSTART - 1)
    if (rest ~ /steps\./) {
      print "ERR feed row in job " job " reads more than one step: " l
      return
    }
    print "FEED " job " " id
    return
  }
  print "ERR step outcome read in job " job " in a shape this gate does not model: " l
}

BEGIN { scalar_key = -1; scalar_body = -1 }

function in_scalar() {
  if (scalar_key < 0) { return 0 }
  if ($0 ~ /^[[:blank:]]*$/) { return 1 }
  if (indent_of($0) > scalar_key && (scalar_body < 0 || indent_of($0) >= scalar_body)) {
    if (scalar_body < 0) { scalar_body = indent_of($0) }
    scan_scalar()
    return 1
  }
  scalar_key = -1; scalar_body = -1
  return 0
}
function open_scalar() {
  if (uncommented($0) ~ /:[[:blank:]]*[|>][-+0-9]*$/) { scalar_key = key_indent($0) }
}

function has_key(prefix) {
  if (index($0, prefix) != 1) { return 0 }
  value = uncommented(substr($0, length(prefix) + 1))
  return 1
}
function step_facts(pad,   l) {
  if (has_key(pad "- name:")) { print "STEPNAME " job " " step " " value }
  if (has_key(pad "  id:")) { print "STEPID " job " " step " " value }
  if (has_key(pad "  continue-on-error:")) {
    if (value == "true") { print "COE " job " " step }
    else if (value != "false") {
      print "ERR continue-on-error in job " job " step " step " is not a literal true/false: " value
    }
  }
  open_scalar()
  if ($0 ~ /^[[:blank:]]+HYGIENE_OUTCOME_[A-Za-z0-9_]+:[[:blank:]]*\$\{\{.*steps\.[A-Za-z_][A-Za-z0-9_-]*\.outcome/) {
    l = trim($0)
    match(l, /steps\.[A-Za-z_][A-Za-z0-9_-]*\.outcome/)
    print "FEED " job " " substr(l, RSTART + 6, RLENGTH - 6 - 8)
  }
}
