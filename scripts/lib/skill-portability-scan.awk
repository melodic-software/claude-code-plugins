function is_annotated(l) { return l ~ /portability-ok:[[:space:]]*[^[:space:]#<\-]/ }
function is_comment(l) {
  return l ~ /^[[:space:]]*#/ ||
    l ~ /^[[:space:]]*((>|[-*+]|[0-9]+[.)])[[:space:]]+)*<!--/
}
function is_ecosystem_pattern(p) {
  return index(p, "otnet") || index(p, "\\.NET") ||
    index(p, "csproj") || index(p, "sln") || index(p, "razor") ||
    index(p, "lazor") || index(p, "C#") || index(p, ".cs(") ||
    index(p, "fast-check(") || index(p, "proptest(") || index(p, "jqwik(") ||
    index(p, "Chakra(") || index(p, "Vue(") || index(p, "Svelte(") ||
    index(p, "FluentAssertions(") || index(p, "AutoFixture(") ||
    index(p, "Moq(") || index(p, "NSubstitute(") || index(p, "RSpec(") ||
    index(p, "Dapper(")
}
function is_architecture_pattern(p) { return index(p, "Clean Arch") }
function is_illustrated_placeholder(l) {
  return l ~ /<[a-z][a-z0-9-]*>/ && l ~ /(e\.g\.|for example|such as)/
}
function is_guarded(l, p) {
  if (p ~ /origin\/\(main\|master\)/) {
    return l ~ /origin\/HEAD/ || l ~ /symbolic-ref/ || l ~ /merge-base/ ||
      l ~ /baseRefName/ || l ~ /-> *origin\//
  }
  if (is_architecture_pattern(p)) {
    return is_illustrated_placeholder(l)
  }
  if (is_ecosystem_pattern(p)) {
    if (is_shell || ecosystem_scoped) return 1
    return l ~ /[$]\{user_config\./ || is_illustrated_placeholder(l)
  }
  return 0
}
FNR == NR {
  patterns[++np] = $0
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
      if (is_guarded(line, patterns[i])) continue
      printf "%d: %s -> %s\n", FNR, patterns[i], line
    }
  }
}
