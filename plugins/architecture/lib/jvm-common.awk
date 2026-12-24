function trim(s) { sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
function tidy(d) { gsub(/\t/, " ", d); gsub(/[[:space:]]+/, " ", d); return d }
function unread(d) { printf "unread\t%s\n", tidy(d) }
