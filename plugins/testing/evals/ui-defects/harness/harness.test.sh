#!/usr/bin/env bash
# test-scope: plugins/testing/evals/ui-defects/* plugins/testing/evals/fixtures/ui-defects/*
set -euo pipefail
shopt -s inherit_errexit 2>/dev/null || true

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$HERE"
while [[ -n "$ROOT" && ! -f "$ROOT/.claude-plugin/marketplace.json" ]]; do ROOT="${ROOT%/*}"; done
[[ -n "$ROOT" ]] || {
  echo 'cannot locate repo root (.claude-plugin/marketplace.json)' >&2
  exit 2
}

skip() {
  if [[ "${UI_DEFECTS_REQUIRE:-}" == 1 ]]; then
    echo "FAIL (UI_DEFECTS_REQUIRE=1, nothing measured): $1" >&2
    echo "Fix: install what is missing. Unsetting UI_DEFECTS_REQUIRE is not a fix." >&2
    exit 1
  fi
  echo "SKIP: NOTHING MEASURED, this pass proves nothing: $1 (set UI_DEFECTS_REQUIRE=1 to fail instead)" >&2
  exit 0
}

# shellcheck source=scripts/lib/python-probe.sh
. "$ROOT/scripts/lib/python-probe.sh"
PYTHON="$(
  python_probe::require_to PYTHON "$HERE/../../fixtures/ui-defects/build-variants.py"
  printf '%s' "$PYTHON"
)"
[[ -n "$PYTHON" ]] || skip "no python on PATH meets MIN_PYTHON in evals/fixtures/ui-defects/build-variants.py"

if [[ ! -d "$HERE/node_modules/@axe-core/playwright" && "$HERE" == */.dist/test-root/* ]]; then
  SRC_HERE="${HERE%/.dist/test-root/*}/${HERE#*/.dist/test-root/}"
  if [[ -d "$SRC_HERE/node_modules/@axe-core/playwright" ]]; then
    ln -sfn "$SRC_HERE/node_modules" "$HERE/node_modules"
  fi
fi

if ! command -v node >/dev/null 2>&1 || [[ ! -d "$HERE/node_modules/@axe-core/playwright" ]]; then
  skip "node or harness/node_modules missing; install per $HERE/README.md"
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

status=0
node "$HERE/measure-layers.mjs" --python "$PYTHON" --out "$TMP/measured.json" >"$TMP/log" 2>&1 || status=$?
if [[ $status -eq 2 ]]; then
  skip "$(tail -n 1 "$TMP/log")"
fi
if [[ $status -ne 0 ]]; then
  cat "$TMP/log" >&2
  echo "FAIL: measure-layers.mjs exited $status" >&2
  exit 1
fi

node - "$HERE/expected-matrix.json" "$TMP/measured.json" <<'JS'
const { readFileSync } = require('node:fs');
const [expected, measured] = process.argv.slice(2).map((p) => JSON.parse(readFileSync(p, 'utf8')));
const errors = [];
if (measured.aborted !== 0) errors.push(`aborted ${measured.aborted} non-file request(s)`);
const ids = Object.keys(expected.matrix).sort();
if (JSON.stringify(Object.keys(measured.matrix).sort()) !== JSON.stringify(ids))
  errors.push(`variants ${Object.keys(measured.matrix)} != ${ids}`);
for (const id of ids)
  for (const layer of expected.layers) {
    const want = expected.matrix[id][layer];
    const got = measured.matrix[id]?.[layer];
    if (got !== want) errors.push(`${id} ${layer}: expected ${want}, measured ${got}`);
  }
for (const id of ids) {
  const want = JSON.stringify(expected.geometry_checks[id]);
  const got = JSON.stringify(measured.geometry_checks[id]);
  if (got !== want) errors.push(`${id} geometry checks: expected ${want}, measured ${got}`);
}
if (Object.values(measured.matrix.C0 ?? { missing: true }).some(Boolean)) errors.push('C0 has a finding');
if (errors.length) {
  for (const e of errors) console.error(`FAIL: ${e}`);
  process.exit(1);
}
const v = measured.versions;
console.log(`PASS: ${ids.length} variants x ${expected.layers.length} layers (axe-core ${v['axe-core']}, playwright-core ${v['playwright-core']}, chromium ${v.chromium})`);
JS
