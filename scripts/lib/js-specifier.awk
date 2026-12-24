function js_specifier(source,   extension) {
  if (!match(source, /(\.d)?\.[cm]?tsx?$/)) return ""
  extension = substr(source, RSTART)
  sub(/^\.d/, "", extension)
  sub(/tsx?$/, "js", extension)
  return substr(source, 1, RSTART - 1) extension
}
