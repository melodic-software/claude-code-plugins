# shellcheck shell=bash

host_reference_desk_ms=100
host_reference_max_age_s=3600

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

host_reference::scale() { echo $(($1 * $2 / host_reference_desk_ms)); }

host_reference::cached() {
  local ms at dir t0 rc=0
  [[ -n "${EPOCHREALTIME:-}" ]] || return 1
  if read -r ms at 2>/dev/null <"$1" && [[ "$ms" =~ ^[1-9][0-9]*$ && "$at" =~ ^[0-9]+$ ]] &&
    ((at <= EPOCHSECONDS && EPOCHSECONDS - at < host_reference_max_age_s)); then
    echo "$ms"
    return 0
  fi
  command -v node >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1 || return 1
  dir="$(mktemp -d "${TMPDIR:-/tmp}/host-reference.XXXXXX")" || return 1
  if host_reference::files "$dir"; then
    t0="$EPOCHREALTIME"
    host_reference::run "$dir" >/dev/null 2>&1 || rc=1
    ms=$(((${EPOCHREALTIME//[!0-9]/} - ${t0//[!0-9]/}) / 1000))
  else
    rc=1
  fi
  rm -rf "${dir:?}"
  ((rc == 0)) || return 1
  ((ms > 0)) || ms=1
  { printf '%s %s\n' "$ms" "$EPOCHSECONDS" >"$1.$$" && mv -f "$1.$$" "$1"; } 2>/dev/null || rm -f "$1.$$"
  echo "$ms"
}
