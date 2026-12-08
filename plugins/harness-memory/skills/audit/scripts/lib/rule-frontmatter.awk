# GENERATED from lib/rule-frontmatter.awk by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# Screens one .claude/rules/*.md file's YAML front matter for what makes Claude Code load the
# rule unscoped, in every session (https://code.claude.com/docs/en/memory#rules-frontmatter-reference):
#
#   <line> TAB unparsable TAB <reason>   first line that does not parse (https://yaml.org/spec/1.2.2/)
#   <line> TAB ignored-key TAB <key>     globs, applyTo, alwaysApply or path with no paths key
BEGIN {
  block = -1; open = ""; depth = 0
  split("globs applyTo alwaysApply path", names, " ")
  for (i in names) ignored[names[i]] = 1
}
function bad(reason) { printf "%d\tunparsable\t%s\n", NR, reason; failed = 1; exit }
function nest(s,   t, o, c) {
  t = s; o = gsub(/[[{]/, "", t)
  t = s; c = gsub(/[]}]/, "", t)
  return o - c
}
NR == 1 && $0 != "---" { exit }
NR == 1 { next }
$0 == "---" { exit }
/^[[:space:]]*$/ || /^[[:space:]]*#/ { next }
{
  if (open != "") {
    if (open == "F") { depth += nest($0); if (depth <= 0) open = "" }
    else if (index($0, open) > 0) open = ""
    next
  }
  match($0, /^[[:space:]]*/); ind = RLENGTH
  if (block >= 0) {
    if (ind > block) next
    block = -1
  }
  if (substr($0, 1, ind) ~ /\t/) bad("tab in indentation")
  if (ind == 0 && match($0, /^[A-Za-z0-9_.-]+:([[:space:]]|$)/)) {
    key = substr($0, 1, index($0, ":") - 1)
    if (key == "paths") scoped = 1
    else if (key in ignored) keys[++nkeys] = NR "\t" key
  }
  v = ""
  if (match($0, /^[[:space:]]*-[[:space:]]+/)) {
    v = substr($0, RLENGTH + 1)
    if (match(v, /^[A-Za-z0-9_.-]+:([[:space:]]+|$)/)) v = substr(v, RLENGTH + 1)
  } else if (match($0, /^[[:space:]]*[A-Za-z0-9_.-]+:([[:space:]]+|$)/)) v = substr($0, RLENGTH + 1)
  else next
  sub(/[[:space:]]+$/, "", v)
  while (match(v, /^[&!][^[:space:]]*([[:space:]]+|$)/)) {
    prop = substr(v, 1, RLENGTH); sub(/[[:space:]]+$/, "", prop)
    if (substr(prop, 1, 1) == "&") anchors[substr(prop, 2)] = 1
    v = substr(v, RLENGTH + 1)
  }
  if (v == "" || v ~ /^#/) next
  c = substr(v, 1, 1)
  if (c == "|" || c == ">") { block = ind; next }
  if (c == "\"" || c == "'") {
    if (index(substr(v, 2), c) == 0) open = c
    next
  }
  if (c == "[" || c == "{") {
    depth = nest(v)
    if (depth > 0) open = "F"
    next
  }
  sub(/[[:space:]]+#.*$/, "", v)
  if (c == "*" && !(v ~ /^\*[^[:space:]]+$/ && ((substr(v, 2)) in anchors)))
    bad("plain value starts with * (an undefined YAML alias); quote the glob")
  if (c == "@" || c == "`") bad("plain value starts with a reserved indicator " c "; quote it")
  if (v ~ /: / || v ~ /:$/) bad("plain value contains a colon followed by a space or at its end; quote it")
}
END {
  if (failed || scoped) exit
  for (i = 1; i <= nkeys; i++) {
    split(keys[i], kv, "\t")
    printf "%s\tignored-key\t%s\n", kv[1], kv[2]
  }
}
