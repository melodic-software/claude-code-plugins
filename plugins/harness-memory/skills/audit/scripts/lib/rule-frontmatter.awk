# GENERATED from lib/rule-frontmatter.awk by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# Screens one .claude/rules/*.md file's YAML front matter for what makes Claude Code load the
# rule unscoped, in every session (https://code.claude.com/docs/en/memory#rule-frontmatter-reference):
#
#   <line> TAB unparsable TAB <reason>   front matter that does not parse, which Claude Code ignores
#   <line> TAB ignored-key TAB <key>     globs, applyTo, alwaysApply or path with no paths key
#
# Only the first unparsable line is reported, and an unparsable file reports no key. This is a
# static screen, not a YAML parser.
BEGIN {
  block = -1; open = ""; depth = 0
  split("globs applyTo alwaysApply path", names, " ")
  for (i in names) ignored[names[i]] = 1
}
function bad(reason) { printf "%d\tunparsable\t%s\n", NR, reason; failed = 1; exit }
# Net flow-collection nesting of one line: openers minus closers.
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
    # Inside a quoted or flow value that began on an earlier line.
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
    # `- key: value` opens a mapping item; judge only its value.
    if (match(v, /^[A-Za-z0-9_.-]+:([[:space:]]+|$)/)) v = substr(v, RLENGTH + 1)
  } else if (match($0, /^[[:space:]]*[A-Za-z0-9_.-]+:([[:space:]]+|$)/)) v = substr($0, RLENGTH + 1)
  else next
  sub(/[[:space:]]+$/, "", v)
  # An anchor or tag may precede the value: `&a |`, `!!str text`.
  while (match(v, /^[&!][^[:space:]]*[[:space:]]+/)) v = substr(v, RLENGTH + 1)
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
  # Only a plain value takes a trailing comment off here: in a quoted or flow
  # value a `#` can be text.
  sub(/[[:space:]]+#.*$/, "", v)
  if (c == "*") bad("plain value starts with * (a YAML alias); quote the glob")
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
