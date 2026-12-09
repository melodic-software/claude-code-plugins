// test-scope: plugins/sql-server/.claude-plugin/plugin.json
import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, it } from 'node:test';
import { serverCopyNotice } from '../../src/adapters/plugin/server-copy.mjs';

const roots = [];
after(() => {
  for (const root of roots) rmSync(root, { recursive: true, force: true });
});

const writeJson = (path, value) => {
  mkdirSync(join(path, '..'), { recursive: true });
  writeFileSync(path, JSON.stringify(value));
};

/** A config dir holding installed_plugins.json and the plugin's data dir with a live copy. */
function layout({ records = [{ scope: 'user', version: '0.10.0' }], previous } = {}) {
  const config = mkdtempSync(join(tmpdir(), 'sql-server-copy-'));
  roots.push(config);
  const dataDir = join(config, 'plugins', 'data', 'sql-server-melodic-software');
  const copyRoot = join(dataDir, 'server');
  mkdirSync(copyRoot, { recursive: true });
  if (records !== null) writeJson(join(config, 'plugins', 'installed_plugins.json'), { version: 2, plugins: { 'sql-server@melodic-software': records, 'other@melodic-software': [{ scope: 'user', version: '9.9.9' }] } });
  if (previous !== undefined) writeJson(join(`${copyRoot}.previous`, '.claude-plugin', 'plugin.json'), { version: previous });
  return { dataDir, copyRoot, configPath: join(config, 'sql-server.json') };
}

describe('serverCopyNotice compares the running copy with the installed plugin', () => {
  it('says nothing when the copy matches the installed plugin', () => {
    assert.equal(serverCopyNotice({ ...layout(), runningVersion: '0.10.0' }), undefined);
  });

  it('names both versions and the init --yes command when the copy is older', () => {
    const given = layout();
    const notice = serverCopyNotice({ ...given, runningVersion: '0.9.2' });
    assert.equal(notice.state, 'older');
    assert.equal(notice.running, '0.9.2');
    assert.equal(notice.plugin, '0.10.0');
    assert.match(notice.next, /init --yes/);
    assert.ok(notice.next.includes(given.configPath));
  });

  it('compares versions numerically, not as text', () => {
    assert.equal(serverCopyNotice({ ...layout({ records: [{ scope: 'user', version: '0.10.0' }] }), runningVersion: '0.9.10' }).state, 'older');
    assert.equal(serverCopyNotice({ ...layout({ records: [{ scope: 'user', version: '0.9.10' }] }), runningVersion: '0.10.0' }).state, 'newer');
  });

  it('reports a copy with no version as no-version', () => {
    const notice = serverCopyNotice({ ...layout(), runningVersion: undefined });
    assert.equal(notice.state, 'no-version');
    assert.equal(notice.plugin, '0.10.0');
    assert.match(notice.next, /init --yes/);
  });

  it('reports a rollback as a rollback, not as stale', () => {
    const notice = serverCopyNotice({ ...layout({ previous: '0.10.0' }), runningVersion: '0.9.2' });
    assert.equal(notice.state, 'rolled-back');
    assert.equal(notice.running, '0.9.2');
    assert.equal(notice.plugin, '0.10.0');
    assert.doesNotMatch(notice.next, /init --yes/);
  });

  it('prefers the user-scope record over a project pin', () => {
    const records = [
      { scope: 'project', version: '0.8.0', projectPath: '/repo' },
      { scope: 'user', version: '0.10.0' },
    ];
    assert.equal(serverCopyNotice({ ...layout({ records }), runningVersion: '0.10.0' }), undefined);
  });

  it('says nothing when no installed version can be read', () => {
    assert.equal(serverCopyNotice({ ...layout({ records: null }), runningVersion: '0.9.2' }), undefined);
    assert.equal(serverCopyNotice({ ...layout({ records: [{ scope: 'user' }] }), runningVersion: '0.9.2' }), undefined);
  });

  it('says nothing when the server does not run from the data dir copy, or there is no data dir', () => {
    const given = layout();
    assert.equal(serverCopyNotice({ ...given, copyRoot: join(given.dataDir, '..', 'elsewhere'), runningVersion: '0.9.2' }), undefined);
    assert.equal(serverCopyNotice({ ...given, dataDir: undefined, runningVersion: '0.9.2' }), undefined);
  });
});
