/\.py$/ {
  b = $0; sub(/.*\//, "", b)
  if (b ~ /^test_/) next
  path = $0
  ln = 0; in_doc = 0; expect = 1; in_hdr = 0; doc_start = 0; delim = ""
  while ((getline line < path) > 0) {
    ln++
    sub(/\r$/, "", line)
    if (in_doc) {
      if (index(line, delim) > 0) {
        print path "\t" doc_start "\t" ln
        in_doc = 0; expect = 0
      }
      continue
    }
    if (line ~ /^[ \t]*$/ || line ~ /^[ \t]*#/) continue
    if (expect && line ~ /^[ \t]*[rRuU]?[rRuU]?("""|''')/) {
      s = line
      sub(/^[ \t]*[rRuU]?[rRuU]?/, "", s)
      delim = substr(s, 1, 3)
      rest = substr(s, 4)
      if (index(rest, delim) > 0) {
        print path "\t" ln "\t" ln
        expect = 0
      } else {
        in_doc = 1; doc_start = ln
      }
      continue
    }
    expect = 0
    if (line ~ /^[ \t]*(async[ \t]+)?(def|class)[ \t]/) in_hdr = 1
    if (in_hdr) {
      sub(/#.*/, "", line)
      if (line ~ /:[ \t]*$/) { expect = 1; in_hdr = 0 }
    }
  }
  close(path)
}
