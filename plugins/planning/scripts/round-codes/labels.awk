function names_label(rest, name) {
  return index(rest, name ":") == 1 || index(rest, name "**:") == 1 || index(rest, name "__:") == 1
}

function has_label(line, name) {
  sub(/^[^ -~]*[ \t]*(\*\*|__)?/, "", line)
  return names_label(line, name)
}

function has_item_label(line, name) {
  sub(/^([^ -~]*[ \t]*|[ \t]*[-*+][ \t]+)(\*\*|__)?/, "", line)
  return names_label(line, name)
}

function after_label(line) {
  sub(/^[^:]*:/, "", line)
  return line
}

function is_answer(line) {
  return line ~ /^[^ -~]*[ \t]*(\*\*|__)?(My recommendation|Withheld|Discovery|Strong answer|No recommendation)(\*\*|__)?:/
}

function header_ok(line) {
  return line ~ /^[^ -~]*[ \t]*(\*\*|__)?(Scope check|Open|Next round( \([^)]*\))?|Later|Term)(\*\*|__)?:/
}

function label_shaped(line) {
  return line ~ /^[^ -~]*[ \t]*(\*\*|__)?[A-Z][A-Za-z]*( [a-z]+)?( [a-z]+)?( [a-z]+)?( \([^)]*\))?(\*\*|__)?:([ \t]|$)/
}

function question_id(line,    c, rest) {
  if (line ~ /^([ \t]*>)*[ \t]*([-*+]|[0-9]+[.)])[ \t]/) return ""
  if (!match(line, /^[^A-Za-z0-9]*Q[0-9]+/)) return ""
  c = substr(line, RSTART, RLENGTH)
  rest = substr(line, RSTART + RLENGTH)
  if (rest !~ /^[.):]/ && rest !~ /^ \([^()]*\):/) return ""
  if (rest ~ /^\./ && substr(rest, 2, 1) ~ /[A-Za-z0-9]/) return ""
  sub(/^[^A-Za-z0-9]*/, "", c)
  return c
}
