NR <= lo || NR >= hi { next }
indented_fence($0) { next }
in_fence { next }
/^#+[[:space:]]/ {
  text = tolower($0)
  sub(/^#+/, "", text)
  print squash(text)
}
