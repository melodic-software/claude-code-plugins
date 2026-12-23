function skip_string(line, i,   c) {
  while (i <= length(line)) {
    c = substr(line, i, 1)
    if (c == "\\") { i += 2; continue }
    if (c == "\"") break
    i++
  }
  return i
}
function split_object(line, keys, vals,   i, n, c, k, v, depth, start) {
  n = 0
  i = index(line, "{")
  if (i == 0) return 0
  i++
  while (i <= length(line)) {
    c = substr(line, i, 1)
    if (c == " " || c == ",") { i++; continue }
    if (c == "}") break
    if (c != "\"") return n
    i++
    start = i
    i = skip_string(line, i)
    k = substr(line, start, i - start)
    i++
    while (substr(line, i, 1) == " " || substr(line, i, 1) == ":") i++
    start = i
    c = substr(line, i, 1)
    if (c == "\"") {
      i = skip_string(line, i + 1) + 1
    } else if (c == "[" || c == "{") {
      depth = 0
      while (i <= length(line)) {
        c = substr(line, i, 1)
        if (c == "\"") {
          i = skip_string(line, i + 1)
        } else if (c == "[" || c == "{") {
          depth++
        } else if (c == "]" || c == "}") {
          depth--
          if (depth == 0) { i++; break }
        }
        i++
      }
    } else {
      while (i <= length(line) && substr(line, i, 1) != "," && substr(line, i, 1) != "}") i++
    }
    v = substr(line, start, i - start)
    n++
    keys[n] = k
    vals[n] = v
  }
  return n
}
function field(line, want,   i) {
  if (line != field_line) {
    field_n = split_object(line, field_keys, field_vals)
    field_line = line
  }
  for (i = 1; i <= field_n; i++) if (field_keys[i] == want) return field_vals[i]
  return ""
}
