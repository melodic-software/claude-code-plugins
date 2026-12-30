function shard_of(rel,    parts, n) {
  n = split(rel, parts, "/")
  if (n >= 3 && parts[1] == "plugins" && parts[2] != "") return parts[2]
  return "_global"
}
BEGIN {
  FS = "\t"
  while ((getline mline < manifest) > 0) {
    if (mline == "") continue
    tab = index(mline, "\t")
    expected_shard = substr(mline, 1, tab - 1)
    fpath = substr(mline, tab + 1)
    file_rows = 0
    while ((getline line < fpath) > 0) {
      if (line ~ /^#/ || line == "") continue
      n = split(line, f, "\t")
      if (n < 4 || f[3] !~ /^[0-9]+$/ || f[4] == "") {
        printf "check-org-repo-tokens: %s: malformed entry (want path, token, count, reason): %s\n", fpath, line > "/dev/stderr"
        bad = 1
        continue
      }
      if (expected_shard != "") {
        actual_shard = shard_of(f[1])
        if (actual_shard != expected_shard) {
          printf "check-org-repo-tokens: %s: row for %s belongs in %s.tsv, not %s.tsv\n", fpath, f[1], actual_shard, expected_shard > "/dev/stderr"
          bad = 1
          continue
        }
      }
      k = f[1] SUBSEP f[2]
      if (k in allowed) {
        printf "check-org-repo-tokens: %s: duplicate entry for %s %s\n", fpath, f[1], f[2] > "/dev/stderr"
        bad = 1
        continue
      }
      allowed[k] = f[3] + 0
      reason[k] = f[4]
      for (idx = 5; idx <= n; idx++) reason[k] = reason[k] "\t" f[idx]
      order[++n_order] = k
      file_rows++
    }
    close(fpath)
    if (expected_shard != "" && file_rows == 0) {
      empty_files[++n_empty] = fpath
    }
  }
  close(manifest)
  if (bad) exit 2
  own_link = "github\\.com/" org "/" own "/(blob|tree|issues|pull|discussions|releases|commit|compare)/"
  install = "marketplace add " org "/" own
  token = org "(/|\\.github\\.io/)[A-Za-z0-9._-]+"
  n = split(shipped, names, " ")
  for (idx = 1; idx <= n; idx++) is_shipped["@" names[idx]] = 1
}
$0 == "" { next }
{
  i = index($0, ":"); path = substr($0, 1, i - 1); rest = substr($0, i + 1)
  j = index(rest, ":"); lineno = substr(rest, 1, j - 1); text = substr(rest, j + 1)
  if (text ~ /Pointer:|Basis:|As of/) next
  gsub(own_link, "", text)
  gsub(install, "", text)
  while (match(text, token)) {
    t = substr(text, RSTART, RLENGTH)
    package = RSTART > 1 ? substr(text, RSTART - 1, RLENGTH + 1) : ""
    if (package in is_shipped) {
      text = substr(text, RSTART + RLENGTH)
      continue
    }
    sub(/\.git$/, "", t)
    k = path SUBSEP t
    count[k]++
    where[k] = where[k] " " lineno
    text = substr(text, RSTART + RLENGTH)
  }
}
