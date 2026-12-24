BEGIN { sq = "\047"; dq = "\"" }
function trim(s) { sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
function tidy(d) { gsub(/\t/, " ", d); return d }
function unread(d) { printf "unread\t%s\n", tidy(d) }
