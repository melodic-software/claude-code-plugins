function long_enough(line) {
  gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
  return length(line) >= min
}
function blank(line) { return line ~ /^[[:space:]]*$/ }
function indent_of(line) { match(line, /^[ \t]*/); return RLENGTH }
function count(s, x,   n, k) {
  while ((k = index(s, x)) > 0) { n++; s = substr(s, k + length(x)) }
  return n + 0
}
function last_at(s, x,   at, k, off) {
  while ((k = index(substr(s, off + 1), x)) > 0) { at = off + k; off = at }
  return at + 0
}
function still_open(was, s, opener, closer,   o, c) {
  o = last_at(s, opener)
  c = last_at(s, closer)
  return o > c ? 1 : c > o ? 0 : was
}
function scan(p,   i, t, l, low, word, dq, sq, comment, block, pre, fence, heredoc) {
  scanned[p] = 1
  low = 1e9
  heredoc = ""
  for (i = 1; i <= last_ln[p]; i++) {
    t = new_text[p, i]
    l = tolower(t)
    if (heredoc != "") {
      word = t
      gsub(/^[ \t]+|[ \t\r]+$/, "", word)
      if (word == heredoc) heredoc = ""
    } else if (fence) {
      if (t ~ /^[ \t]*(```|~~~)/) fence = 0
    } else {
      if (t ~ /^[ \t]*(```|~~~)/) fence = 1
      dq = (dq + count(t, "\"\"\"")) % 2
      sq = (sq + count(t, triple)) % 2
      comment = still_open(comment, l, "<!--", "-->")
      block = still_open(block, t, "/*", "*/")
      pre = still_open(pre, l, "<pre", "</pre")
      if (match(t, heredoc_re)) {
        heredoc = substr(t, RSTART, RLENGTH)
        sub(/^<<-?[ \t]*/, "", heredoc)
        gsub(/[^A-Za-z0-9_]/, "", heredoc)
      } else if (index(t, "<<")) heredoc = "\001"
    }
    if (t ~ /[:{][ \t\r]*$/ && indent_of(t) < low) low = indent_of(t)
    wrapped_by[p, i] = dq || sq || comment || block || pre || fence || heredoc != ""
    lowest_opener[p, i] = low
  }
}
function placed(p, pos, f, u,   k, i, ind) {
  ind = indent_of(deleted[f, member[f, u, 1]])
  if (!(p in scanned)) scan(p)
  if (pos > 1 && (wrapped_by[p, pos - 1] || (p !~ /\.md$/ && lowest_opener[p, pos - 1] < ind))) return 0
  i = pos
  for (k = 1; k <= size[f, u]; k++) {
    while (i <= last_ln[p] && blank(new_text[p, i])) i++
    if (i > last_ln[p] || !((p, i) in added) || ((p, i) in taken) ||
      new_text[p, i] != deleted[f, member[f, u, k]]) return 0
    slot[k] = i++
  }
  while (i <= last_ln[p] && blank(new_text[p, i])) i++
  if (p !~ /\.md$/ && i <= last_ln[p] && indent_of(new_text[p, i]) > ind) return 0
  for (k = 1; k <= size[f, u]; k++) taken[p, slot[k]] = 1
  return 1
}
function unit_moved(f, u,   k, first, q, p, j) {
  if ((f, u) in moved) return moved[f, u]
  if (size[f, u] < 3 || !((f, u) in headed)) return moved[f, u] = 0
  for (k = 1; k <= size[f, u]; k++)
    if (!((f, member[f, u, k]) in deleted)) return moved[f, u] = 0
  first = deleted[f, member[f, u, 1]]
  for (q = 1; q <= path_count[first]; q++) {
    p = paths[first, q]
    if (p == f || !(p in fresh)) continue
    for (j = 1; j <= at_count[p, first]; j++)
      if (placed(p, at[p, first, j], f, u)) return moved[f, u] = 1
  }
  return moved[f, u] = 0
}
FILENAME == ARGV[1] {
  if (/^diff --git /) { in_header = 1; path = ""; old = ""; next }
  if (in_header) {
    if (/^--- /) {
      old = substr($0, 5)
      sub(/\t$/, "", old)
      if (old == "/dev/null" || substr(old, 1, 1) == "\"") old = ""
    } else if (/^\+\+\+ /) {
      path = substr($0, 5)
      sub(/\t$/, "", path)
      if (path == "/dev/null" || substr(path, 1, 1) == "\"") path = ""
    } else if (/^@@ /) {
      in_header = 0
    }
    if (!/^@@ /) next
  }
  if (/^@@ /) {
    split($2, a, ",")
    old_ln = substr(a[1], 2) + 0
    split($3, a, ",")
    new_ln = substr(a[1], 2) + 0
    next
  }
  mark = substr($0, 1, 1)
  text = substr($0, 2)
  if (mark == "-") {
    if (old != "") deleted[old, old_ln] = text
    old_ln++
    next
  }
  if (mark != " " && mark != "+") next
  if (mark == " ") old_ln++
  if (path != "") {
    new_text[path, new_ln] = text
    last_ln[path] = new_ln
    if (mark == "+") {
      added[path, new_ln] = 1
      if (!((text, path) in seen)) { seen[text, path] = 1; paths[text, ++path_count[text]] = path }
      at[path, text, ++at_count[path, text]] = new_ln
    }
  }
  new_ln++
  next
}
FILENAME == ARGV[2] {
  split($0, h, "\t")
  u = h[3] + 0
  unit_of[h[1], h[2] + 0] = u
  member[h[1], u, ++size[h[1], u]] = h[2] + 0
  if (h[4] + 0) bad[h[1], h[2] + 0] = 1
  if (h[5] + 0) headed[h[1], u] = 1
  next
}
FILENAME == ARGV[3] { fresh[$0] = 1; next }
{
  split($0, r, "\t")
  file = r[2]
  ln = r[3] + 0
  text = substr($0, length(r[1]) + length(r[2]) + length(r[3]) + 4)
  if (long_enough(text) && !((file, ln) in bad) && ((file, ln) in unit_of) &&
    unit_moved(file, unit_of[file, ln])) next
  printf "%s\t%s\t%s\n", r[1], file, text
}
