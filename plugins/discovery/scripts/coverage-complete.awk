BEGIN {
  required[1] = "#"; required[2] = "corpus item"
  required[3] = "depth criterion"; required[4] = "done"
}

function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }

function cells(line, out,   n, i, raw, c, cell_text) {
  gsub(/\\\|/, SUBSEP, line)
  n = split(line, raw, "|")
  c = 0
  for (i = 1; i <= n; i++) {
    cell_text = trim(raw[i])
    if (cell_text == "" && (i == 1 || i == n)) continue
    gsub(SUBSEP, "|", cell_text)
    out[++c] = cell_text
  }
  return c
}

function is_separator(line) {
  gsub(/[ \t|:-]/, "", line)
  return line == ""
}

/^[ \t]*\|/ {
  line = $0
  if (is_separator(line)) next

  ncell = cells(line, cell)
  if (ncell == 0) next

  if (!header_seen) {
    for (i = 1; i <= ncell; i++) {
      header_name[i] = cell[i]
      h = tolower(cell[i])
      seen_head[h]++
      if (h == "done") { done_col = i }
    }
    for (r = 1; r <= 4; r++) {
      if (seen_head[required[r]] != 1) {
        done_col = 0
        delete seen_head
        next
      }
    }
    header_cols = ncell
    header_seen = 1
    next
  }

  if (ncell != header_cols) {
    printf "error: row %d has %d column(s), header has %d: %s\n", rows + 1, ncell, header_cols, line > "/dev/stderr"
    fatal = 1
    exit 2
  }

  rows++

  for (i = 1; i <= header_cols; i++) {
    if (i == done_col) continue
    if (cell[i] == "") {
      printf "error: row %d has an empty %s cell — a marked row must say what covering it meant: %s\n", rows, header_name[i], line > "/dev/stderr"
      fatal = 1
      exit 2
    }
  }

  box = cell[done_col]
  if (box ~ /^\[[xX]\][ \t]*$/) {
    next
  } else if (box ~ /^\[[ \t]*\][ \t]*$/) {
    unmarked++
    item = (done_col != 2) ? cell[2] : cell[1]
    printf "unmarked: row %d — %s\n", rows, item > "/dev/stderr"
  } else {
    printf "error: row %d has an ungradeable Done cell: %s\n", rows, (box == "" ? "<empty>" : box) > "/dev/stderr"
    fatal = 1
    exit 2
  }
}

END {
  if (fatal) exit 2
  if (!header_seen) {
    print "error: no coverage table with a Done column found" > "/dev/stderr"
    exit 2
  }
  if (rows == 0) {
    print "error: coverage table has a header but no rows" > "/dev/stderr"
    exit 2
  }
  printf "rows=%d unmarked=%d status=%s\n", rows, unmarked, (unmarked ? "incomplete" : "complete")
  exit (unmarked ? 1 : 0)
}
