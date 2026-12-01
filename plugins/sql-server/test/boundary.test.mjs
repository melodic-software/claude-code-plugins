import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { after, describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';

const SCRIPT = fileURLToPath(new URL('../scripts/check-boundaries.mjs', import.meta.url));
const SRC = fileURLToPath(new URL('../src/', import.meta.url));

const check = (root) => {
  const run = spawnSync(process.execPath, ['--experimental-vm-modules', SCRIPT, root], { encoding: 'utf8' });
  assert.notEqual(run.status, 2, run.stderr);
  return { status: run.status, report: JSON.parse(run.stdout) };
};

const trees = [];
after(() => trees.forEach((tree) => rmSync(tree, { recursive: true, force: true })));

function tree(files) {
  const root = mkdtempSync(join(tmpdir(), 'sql-server-boundary-'));
  trees.push(root);
  for (const [path, text] of Object.entries({ 'main.mjs': '', ...files })) {
    mkdirSync(dirname(join(root, path)), { recursive: true });
    writeFileSync(join(root, path), text);
  }
  return root;
}

describe('the module boundaries of src/', () => {
  const { status, report } = check(SRC);

  it('holds no violation', () => {
    assert.deepEqual(report.violations, []);
    assert.equal(status, 0);
  });

  it('read every module and the composition root\'s adapter imports', () => {
    assert.ok(report.modules >= 20, `only ${report.modules} modules were read`);
    const adapters = report.edges.filter(({ from, to }) => from === 'main.mjs' && to.startsWith('adapters/'));
    assert.ok(adapters.length >= 3, 'main.mjs imports the driver, identity and secret adapters');
  });
});

describe('the boundary check refuses', () => {
  const cases = [
    {
      name: 'a slice importing another slice',
      files: { 'features/read/a.mjs': "import { x } from '../write/b.mjs';\nexport const y = x;\n", 'features/write/b.mjs': 'export const x = 1;\n' },
      reason: 'features/read/a.mjs imports ../write/b.mjs: a slice imports another slice',
    },
    {
      name: 'the kernel importing a slice',
      files: { 'kernel/session/k.mjs': "import '../../features/read/a.mjs';\n", 'features/read/a.mjs': '' },
      reason: 'kernel/session/k.mjs imports ../../features/read/a.mjs: the kernel imports a slice or an outer layer',
    },
    {
      name: 'a module other than main.mjs importing an adapter',
      files: { 'mcp/m.mjs': "import '../adapters/clock/system.mjs';\n", 'adapters/clock/system.mjs': '' },
      reason: 'mcp/m.mjs imports ../adapters/clock/system.mjs: only main.mjs imports an adapter',
    },
    {
      name: 'a pure module reaching a node: built-in through another module',
      files: { 'kernel/policy/p.mjs': "import './q.mjs';\n", 'kernel/policy/q.mjs': "import { readFileSync } from 'node:fs';\nexport { readFileSync };\n" },
      reason: 'kernel/policy/p.mjs is pure but reaches kernel/policy/q.mjs, which imports node:fs',
    },
    {
      name: 'a pure module naming process',
      files: { 'features/read/statement.mjs': 'export const limit = process.env.LIMIT;\n' },
      reason: 'features/read/statement.mjs is pure but reaches features/read/statement.mjs, which names process',
    },
    {
      name: 'a module imported by a value',
      files: { 'adapters/driver/d.mjs': 'export const load = (name) => import(name);\n' },
      reason: 'adapters/driver/d.mjs: imports a module named by a value',
    },
  ];

  for (const { name, files, reason } of cases) {
    it(name, () => {
      const { status, report } = check(tree(files));
      assert.equal(status, 1);
      assert.ok(report.violations.includes(reason), JSON.stringify(report.violations));
    });
  }
});
