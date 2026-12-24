indented_fence($0) { next }
in_fence { next }
/^#+[[:space:]]/ && tolower($0) ~ pattern {
  heading = $0
  sub(/\r$/, "", heading)
  print NR "\t" heading
}
END { if (in_fence) { exit 4 } }
