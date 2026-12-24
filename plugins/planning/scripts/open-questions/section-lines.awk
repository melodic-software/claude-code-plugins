NR <= lo || NR >= hi { next }
indented_fence($0) { next }
in_fence { next }
{ text = squash($0) }
/^#+[[:space:]]/ {
  section = tolower(text)
  sub(/^#+ /, "", section)
  next
}
section ~ ("^(" name ")$") && text != "" { print text }
