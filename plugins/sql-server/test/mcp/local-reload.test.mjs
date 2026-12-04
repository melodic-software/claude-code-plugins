// test-scope: plugins/sql-server/.claude-plugin/plugin.json
// test-scope: plugins/sql-server/skills/**
import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, it } from 'node:test';
import { READER, WRITER, code, startMain } from './main-harness.mjs';

const projectDir = mkdtempSync(join(tmpdir(), 'sql-server-local-reload-'));
after(() => rmSync(projectDir, { recursive: true, force: true }));

/** alpha on loopback with writes on; local true by default, with reads unchecked and the login sent without TLS. */
const config = (alpha = {}) => ({
  schemaVersion: 1,
  environments: {
    alpha: {
      server: 'localhost',
      databases: ['app'],
      auth: READER,
      expect: { serverName: 'ALPHA' },
      write: { auth: WRITER, mode: 'approve' },
      local: true,
      read: { validate: false },
      connection: { encrypt: 'optional' },
      ...alpha,
    },
  },
});
/** The same environment declared not local, so none of the local-only relaxations may stay. */
const notLocal = () => config({ local: false, read: { validate: true }, connection: { encrypt: 'mandatory' } });

const start = (initial) => startMain({ config: initial, configPath: join(projectDir, '..', 'local-reload-config.json'), projectDir, environments: ['alpha'], flags: ['--write', '--no-approval'] });
const WRITE = { sql: 'DELETE FROM t WHERE id = 1', expectedRows: 1, database: 'app' };
const UNCHECKED = 'DELETE FROM t';

describe('local true to false on reload (ADR 0086 amendment J)', () => {
  it('applies on the next call: an unapproved write is refused before connecting, and reads run with the reject list on', async () => {
    const s = start(config());
    assert.equal(code(await s.call('query', { sql: UNCHECKED })), 'ok', 'with read.validate false in force the read is sent unchecked');
    assert.ok(s.statements().includes(UNCHECKED));
    s.source.set(notLocal());
    const sentBefore = s.statements().length;
    const connectsBefore = s.fake.connects();
    const refused = await s.call('write', WRITE);
    assert.equal(code(refused), 'write-not-opted-in');
    assert.match(refused.content[0].text, /does not declare local true, so a registration started with --no-approval takes no writes/);
    assert.equal(s.fake.connects(), connectsBefore, 'the refused write opened no connection');
    assert.equal(s.statements().length, sentBefore, 'the refused write sent nothing');
    assert.equal(code(await s.call('query', { sql: UNCHECKED })), 'statement-refused', 'the reject list is back on');
    assert.equal(code(await s.call('query', { sql: 'SELECT n FROM t' })), 'ok');
    const [described] = JSON.parse((await s.call('describe_environments')).content[0].text).environments;
    assert.deepEqual([described.local, described.read.validate, described.connection.encrypt], [false, true, 'mandatory']);
    await s.stop();
  });

  it('applies on the next call to the script tools: an unapproved script_dry_run is refused before connecting', async () => {
    const scripted = (alpha = {}) => config({ scripts: { mode: 'approve' }, ...alpha });
    const s = start(scripted());
    s.source.set(scripted({ local: false, read: { validate: true }, connection: { encrypt: 'mandatory' } }));
    const sentBefore = s.statements().length;
    const connectsBefore = s.fake.connects();
    const refused = await s.call('script_dry_run', { scriptText: 'UPDATE dbo.t SET a = 1;', database: 'app' });
    assert.equal(code(refused), 'write-not-opted-in');
    assert.match(refused.content[0].text, /does not declare local true, so a registration started with --no-approval takes no writes/);
    assert.equal(s.fake.connects(), connectsBefore, 'the refused script opened no connection');
    assert.equal(s.statements().length, sentBefore, 'the refused script sent nothing');
    await s.stop();
  });

  it('holds local false to true until restart: the environment keeps the rules of a non-local one', async () => {
    const s = start(notLocal());
    assert.equal(code(await s.call('write', WRITE)), 'audit-unavailable');
    s.source.set({ ...notLocal(), environments: { alpha: { ...notLocal().environments.alpha, local: true } } });
    const held = await s.call('write', WRITE);
    assert.equal(code(held), 'audit-unavailable');
    assert.deepEqual(held.structuredContent.pendingWidening, ['/environments/alpha/local']);
    assert.equal(s.statements().filter((sql) => sql.includes('DELETE')).length, 0);
    await s.stop();
  });
});
