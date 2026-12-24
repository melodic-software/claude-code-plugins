BEGIN {
  FM_TRUE["true"]; FM_TRUE["yes"]; FM_TRUE["on"]; FM_TRUE["1"]
  UTF8_AWK = (length("\303\251") == 1)
}
function cp_len(s,   t) {
  if (UTF8_AWK) return length(s)
  t = s
  return length(s) - gsub(/[\200-\277]/, "", t)
}
{
  root = $1; path = $2
  if (path ~ /\.js$/) { measure_workflow(root, path); next }
  FN = 0; nr = 0; fence = 0
  while ((getline ln < path) > 0) {
    nr++
    if (nr == 1 && ln !~ /^---[[:space:]]*$/) break
    if (ln ~ /^---[[:space:]]*$/) {
      fence++
      if (fence == 1) continue
      break
    }
    if (fence == 1) FM[++FN] = ln
  }
  close(path)
  while (FN > 0 && FM[FN] == "") FN--
  if (FN == 0) next
  if (normalize_bool(fm_field("disable-model-invocation")) in FM_TRUE) next
  desc = strip_quotes(strip_trailing_nl(fm_field("description")))
  wtu = strip_quotes(strip_trailing_nl(fm_field("when_to_use")))
  desc_len = cp_len(desc); wtu_len = cp_len(wtu)
  entry_len = desc_len + (wtu_len > 0 ? joiner_chars : 0) + wtu_len
  if (entry_len > max) entry_len = max
  total += entry_len; count++
  name = path
  sub(/\/SKILL\.md$/, "", name)
  sub(/^.*\//, "", name)
  printf "%d\t%s\t%s\n", entry_len, name, root > out
}
END { close(out); close(wf_out); printf "%d %d %d\n", total, count, workflows }
