// test-scope: plugins/sql-server/.claude-plugin/plugin.json
// test-scope: plugins/sql-server/skills/**
import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough } from 'node:stream';
import { after, describe, it } from 'node:test';
import { createFakeDriver } from '../../src/adapters/driver/fake.mjs';
import { main } from '../../src/main.mjs';

const { version } = JSON.parse(readFileSync(new URL('../../.claude-plugin/plugin.json', import.meta.url), 'utf8'));
const roots = [];
after(() => {
  for (const root of roots) rmSync(root, { recursive: true, force: true });
});

/** main run as the live copy under a data dir, against an installed plugin at installed; its describe_environments result and stderr lines. */
async function start(installed) {
  const root = mkdtempSync(join(tmpdir(), 'sql-server-copy-main-'));
  roots.push(root);
  const projectDir = join(root, 'project');
  const dataDir = join(root, 'claude', 'plugins', 'data', 'sql-server-melodic-software');
  mkdirSync(projectDir);
  mkdirSync(join(dataDir, 'server'), { recursive: true });
  writeFileSync(join(root, 'claude', 'plugins', 'installed_plugins.json'), JSON.stringify({ version: 2, plugins: { 'sql-server@melodic-software': [{ scope: 'user', version: installed }] } }));
  const configPath = join(root, 'config.json');
  writeFileSync(configPath, JSON.stringify({ schemaVersion: 1, environments: { alpha: { server: 'localhost', databases: ['app'], auth: { type: 'sql-login', user: { env: 'U' }, password: { env: 'P' } } } } }));
  const input = new PassThrough();
  const output = new PassThrough();
  const stderr = new PassThrough();
  let errText = '';
  stderr.on('data', (chunk) => (errText += chunk));
  const reply = new Promise((resolve) => {
    let buffer = '';
    output.on('data', (chunk) => {
      buffer += chunk;
      const at = buffer.indexOf('\n');
      if (at >= 0) resolve(JSON.parse(buffer.slice(0, at)).result);
    });
  });
  const running = main({
    argv: ['--config', configPath, '--environment', 'alpha', '--data-dir', dataDir],
    copyRoot: join(dataDir, 'server'),
    driver: createFakeDriver(),
    env: { U: 'u', P: 'p' },
    input,
    output,
    stderr,
    projectDir,
    ownerOnly: { protectDirectory: async () => {}, protectFile: async () => {} },
  });
  input.write(`${JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'describe_environments', arguments: {} } })}\n`);
  const result = JSON.parse((await reply).content[0].text);
  input.end();
  assert.equal(await running, 0);
  return { result, lines: errText.split('\n').filter((line) => line.includes('server-copy')), configPath };
}

describe('the server reports a copy older than the installed plugin at start', () => {
  it('names both versions and init --yes in describe_environments and logs one stderr line', async () => {
    const { result, lines, configPath } = await start('999.0.0');
    assert.equal(result.serverCopy.state, 'older');
    assert.equal(result.serverCopy.running, version);
    assert.equal(result.serverCopy.plugin, '999.0.0');
    assert.match(result.serverCopy.next, /init --yes/);
    assert.ok(result.serverCopy.next.includes(configPath));
    assert.equal(lines.length, 1);
    assert.match(lines[0], /event=server-copy-older/);
    assert.ok(lines[0].includes(`running=${version}`) && lines[0].includes('plugin=999.0.0'));
  });

  it('adds no field and logs nothing when the versions match', async () => {
    const { result, lines } = await start(version);
    assert.equal(result.serverCopy, undefined);
    assert.deepEqual(lines, []);
  });
});
