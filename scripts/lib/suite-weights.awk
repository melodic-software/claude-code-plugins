function domain_of(p, fam,   parts, dom) {
  if (fam != "base" && fam != "extra") return fam
  if (p ~ /^plugins\/[^\/]+\//) {
    split(p, parts, "/")
    dom = parts[2]
    if (dom ~ /-format$/ || dom == "actionlint" || dom == "spelling" || dom == "eol-normalizer" || dom == "testing-hooks") return "hooks-and-formatters"
    if (dom == "pixel-art" || dom == "retro-audio" || dom == "explainer-video" || dom == "animation" || dom == "speech") return "media-and-video"
    return dom
  }
  if (p ~ /^plugins\/[^\/]+$/) {
    split(p, parts, "/")
    return parts[2]
  }
  if (p ~ /^scripts\/lane-transcripts/) return "ci-automation"
  if (p ~ /^scripts\//) return "repo-scripts"
  if (p ~ /^\.github\//) return "ci-automation"
  if (p ~ /^lib\//) return "shared-lib"
  return "repo-core"
}
function tc_family_of(tc) {
  if (tc == "") return "base"
  if (tc ~ /(^| )browser( |$)/) return "planning-browser"
  if (tc ~ /(^| )(animation|demovideo|mediarender)( |$)/) return "media-and-video"
  if (tc ~ /(^| )lefthook( |$)/) return "hooks-and-formatters"
  if (tc ~ /(^| )duckdb( |$)/) return "harness-ops"
  if (tc ~ /(^| )visualcheck( |$)/) return "testing-visual"
  return "extra"
}
FILENAME == ARGV[1] {
  if ($0 ~ /^[[:blank:]]*(#|$)/) next
  secs[$1] = $2
  if ($1 ~ runner) { n++; sum += $2 }
  next
}
FILENAME == ARGV[2] { sub(/#.*/, ""); if (NF) alone[$1] = 1; next }
FILENAME == ARGV[3] { if (NF) hskip[$1] = 1; next }
NF {
  if (u == "") { u = n ? int(sum / n + 0.5) : 0; if (u < def) u = def }
  p = $1
  s = (p in hskip) ? 1 : ((p in secs) ? secs[p] : u)
  is_serial = (p in alone) ? 1 : 0
  idx = index($0, "\t")
  tc = idx ? substr($0, idx + 1) : ""
  fam = tc_family_of(tc)
  dom = domain_of(p, fam)
  printf "%s\t%s\t%s\t%s\t%s\t%s\n", s * (is_serial ? workers : 1), s, is_serial, p, tc, fam "\t" dom
}
