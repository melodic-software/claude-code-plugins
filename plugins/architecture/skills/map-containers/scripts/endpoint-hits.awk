$1 != "" && $2 != "" && $4 != "" {
  kind = $1
  if (kind == "http") {
    if ($6 != "http" && $6 != "https") next
    leaf = tolower($4)
    n = split(leaf, seg, /[.:]/)
    leaf = seg[n]
    gsub(/[^a-z0-9]/, "", leaf)
    if ($2 ~ /\.search\.windows\.net$|\.es\.amazonaws\.com$|\.aoss\.amazonaws\.com$|\.elastic-cloud\.com$|\.found\.io$/ ||
        leaf ~ /elasticsearch|opensearch|searchendpoint|searchservice/) kind = "search"
  }
  if (kind == "http") {
    if ($3 !~ /^[0-9]*$/) next
    if (rel ~ /(^|\/)Properties\/launchSettings\.json$/ && tolower($4) ~ /(^|\.)applicationurl$/) {
      if ($3 != "" && ($2 == "localhost" || $2 == "127.0.0.1")) printf "%s\t%s\t%s\t%s\n", $2, $3, rel, $4 >> listen
    } else printf "%s\t%s\t%s\t%s\t%s\n", $2, $3, rel, $4, $6 >> endpoints
    next
  }
  if (kind !~ /^(sql|storage|broker|cache|search)$/) next
  if ($2 ~ /[^a-z0-9.-]/ || index($2, ".") == 0 || index($2, "..") > 0) next
  if ($3 != "" && $3 !~ /^[0-9]+$/) next
  db = $5
  scheme = $6
  if (kind != "sql" || db !~ /^[a-z0-9_.-]+$/) db = ""
  if (kind != "sql" || scheme !~ /^[a-z][a-z0-9]*$/) scheme = ""
  printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\n", kind, $2, $3, rel, $4, db, scheme
}
