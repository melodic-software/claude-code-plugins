#!/usr/bin/env bash
# Exit 0 clean, 1 failures, 2 environment (node missing).
set -uo pipefail

here="$(cd "${BASH_SOURCE[0]%/*}" && pwd)" || exit 2
node="$(command -v node)" || {
  echo "resolve-convention-home: node not found on PATH" >&2
  exit 2
}
scratch="$(mktemp -d)" || exit 2
trap 'rm -rf -- "${scratch:?}"' EXIT

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

fails=0
pass() { printf 'ok   %s\n' "$1"; }
bad() {
  printf 'FAIL %s: %s\n' "$1" "$2" >&2
  fails=$((fails + 1))
}

scan_rows="$scratch/scan-rows"
"$node" --input-type=module - "$here/convention-home.fixtures.mjs" >"$scan_rows" <<'NODE'
import { pathToFileURL } from "node:url";
const { SCAN_CASES } = await import(pathToFileURL(process.argv[2]).href);
const out = [];
for (const c of SCAN_CASES) {
  out.push(c.name, c.text, String(c.exitCode), c.home ?? "");
}
process.stdout.write(out.map((f) => `${f}\0`).join(""));
NODE

scan_count=0
while IFS= read -r -d '' name && IFS= read -r -d '' text && IFS= read -r -d '' want_rc && IFS= read -r -d '' want_home; do
  scan_count=$((scan_count + 1))
  rc=0
  out="$(printf '%s' "$text" | bash "$here/resolve-convention-home.sh" - 2>"$scratch/err")" || rc=$?
  err="$(<"$scratch/err")"
  if [[ "$rc" == "$want_rc" && "$out" == "$want_home" ]]; then
    pass "scan: $name -> exit $rc${out:+ ($out)}"
  else
    bad "scan: $name" "want exit $want_rc stdout '$want_home', got exit $rc stdout '$out' stderr '$err'"
  fi
done <"$scan_rows"
((scan_count > 0)) || bad "scan fixture table" "no cases read"

shim_rows="$scratch/shim-rows"
"$node" --input-type=module - "$here/convention-home.fixtures.mjs" >"$shim_rows" <<'NODE'
import { pathToFileURL } from "node:url";
const { SHIM_CASES } = await import(pathToFileURL(process.argv[2]).href);
const out = [];
for (const c of SHIM_CASES) {
  out.push(c.name, c.text, c.isShim ? "1" : "0");
}
process.stdout.write(out.map((f) => `${f}\0`).join(""));
NODE

shim_count=0
while IFS= read -r -d '' name && IFS= read -r -d '' text && IFS= read -r -d '' want_shim; do
  shim_count=$((shim_count + 1))
  repo="$scratch/shim-$shim_count"
  mkdir -p "$repo"
  git -c init.defaultBranch=main init -q "$repo"
  printf '%s' "$text" >"$repo/CLAUDE.md"
  err="$(bash "$here/resolve-convention-home.sh" --root "$repo" --explain 2>&1 >/dev/null || true)"
  got_shim=0
  [[ "$err" == *"pure @AGENTS.md shim"* ]] && got_shim=1
  if [[ "$got_shim" == "$want_shim" ]]; then
    pass "shim: $name -> $got_shim"
  else
    bad "shim: $name" "want shim=$want_shim, got shim=$got_shim, explain: $err"
  fi
done <"$shim_rows"
((shim_count > 0)) || bad "shim fixture table" "no cases read"

if ((fails)); then
  echo "$fails failure(s)" >&2
  exit 1
fi
echo "all $scan_count scan cases and $shim_count shim cases passed"
