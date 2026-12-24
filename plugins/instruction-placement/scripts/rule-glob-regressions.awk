function fm_key(src, status, detail) {
  return src SUBSEP status SUBSEP (status == "ignored-key" ? detail : "")
}
pass == 1 {
  if ($1 == "PATTERN") base_status[$2 SUBSEP $3] = $6
  else if ($1 == "FM") base_fm[fm_key($2, $4, $5)] = 1
  next
}
$1 == "FM" {
  if (fm_key($2, $4, $5) in base_fm) next
  if ($4 == "ignored-key") {
    printf "%s:%s: front matter key %s%s%s is ignored by Claude Code, which scopes rules only by paths, so the rule loads in every session; scope it with paths or remove the key\n", $2, $3, q, $5, q
  } else {
    printf "%s:%s: front matter does not parse (%s), so Claude Code ignores it and loads the rule in every session; fix the YAML\n", $2, $3, $5
  }
  failed = 1
  next
}
{
  key = $2 SUBSEP $3
  bs = (key in base_status) ? base_status[key] : ""
  if (bs == "zero-match" || bs == "bad-bracket" || bs == "over-budget") next
  if (bs != "") {
    printf "%s:1: paths glob %s%s%s became %s (was %s); update or retire the rule\n", $2, q, $3, q, $6, bs
  } else {
    printf "%s:1: paths glob %s%s%s is %s; fix the glob or retire the rule\n", $2, q, $3, q, $6
  }
  failed = 1
}
END { exit(failed ? 1 : 0) }
