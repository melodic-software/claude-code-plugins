#!/usr/bin/env bash
set -uo pipefail

if ! command -v node >/dev/null; then
  echo "SKIP: node is not on PATH, and the eval graders use JavaScript patterns"
  exit 0
fi
CASE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/su-check-no-config-inert-info/case.yaml"

node - "$CASE" <<'JS'
const fs = require('node:fs');
const lines = fs.readFileSync(process.argv[2], 'utf8').split('\n');
const names = ['no-pyproject-ruff-section'];
const texts = {
  'a [tool] table with many lines': '[tool]\n' + 'x = 1\n'.repeat(4000),
  'one long tool line': 'tool = {' + ' x'.repeat(10000),
  'a [tool] table with one long line': '[tool]\n' + 'x'.repeat(20000),
  'many [tool] headers': '[tool]\nx = [1]\n'.repeat(1200),
  'empty lines': '\n'.repeat(20000),
};
const limit = 5000;
let failed = 0;
for (const name of names) {
  const at = lines.indexOf(`  - name: '${name}'`);
  const raw = at < 0 ? undefined : lines[at + 2].match(/^ {4}pattern: '(.*)'$/);
  if (!raw) {
    console.error(`FAIL: ${name}: no pattern found in case.yaml`);
    failed = 1;
    continue;
  }
  const flags = (lines[at + 3] ?? '').match(/^ {4}flags: '(.*)'$/);
  const pattern = new RegExp(raw[1].replaceAll("''", "'"), flags ? flags[1] : '');
  for (const [label, text] of Object.entries(texts)) {
    const start = performance.now();
    pattern.test(text);
    const ms = Math.round(performance.now() - start);
    const ok = ms < limit;
    if (!ok) failed = 1;
    console.log(`${ok ? 'PASS' : 'FAIL'}: ${name}: ${label}, ${text.length} characters in ${ms} ms`);
  }
}
process.exit(failed);
JS
