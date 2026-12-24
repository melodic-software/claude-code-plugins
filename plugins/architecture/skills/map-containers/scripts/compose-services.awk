function flush() {
  if (name == "") return
  gsub(/\047/, "", image)
  gsub(/"/, "", image)
  gsub(/\047/, "", build)
  gsub(/"/, "", build)
  printf "%s\034%s\034%s\034%s\n", name, image, build, ports
}
function add_port(p) {
  gsub(/\r/, "", p)
  gsub(/["\047[:space:]]/, "", p)
  sub(/\/[A-Za-z]+$/, "", p)
  sub(/^.*:/, "", p)
  if (p ~ /^[0-9]+$/) ports = ports (ports == "" ? "" : ",") p
}
/^services:[[:space:]]*$/ { in_s = 1; next }
in_s && /^[^ \t#]/ { flush(); exit }
in_s && /^  [A-Za-z0-9_.-]+:[[:space:]]*$/ {
  flush()
  name = $0
  sub(/^  /, "", name)
  sub(/:[[:space:]]*$/, "", name)
  image = ""
  build = ""
  ports = ""
  in_ports = 0
  next
}
in_s && /^    [A-Za-z_]+:/ {
  key = $0
  sub(/^    /, "", key)
  sub(/:.*$/, "", key)
  in_ports = (key == "ports" || key == "expose")
}
in_s && in_ports && /^      -[[:space:]]+[^[:space:]#]/ {
  item = $0
  sub(/^      -[[:space:]]+/, "", item)
  sub(/[[:space:]]+#.*$/, "", item)
  if (item !~ /^[A-Za-z_]+:[[:space:]]/ || item ~ /^target:/) add_port(item)
}
in_s && in_ports && /^        target:[[:space:]]*[0-9]/ {
  item = $0
  sub(/^        target:[[:space:]]*/, "", item)
  add_port(item)
}
in_s && /^    image:[[:space:]]*/ {
  image = $0
  sub(/^    image:[[:space:]]*/, "", image)
  gsub(/\r/, "", image)
}
in_s && /^    build:[[:space:]]*[^[:space:]]/ {
  build = $0
  sub(/^    build:[[:space:]]*/, "", build)
  gsub(/\r/, "", build)
}
in_s && /^      context:[[:space:]]*/ {
  build = $0
  sub(/^      context:[[:space:]]*/, "", build)
  gsub(/\r/, "", build)
}
END { flush() }
