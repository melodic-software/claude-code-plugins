BEGIN {
  stop_str = "the and for with when use this that from into not your our are was were has have had its but nor any all can may per via than then also just only each both same such over under after before about to of in on at by an as is be or if do it my me we us so no up"
  sn = split(stop_str, sw, " ")
  for (i = 1; i <= sn; i++) stop[sw[i]] = 1

  p = tolower(ENVIRON["PHRASE"])
  gsub(/^\047|\047$/, "", p)
  gsub(/\047/, "", p)

  text = tolower(ENVIRON["LISTING"])
  sub(/(^|[.!?;][[:space:]]+)(not for|skip when)([^a-z0-9]|$).*$/, "", text)
  gsub(/\047/, "", text)
  gsub(/[^a-z0-9-]+/, " ", text)
  n = split(text, tw, " ")
  for (i = 1; i <= n; i++) {
    tok = tw[i]
    gsub(/^-+|-+$/, "", tok)
    if (length(tok) >= 2 && !(tok in stop)) have[tok] = 1
  }

  gsub(/[^a-z0-9-]+/, " ", p)
  m = split(p, pw, " ")
  checked = 0
  for (i = 1; i <= m; i++) {
    tok = pw[i]
    gsub(/^-+|-+$/, "", tok)
    if (length(tok) < 2 || (tok in stop)) continue
    checked++
    if (!(tok in have)) exit 1
  }
  exit (checked > 0 ? 0 : 1)
}
