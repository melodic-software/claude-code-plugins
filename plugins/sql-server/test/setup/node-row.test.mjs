// test-scope: plugins/sql-server/package.json
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { nodeRow, nodeVersionOf } from '../../skills/setup/scripts/node-row.mjs';

const NODE = '/opt/node-22/bin/node';

describe('the node row names the node path, its version and the engines floor', () => {
  it('passes 22.20.0 against >=22.20', () => {
    const row = nodeRow({ execPath: NODE, version: '22.20.0', engines: '>=22.20' });
    assert.equal(row.status, 'PASS');
    assert.equal(row.item, 'node');
    assert.ok(row.detail.includes(NODE), row.detail);
    assert.ok(row.detail.includes('22.20.0'), row.detail);
    assert.ok(row.detail.includes('>=22.20'), row.detail);
  });

  it('fails 22.19.9 against >=22.20', () => {
    const row = nodeRow({ execPath: NODE, version: '22.19.9', engines: '>=22.20' });
    assert.equal(row.status, 'FAIL');
    assert.ok(row.detail.includes(NODE), row.detail);
    assert.ok(row.detail.includes('22.19.9'), row.detail);
    assert.ok(row.detail.includes('>=22.20'), row.detail);
  });

  it('defaults to the running node and the floor in the plugin package.json', () => {
    const engines = JSON.parse(readFileSync(new URL('../../package.json', import.meta.url), 'utf8')).engines.node;
    const row = nodeRow();
    assert.ok(row.detail.includes(process.execPath), row.detail);
    assert.ok(row.detail.includes(process.versions.node), row.detail);
    assert.ok(row.detail.includes(engines), row.detail);
  });
});

describe('nodeVersionOf reports the version a node binary prints', () => {
  it('parses v24.21.0 from the --version output', () => {
    const calls = [];
    const run = (file, args) => {
      calls.push([file, args]);
      return { status: 0, stdout: 'v24.21.0\n', stderr: '' };
    };
    assert.deepEqual(nodeVersionOf(NODE, { run }), { ok: true, version: '24.21.0' });
    assert.deepEqual(calls, [[NODE, ['--version']]]);
  });

  it('refuses output that holds no version', () => {
    const result = nodeVersionOf(NODE, { run: () => ({ status: 0, stdout: 'hello\n', stderr: '' }) });
    assert.equal(result.ok, false);
    assert.ok(result.reason.includes(NODE), result.reason);
  });

  it('refuses a binary that exits non-zero, naming the exit status', () => {
    const result = nodeVersionOf(NODE, { run: () => ({ status: 3, stdout: 'v24.21.0\n', stderr: '' }) });
    assert.equal(result.ok, false);
    assert.match(result.reason, /status 3/);
  });
});
