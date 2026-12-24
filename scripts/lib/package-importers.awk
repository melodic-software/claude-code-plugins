BEGIN {
  n = split(deps, list, "\n")
  for (i = 1; i <= n; i++) if (list[i] != "") want[list[i]] = 1
  ns = split(subpaths, slist, "\n")
  npat = 0
  for (i = 1; i <= ns; i++) {
    if (slist[i] == "") continue
    star = index(slist[i], "*")
    if (star == 0) {
      want_sub[slist[i]] = 1
    } else {
      npat++
      spref[npat] = substr(slist[i], 1, star - 1)
      ssuf[npat] = substr(slist[i], star + 1)
    }
  }
}
function matches_subpath(spec,   k, plen, slen) {
  if (spec in want_sub) return 1
  for (k = 1; k <= npat; k++) {
    plen = length(spref[k]); slen = length(ssuf[k])
    if (length(spec) >= plen + slen &&
        substr(spec, 1, plen) == spref[k] &&
        (slen == 0 || substr(spec, length(spec) - slen + 1) == ssuf[k])) {
      return 1
    }
  }
  return 0
}
{
  file = $0; is_test = (file ~ /\.test\.(js|mjs|cjs|ts)$/); found = 0
  while (!found && (getline line <file) > 0)
    while (match(line, /(from|import|require|import\.meta\.resolve)[ \t]*\(?[ \t]*["\047][^"\047]+["\047]/)) {
      spec = substr(line, RSTART, RLENGTH)
      line = substr(line, RSTART + RLENGTH)
      sub(/^[^"\047]*["\047]/, "", spec); sub(/["\047]$/, "", spec)
      if (substr(spec, 1, 1) == "#") {
        if (matches_subpath(spec)) { print file; found = 1; break }
      } else if (!is_test) {
        name = spec
        if (name ~ /^@/) { split(name, s, "/"); name = s[1] "/" s[2] } else sub(/\/.*/, "", name)
        if (name in want) { print file; found = 1; break }
      }
    }
  close(file)
}
