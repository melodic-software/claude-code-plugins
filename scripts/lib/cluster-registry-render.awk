function append_sec(   line) {
  while ((getline line < sec) > 0) print line
  close(sec)
}
BEGIN {
  begin_count = 0
  end_count = 0
  order_bad = 0
  aborted = 0
  while ((getline line < ARGV[1]) > 0) {
    sub(/\r$/, "", line)
    if (line == begin) {
      begin_count++
    } else if (line == end) {
      end_count++
      if (begin_count < end_count) order_bad = 1
    }
  }
  close(ARGV[1])
  if (begin_count != end_count || begin_count > 1 || order_bad) {
    aborted = 1
    printf "error: incomplete or malformed generated markers in %s\n", ARGV[1] > "/dev/stderr"
    exit 2
  }
  marked = (begin_count == 1)
  in_gen = 0
  dropping = 0
  comment_buf = ""
  out_count = 0
}
{
  sub(/\r$/, "")
  if (marked) {
    if ($0 == begin) {
      append_sec()
      in_gen = 1
      next
    }
    if (in_gen) {
      if ($0 == end) in_gen = 0
      next
    }
    print $0
    next
  }
  if ($0 ~ /^[[:space:]]*#/) {
    dropping = 0
    comment_buf = comment_buf $0 "\n"
    next
  }
  if ($0 ~ /^[[:space:]]*$/) {
    dropping = 0
    if (comment_buf != "") {
      out_lines[++out_count] = comment_buf
      comment_buf = ""
    } else if (out_count > 0 && out_lines[out_count] != "") {
      out_lines[++out_count] = ""
    }
    next
  }
  if (dropping) next
  if (comment_buf ~ /Dedicated check:[[:space:]]*scripts\/sync-shared-copies\.sh/) {
    comment_buf = ""
    dropping = 1
    next
  }
  if (comment_buf != "") {
    out_lines[++out_count] = comment_buf
    comment_buf = ""
  }
  out_lines[++out_count] = $0
}
END {
  if (aborted) exit 2
  if (marked) exit 0
  if (comment_buf != "" && comment_buf !~ /Dedicated check:[[:space:]]*scripts\/sync-shared-copies\.sh/) {
    out_lines[++out_count] = comment_buf
  }
  while (out_count > 0 && out_lines[out_count] == "") out_count--
  for (i = 1; i <= out_count; i++) {
    line = out_lines[i]
    sub(/\n$/, "", line)
    print line
  }
  if (out_count > 0) print ""
  append_sec()
}
