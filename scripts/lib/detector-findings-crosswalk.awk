/^\| Rank \| Tier \| Confidence/ {
  printf "RESTATED: %s:%d reproduces the findings-file table header, which findings-file-shape.md owns.\n", doc, NR > "/dev/stderr"
  errors++
}

$0 == want_header {
  if (seen_header) {
    printf "DUPLICATE: %s:%d carries a second crosswalk header; the table must be unique.\n", doc, NR > "/dev/stderr"
    errors++
  }
  seen_header = 1
  in_table = 1
  expect_separator = 1
  next
}

in_table && expect_separator {
  expect_separator = 0
  if ($0 !~ /^\|[ :|-]+\|$/) {
    printf "MALFORMED: %s:%d should be the crosswalk separator row.\n", doc, NR > "/dev/stderr"
    errors++
  }
  next
}

in_table {
  if ($0 !~ /^\|/) { in_table = 0; next }

  rows++

  line = $0
  gsub(/\\[|]/, "\001", line)

  n = split(line, cell, "|")

  if (n != 7) {
    printf "MALFORMED: %s:%d splits into %d fields, not 7 -- an unescaped pipe shifts the cells. Write a literal pipe as \\|.\n", doc, NR, n > "/dev/stderr"
    errors++
    next
  }

  for (i = 2; i <= 6; i++) {
    gsub(/\001/, "\\|", cell[i])
    trimmed[i] = cell[i]
    gsub(/^[ \t]+|[ \t]+$/, "", trimmed[i])
  }

  if (trimmed[4] == "") {
    printf "UNARGUED: %s:%d rule %s states a disposition with an EMPTY test cell.\n", doc, NR, trimmed[2] > "/dev/stderr"
    errors++
  } else if (trimmed[4] !~ /[A-Za-z]/) {
    printf "UNARGUED: %s:%d rule %s has a test cell with no prose in it.\n", doc, NR, trimmed[2] > "/dev/stderr"
    errors++
  }

  if (trimmed[2] !~ /^[a-z0-9-]+\/[a-z0-9-]+\/rule-[a-z0-9-]+$/) {
    printf "UNQUALIFIED: %s:%d rule id \"%s\" is not <plugin>/<skill>/rule-<slug>.\n", doc, NR, trimmed[2] > "/dev/stderr"
    errors++
  }

  if (seen_id[trimmed[2]]++) {
    printf "DUPLICATE: %s:%d rule id \"%s\" already has a row.\n", doc, NR, trimmed[2] > "/dev/stderr"
    errors++
  }

  for (i = 3; i <= 6; i++) {
    if (trimmed[i] == "") {
      printf "INCOMPLETE: %s:%d rule %s leaves column %d empty.\n", doc, NR, trimmed[2], i - 1 > "/dev/stderr"
      errors++
    }
  }

  if (mode == "discover") {
    printf "%-52s %s\n", trimmed[2], trimmed[5]
  }
}

END {
  if (!seen_header) {
    printf "MISSING: %s has no crosswalk table header.\n", doc > "/dev/stderr"
    errors++
  } else if (rows == 0) {
    printf "EMPTY: %s carries a crosswalk header with no rule rows.\n", doc > "/dev/stderr"
    errors++
  }
  if (errors > 0) { exit 1 }
  if (mode == "--check") {
    printf "Crosswalk OK: %d rule row(s), every disposition argued from a stated test.\n", rows
  }
}
