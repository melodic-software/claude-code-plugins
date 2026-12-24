# GENERATED from lib/org-standards-records.awk by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
BEGIN { n = split(starts, S, " ") }
FNR == NR { text[FNR] = $0; next }
$1 == ".key" { if ($2 == "trusted_owners") tl = $3; next }
$1 == "standards-contract" { print "version\t" $2; next }
$1 == "trusted_owners" || index($1, "trusted_owners.") == 1 {
  if ($1 ~ /^trusted_owners\.[0-9]+$/ && text[$NF] ~ /^[ \t]*- /) {
    if (NF == 3 && $2 !~ /[[:space:]]/) owners[++no] = $2; else print "spaced\t" $NF "\t" $2
  }
  else bad = 1
  next
}
$1 ~ /^standards_repositories\./ {
  rest = substr($1, 24); k = rest; sub(/\..*/, "", k); field = substr(rest, length(k) + 2)
  seen[k] = 1
  if (field == "") { prob[k] = "an entry is a mapping with a repo key"; next }
  key = field; sub(/\..*/, "", key); islist = (field != key)
  if (key == "repo" || key == "ref") { if (islist) prob[k] = key " is a single value"; else v[k, key] = $2; next }
  if (key == "topics") { prob[k] = "topics was renamed surfaces in standards-contract 2.0.0"; next }
  if (key == "surfaces" || key == "only_in" || key == "except_in") {
    if (!islist) prob[k] = key " is a list"
    else v[k, key] = (v[k, key] == "" ? "" : v[k, key] " ") $2
    next
  }
  prob[k] = "unknown key " key
}
END {
  if (bad || (no && !tl) || on_key_line(text[tl])) print "untrusted\t" (tl ? tl : "?")
  else for (i = 1; i <= no; i++) print "trusted\t" owners[i]
  for (k = 0; k < n; k++) if (k in seen)
    printf "%s%c%s%c%s%c%s%c%s%c%s%c%s\n", S[k + 1], 31, v[k, "repo"], 31, v[k, "ref"], 31, v[k, "surfaces"], 31, v[k, "only_in"], 31, v[k, "except_in"], 31, prob[k]
}
