function closes(i,   d) {
  for (; i <= n; i++) {
    if (substr(g, i, 1) == "{") d++
    else if (substr(g, i, 1) == "}" && --d == 0) return 1
  }
  return 0
}
BEGIN {
  out = "^"
  n = length(g)
  i = 1
  while (i <= n) {
    if (substr(g, i, 3) == "**/") {
      out = out "(.*/)?"
      i += 3
    } else if (substr(g, i, 2) == "**") {
      out = out ".*"
      i += 2
    } else {
      c = substr(g, i, 1)
      if (c == "*") out = out "[^/]*"
      else if (c == "?") out = out "[^/]"
      else if (c == "{") {
        if (closes(i)) { out = out "("; open++ }
        else out = out "\\{"
      } else if (open && c == "}") {
        out = out ")"
        open--
      } else if (open && c == ",") {
        out = out "|"
      } else if (index(".()+^$|\\[]", c) > 0) {
        out = out "\\" c
      } else {
        out = out c
      }
      i++
    }
  }
  print out "$"
}
