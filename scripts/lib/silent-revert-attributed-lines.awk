function sha_normalized(s,   out, run, after_last_sha) {
  had_sha = 0
  out = ""
  while (match(s, /[0-9a-fA-F]+/)) {
    run = substr(s, RSTART, RLENGTH)
    out = out substr(s, 1, RSTART - 1)
    if (RLENGTH == 40) { run = "<sha>"; had_sha = 1; after_last_sha = length(out) + 5 }
    out = out run
    s = substr(s, RSTART + RLENGTH)
  }
  out = out s
  if (had_sha && substr(out, after_last_sha + 1) ~ /^[ \t]+#[ \t]*v?[0-9]+(\.[0-9]+)*[ \t]*$/)
    out = substr(out, 1, after_last_sha) " #<ref>"
  return out
}
BEGIN {
  while ((getline line < added_file) > 0) {
    key = sha_normalized(line)
    if (had_sha) re_added[key]++
  }
}
/^[0-9a-f]+ [0-9]+ [0-9]+/ { if (length($1) == 40) { sha = $1; ln = $3; next } }
/^\t/ {
  if (sha == "") next
  text = substr($0, 2)
  key = sha_normalized(text)
  if (had_sha && re_added[key] > 0) { re_added[key]--; next }
  printf "%s\t%d\t%s\n", sha, ln, text
}
