function is_annotated(l) { return l ~ /portability-ok:[[:space:]]*[^[:space:]#<\-]/ }
function is_comment(l) {
  return l ~ /^[[:space:]]*#/ ||
    l ~ /^[[:space:]]*((>|[-*+]|[0-9]+[.)])[[:space:]]+)*<!--/
}
function is_illustrated_placeholder(l) {
  return l ~ /<[a-z][a-z0-9-]*>/ && l ~ /(e\.g\.|for example|such as)/
}
function is_guarded(l, class) {
  if (class == "branch") {
    return l ~ /origin\/HEAD/ || l ~ /symbolic-ref/ || l ~ /merge-base/ ||
      l ~ /baseRefName/ || l ~ /-> *origin\//
  }
  if (class == "architecture") {
    return is_illustrated_placeholder(l)
  }
  if (class == "ecosystem") {
    if (is_shell || ecosystem_scoped) return 1
    return l ~ /[$]\{user_config\./ || is_illustrated_placeholder(l)
  }
  return 0
}
FNR == NR {
  sub(/^[[:space:]]+/, "")
  sub(/[[:space:]]+$/, "")
  if (/^# token-class:/) class = $3
  if (/^(#|$)/) next
  patterns[++np] = $0
  classes[np] = class
  next
}
{
  line = $0
  annotated_above = pending_annot
  if (is_comment(line)) {
    if (is_annotated(line)) pending_annot = 1
  } else {
    pending_annot = 0
  }
  for (i = 1; i <= np; i++) {
    if (line ~ patterns[i]) {
      if (is_annotated(line) || annotated_above) continue
      if (is_guarded(line, classes[i])) continue
      printf "%d: %s -> %s\n", FNR, patterns[i], line
    }
  }
}
