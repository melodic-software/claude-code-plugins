function close_block() {
  if (steps >= 3 && !sig) bad = bad (bad ? "," : "") start "-" last
  steps = 0; sig = 0; had_blank = 0
}
fence_line() { next }
fence { next }
{
  lower = tolower($0)
  if ($0 ~ /^[[:space:]]*[0-9]+[.)][[:space:]]/) {
    n = $0
    sub(/^[[:space:]]*/, "", n)
    sub(/[.)].*$/, "", n)
    n = n + 0
    if (steps > 0 && had_blank && n <= last_n) close_block()
    if (steps == 0) start = NR
    steps++; last = NR; last_n = n; had_blank = 0
    if (lower ~ sigre) sig = 1
  } else if ($0 ~ /^[[:space:]]*$/) {
    had_blank = 1
  } else if (steps > 0 && $0 ~ /^[[:space:]]+[^[:space:]]/) {
    last = NR; had_blank = 0
    if (lower ~ sigre) sig = 1
  } else {
    close_block()
  }
}
END { close_block(); print bad }
