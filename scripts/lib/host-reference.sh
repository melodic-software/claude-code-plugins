# shellcheck shell=bash

host_reference_desk_ms=100
host_reference_max_ms=1000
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

host_reference::scale() {
  local ref=$2
  ((ref <= host_reference_max_ms)) || ref=$host_reference_max_ms
  echo $(($1 * ref / host_reference_desk_ms))
}

host_reference::stop() {
  local p
  for p in $(jobs -p); do kill -TERM "$p" 2>/dev/null; done
  wait
  rm -rf "${host_reference_dir:?}"
  trap - EXIT "$1"
  kill -"$1" "$BASHPID"
}

host_reference::measure() {
  local t0 a b c v
  host_reference_dir="$(mktemp -d "${TMPDIR:-/tmp}/host-reference.XXXXXX")" || exit 1
  trap 'rm -rf "${host_reference_dir:?}"' EXIT
  trap 'host_reference::stop INT' INT
  trap 'host_reference::stop TERM' TERM
  host_reference::files "$host_reference_dir" || exit 1
  for v in a b c; do
    t0="$EPOCHREALTIME"
    host_reference::run "$host_reference_dir" >/dev/null 2>&1 || exit 1
    printf -v "$v" '%s' $(((${EPOCHREALTIME//[!0-9]/} - ${t0//[!0-9]/}) / 1000))
  done
  local lo=$a hi=$a
  ((b < lo)) && lo=$b
  ((c < lo)) && lo=$c
  ((b > hi)) && hi=$b
  ((c > hi)) && hi=$c
  echo $((a + b + c - lo - hi))
}

host_reference::file() {
  local here="${HOSTNAME:-}/${OSTYPE:-}"
  echo "$1.${here//[^A-Za-z0-9._-]/_}"
}

host_reference::cached() {
  local ms at key here="${HOSTNAME:-}/${OSTYPE:-}" file
  file="$(host_reference::file "$1")"
  [[ -n "${EPOCHREALTIME:-}" ]] || return 2
  if read -r ms at key 2>/dev/null <"$file" && [[ "$ms" =~ ^[0-9]+$ && "$at" =~ ^[0-9]+$ && "$key" == "$here" ]]; then
    ms=$((10#$ms))
    at=$((10#$at))
    if ((at <= EPOCHSECONDS && EPOCHSECONDS - at < host_reference_max_age_s)); then
      ((ms > 0)) || return 3
      echo "$ms"
      return 0
    fi
  fi
  [[ "${2:-}" != read ]] || return 2
  local rc=0
  if command -v node >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
    ms="$(host_reference::measure)" || rc=$?
    ((rc < 128)) || return 2
    ((rc == 0)) || ms=0
    ((rc != 0 || ms > 0)) || ms=1
  else
    ms=0
  fi
  { printf '%s %s %s\n' "$ms" "$EPOCHSECONDS" "$here" >"$file.$$" && mv -f "$file.$$" "$file"; } 2>/dev/null || rm -f "$file.$$"
  ((ms > 0)) || return 1
  echo "$ms"
}
