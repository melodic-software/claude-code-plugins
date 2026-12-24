function take(line) {
  if (level == "" && match(line, /(LOW|MEDIUM|HIGH|CRITICAL)/)) level = substr(line, RSTART, RLENGTH)
}
indented_fence($0) || in_fence { next }
tolower($0) ~ /^[ \t>*_-]*reviewer[*_]*:[*_ \t]*skipped/ { skipped = 1 }
/^#+[ \t]/ {
  window = 0
  if (tolower($0) ~ /blast[- ]radius/) { take($0); window = 4 }
  next
}
tolower($0) ~ /^[ \t*_-]*blast[- ]radius[ \t*_]*:/ { take($0); window = 1; next }
window > 0 && /[^ \t]/ { take($0); window-- }
END { printf "%s %d\n", (level == "" ? "none" : level), skipped }
