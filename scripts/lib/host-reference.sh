# shellcheck shell=bash

host_reference_desk_ms=100

host_reference::files() {
  local i
  for ((i = 0; i < 400; i++)); do
    printf '%04d %.0s' "$i" {1..800} >"$1/f$i.md" || return 1
  done
}

host_reference::run() {
  local js='const fs = require("fs"), c = require("crypto"), d = process.argv[1]; let n = 0;
    for (let r = 0; r < 12; r++) for (const f of fs.readdirSync(d)) n += c.createHash("sha256").update(fs.readFileSync(d + "/" + f)).digest()[0];
    JSON.parse(JSON.stringify(Array.from({ length: 40000 }, (_, i) => ({ i, s: String(i) }))));'
  local py='import hashlib, os, sys; d = sys.argv[1]; sum(hashlib.sha256(open(os.path.join(d, f), "rb").read()).digest()[0] for _ in range(12) for f in os.listdir(d))'
  local pids=() p rc=0
  for p in 1 2 3 4; do
    node -e "$js" "$1" &
    pids+=($!)
  done
  python3 -c "$py" "$1" &
  pids+=($!)
  for p in "${pids[@]}"; do wait "$p" || rc=1; done
  return "$rc"
}

host_reference::scale() {
  local ref=$2
  ((ref <= host_reference_desk_ms)) || ref=$host_reference_desk_ms
  echo $(($1 * ref / host_reference_desk_ms))
}
