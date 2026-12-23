#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RESOLVER="$SELF_DIR/resolve-prerequisites.mjs"

PASS=0
FAIL=0
if ! command -v node >/dev/null 2>&1; then
  echo "SKIP: node not installed" >&2
  exit 0
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

printf '%s\n' '{"schema_version":1,"identities":[{"identity":"x","needs":[
  {"id":"ecosystems","probe_class":"repo-file"},{"id":"tracker","probe_class":"repo-file"}]}]}' >"$tmp/emission.json"

expect() {
  local name="$1" need="$2" want="$3" out
  out="$(node "$RESOLVER" --repo "$tmp/$name" --surface s --emission "$tmp/emission.json" | node -e '
    const signals = JSON.parse(require("node:fs").readFileSync(0, "utf8")).identities[0].signals;
    const { result, provenance } = signals.find((signal) => signal.need === process.argv[1]);
    console.log([result, provenance.path, provenance.rung ?? "-", provenance.detail ?? "-"].join("|"));
  ' "$need" 2>&1)"
  if [[ "$out" == "$want" ]]; then
    echo "ok: $name $need"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $name $need: got $out; want $want" >&2
    FAIL=$((FAIL + 1))
  fi
}
put() {
  mkdir -p "$tmp/${1%/*}"
  printf '%s\n' "$2" >"$tmp/$1"
}
TEAM=docs/conventions/ecosystems

mkdir -p "$tmp/none"
expect none ecosystems "absent|$TEAM|-|absent; build-file inference also negative"
expect none tracker "absent|docs/conventions/work-items.yaml|-|no tracker mapping in docs/conventions/work-items.yaml; run /work-items:setup apply"
put inferred/go.mod 'module x'
expect inferred ecosystems "present|go.mod|repo-inferred|ecosystems dir absent; inferred from build files"
put empty/$TEAM/README.md 'x'
expect empty ecosystems "absent|$TEAM|-|no ecosystem yaml files"
put personal/.claude/ecosystems/go.local.yaml 'enabled: true'
expect personal ecosystems "unresolvable|.claude/ecosystems/*.local.yaml|uncommitted|uncommitted personal layer only; scheduled runs cannot establish"
put disabled/$TEAM/go.yaml 'enabled: false'
put disabled/$TEAM/go.local.yaml 'enabled: true'
expect disabled ecosystems "absent|$TEAM|consumer-authored|ecosystem files present but enabled: false (not configured)"
put mixed/$TEAM/README.md 'x'
put mixed/.claude/ecosystems/go.yaml 'enabled: false'
put mixed/.claude/ecosystems/web.yaml 'commands: {}'
expect mixed ecosystems "present|.claude/ecosystems|consumer-authored|1 enabled ecosystem file(s)"
put nullish/docs/conventions/work-items.yaml 'tracker:'
expect nullish tracker "absent|docs/conventions/work-items.yaml|-|provider missing"
mkdir -p "$tmp/unreadable/docs/conventions/work-items.yaml"
expect unreadable tracker "absent|docs/conventions/work-items.yaml|-|unreadable"
put adapterless/docs/conventions/work-items.yaml 'tracker:
  provider: github'
expect adapterless tracker "unresolvable|tools/work-item-tracker/adapters/github/capabilities.json|-|adapter capabilities.json absent; composition fallback"

echo
echo "Passed: $PASS  Failed: $FAIL"
((FAIL == 0))
