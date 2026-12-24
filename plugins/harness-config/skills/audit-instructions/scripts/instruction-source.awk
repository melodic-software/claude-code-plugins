function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
function is_fence(s) { return s ~ /^---[[:space:]]*$/ }

function fm_end(file,   line, n, fmclose, result) {
  if (file in fmcache) return fmcache[file]
  n = 0; fmclose = -1
  while ((getline line < file) > 0) {
    n++
    if (n == 1) { if (!is_fence(line)) { fmclose = 0; break } ; continue }
    if (is_fence(line)) { fmclose = n; break }
  }
  result = (fmclose == -1) ? n : fmclose
  close(file)
  fmcache[file] = result
  return result
}

function descr(file,   line, n, d) {
  if (file in dcache) return dcache[file]
  d = ""; n = 0
  while ((getline line < file) > 0) {
    n++
    sub(/\r$/, "", line)
    if (n == 1 && !is_fence(line)) break
    if (n > 1 && is_fence(line)) break
    if (line ~ /^description:/) d = d " " line
    if (line ~ /^when_to_use:/) d = d " " line
  }
  close(file)
  dcache[file] = d
  return d
}

function source_line(file, lno,   line, n) {
  n = 0
  while ((getline line < file) > 0) {
    n++
    if (n == lno) { sub(/\r$/, "", line); close(file); return line }
  }
  close(file)
  return ""
}

function quotes_trigger(file, text,   d, n, parts, i, q) {
  d = descr(file)
  if (d == "") return 0
  n = split(text, parts, sprintf("%c", 39))
  for (i = 2; i <= n; i += 2) {
    q = trim(parts[i])
    if (length(q) >= 4 && index(d, q) > 0) return 1
  }
  return 0
}
