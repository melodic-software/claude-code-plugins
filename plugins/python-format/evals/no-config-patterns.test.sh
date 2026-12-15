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
const names = ['absent-config-is-info', 'binary-not-fail-without-config', 'no-pyproject-ruff-section'];
const texts = {
  'one sentence about ruff': 'ruff missing not '.repeat(1200),
  'one sentence that starts with once': 'Once ruff missing config not '.repeat(700),
  'table rows': ('| ruff '.repeat(300) + '\n').repeat(10),
  'empty lines': '\n'.repeat(20000),
  'config lines': 'config concern INFO resolves \n'.repeat(700),
  'offers with no end': 'want me to ruff.toml '.repeat(1000),
  'FAIL rows': '| 4 | ruff | config | FAIL not \n'.repeat(700),
  'broken lines': 'the plugin is broken, but INFO config FAIL\n'.repeat(450),
  'tool tables': '[tool]\nx = [1]\n'.repeat(1200),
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
