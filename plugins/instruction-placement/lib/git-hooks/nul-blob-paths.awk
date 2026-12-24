# GENERATED from lib/git-hooks/nul-blob-paths.awk by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
{
  len = length($0)
  if (base == head_at) {
    split($0, f, " ")
    if (f[2] == "missing") {
      blob = ""
      head_at = base + len + 1
    } else {
      blob = f[1]
      start = base + len + 1
      size = f[3] + 0
      window = start + (size < 8000 ? size : 8000)
      blob_end = start + size
      head_at = blob_end + 1
    }
  } else if (blob != "" && base < window && !(blob in bin)) {
    i = index($0, "\001")
    if (i && base + i - 1 < window) bin[blob] = 1
  }
  base += len + 1
}
END {
  if (head_at != base) exit 2
  while ((got = (getline r < sel)) > 0) {
    t = index(r, "\t")
    if (substr(r, 1, t - 1) in bin) print substr(r, t + 1)
  }
  if (got < 0) exit 2
}
