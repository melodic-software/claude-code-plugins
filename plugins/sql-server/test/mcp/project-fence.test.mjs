// test-scope: plugins/sql-server/.claude-plugin/plugin.json
// test-scope: plugins/sql-server/skills/**
import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, realpathSync, rmSync, symlinkSync, unlinkSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, it } from 'node:test';
import { READER, code, startMain } from './main-harness.mjs';

const base = realpathSync.native(mkdtempSync(join(tmpdir(), 'sql-server-fence-main-')));
after(() => rmSync(base, { recursive: true, force: true }));
const allowedRoot = join(base, 'work');
const inside = join(allowedRoot, 'repo');
const outside = join(base, 'elsewhere', 'repo');
for (const dir of [inside, outside, join(base, 'other-root'), join(base, 'third')]) mkdirSync(dir, { recursive: true });
/** A directory link: a junction on Windows, which needs no privilege, a symlink elsewhere. */
const link = (target, path) => symlinkSync(target, path, process.platform === 'win32' ? 'junction' : 'dir');
const linkedOutside = join(allowedRoot, 'link');
link(outside, linkedOutside);

const config = (top = {}, alpha = {}, beta = {}) => ({
  schemaVersion: 1,
  ...top,
  environments: {
    alpha: { server: 'alpha-db.example.test', databases: ['app'], auth: READER, ...alpha },
    beta: { server: 'beta-db.example.test', databases: ['app'], auth: READER, ...beta },
  },
});

const start = (initial, projectDir, environments) => {
  const s = startMain({ config: initial, configPath: join(base, 'config.json'), projectDir, ...(environments === undefined ? {} : { environments }) });
  return { ...s, read: (environment) => s.call('query', { sql: 'SELECT n FROM t', environment }) };
};

describe('allowedProjectRoots fences each call by the session project directory', () => {
  it('runs a call from a project inside a listed root', async () => {
    const s = start(config({ allowedProjectRoots: [allowedRoot] }), inside);
    assert.equal(code(await s.read('alpha')), 'ok');
    assert.deepEqual(await s.listed(), ['alpha', 'beta']);
    await s.stop();
  });

  it('refuses every call from a project outside the roots before any connection, naming the project and the root count only', async () => {
    const s = start(config({ allowedProjectRoots: [allowedRoot, join(base, 'other-root')] }), outside);
    const refused = await s.read('alpha');
    assert.equal(code(refused), 'project-not-allowed');
    assert.equal(refused.structuredContent.environment, 'alpha');
    assert.ok(refused.content[0].text.startsWith(`the project directory ${realpathSync.native(outside)} is not inside any of the 2 allowedProjectRoots`), refused.content[0].text);
    assert.doesNotMatch(refused.content[0].text, /other-root/);
    for (const [name, args] of [
      ['list_objects', { environment: 'beta' }],
      ['describe_object', { environment: 'beta', name: 't' }],
      ['query', { sql: 'SELECT 1 AS n', environment: 'alpha', database: 'not-listed' }],
    ]) assert.equal(code(await s.call(name, args)), 'project-not-allowed', name);
    assert.deepEqual(await s.listed(), [], 'describe_environments lists no environment the project is fenced from');
    assert.equal(s.fake.connects(), 0);
    assert.equal(s.fake.sends(), 0);
    await s.stop();
  });

  it('resolves a project directory reached through a link inside a root to where it points, outside', async () => {
    const s = start(config({ allowedProjectRoots: [allowedRoot] }), linkedOutside);
    assert.equal(code(await s.read('alpha')), 'project-not-allowed');
    assert.equal(s.fake.connects(), 0);
    await s.stop();
  });

  it("lets an environment's own list replace the top-level one, and leaves an environment with neither unfenced", async () => {
    const s = start(config({ allowedProjectRoots: [join(base, 'elsewhere')] }, { allowedProjectRoots: [allowedRoot] }), inside);
    assert.equal(code(await s.read('alpha')), 'ok');
    assert.equal(code(await s.read('beta')), 'project-not-allowed');
    assert.deepEqual(await s.listed(), ['alpha']);
    await s.stop();
    const unfenced = start(config({}, { allowedProjectRoots: [allowedRoot] }), outside);
    assert.equal(code(await unfenced.read('alpha')), 'project-not-allowed');
    assert.equal(code(await unfenced.read('beta')), 'ok');
    await unfenced.stop();
  });

  it('refuses apply_config while any environment of the config in force fences the project, served or not', async () => {
    const s = start(config({}, {}, { allowedProjectRoots: [allowedRoot] }), outside, ['alpha']);
    assert.equal(code(await s.read('alpha')), 'ok');
    const fingerprint = JSON.parse((await s.call('describe_environments')).content[0].text).fingerprint;
    const applied = await s.call('apply_config', { configText: JSON.stringify(config()), expectedFingerprint: fingerprint });
    assert.equal(code(applied), 'project-not-allowed', applied.content[0].text);
    assert.equal(s.source.counts.replaces, 0);
    await s.stop();
  });

  it('refuses apply_config when an unserved environment takes the top-level list that fences the project', async () => {
    const s = start(config({ allowedProjectRoots: [allowedRoot] }, { allowedProjectRoots: [join(base, 'elsewhere')] }), outside, ['alpha']);
    assert.equal(code(await s.read('alpha')), 'ok');
    const fingerprint = JSON.parse((await s.call('describe_environments')).content[0].text).fingerprint;
    const applied = await s.call('apply_config', { configText: JSON.stringify(config()), expectedFingerprint: fingerprint });
    assert.equal(code(applied), 'project-not-allowed', applied.content[0].text);
    assert.equal(s.source.counts.replaces, 0);
    await s.stop();
  });

  it('with no valid config in force, refuses apply_config of a config that fences the project as project-not-allowed, and one that does not as widening', async () => {
    const s = start('{ "schemaVersion": 1, ', outside);
    const { fingerprint } = (await s.call('describe_environments')).structuredContent.configInvalid;
    const fencing = await s.call('apply_config', { configText: JSON.stringify(config({}, {}, { allowedProjectRoots: [allowedRoot] })), expectedFingerprint: fingerprint });
    assert.equal(code(fencing), 'project-not-allowed', fencing.content[0].text);
    assert.equal(s.source.counts.replaces, 0);
    const holding = await s.call('apply_config', { configText: JSON.stringify(config({ allowedProjectRoots: [join(base, 'elsewhere')] })), expectedFingerprint: fingerprint });
    assert.equal(code(holding), 'config-widening', holding.content[0].text);
    assert.equal(s.source.counts.replaces, 0);
    await s.stop();
  });

  it('resolves each root once per config generation: a root link repointed after load changes nothing until a reload applies', async () => {
    const rootLink = join(base, 'root-link');
    link(join(base, 'elsewhere'), rootLink);
    const s = start(config({}, { allowedProjectRoots: [rootLink, join(base, 'other-root')] }), inside);
    assert.equal(code(await s.read('alpha')), 'project-not-allowed');
    unlinkSync(rootLink);
    link(allowedRoot, rootLink);
    assert.equal(code(await s.read('alpha')), 'project-not-allowed', 'the root keeps the place it resolved to at load');
    s.source.set(config({}, { allowedProjectRoots: [rootLink] }));
    assert.equal(code(await s.read('alpha')), 'ok', 'a reload that applies resolves the root again');
    assert.equal(s.fake.connects(), 1);
    await s.stop();
  });

  it('keeps a root that did not resolve at load as its path text: the other roots still admit calls', async () => {
    const s = start(config({}, { allowedProjectRoots: [join(base, 'never'), allowedRoot] }), inside);
    assert.equal(code(await s.read('alpha')), 'ok');
    await s.stop();
  });

  it('admits a project created under a root that did not resolve at load, without a reload, and never names that root', async () => {
    const later = join(base, 'later');
    const s = start(config({}, { allowedProjectRoots: [later, join(base, 'never')] }), join(later, 'repo'));
    const refused = await s.read('alpha');
    assert.equal(code(refused), 'project-not-allowed', 'a project directory that does not exist yet is outside every root');
    assert.doesNotMatch(refused.content[0].text, /never/, 'the refusal names the project directory, never a root');
    mkdirSync(join(later, 'repo'), { recursive: true });
    assert.equal(code(await s.read('alpha')), 'ok');
    assert.equal(code(await s.read('beta')), 'ok');
    await s.stop();
  });

  it('refuses apply_config while the project is fenced from any served environment', async () => {
    const s = start(config({}, { allowedProjectRoots: [allowedRoot] }), outside);
    const fingerprint = JSON.parse((await s.call('describe_environments')).content[0].text).fingerprint;
    const applied = await s.call('apply_config', { configText: JSON.stringify(config()), expectedFingerprint: fingerprint });
    assert.equal(code(applied), 'project-not-allowed');
    assert.equal(s.source.counts.replaces, 0);
    await s.stop();
  });

  it('applies a narrowing reload on the next call (adding the key, dropping a root) and holds a widening one (adding a root, removing the key) until restart', async () => {
    const s = start(config(), outside);
    assert.equal(code(await s.read('alpha')), 'ok');
    s.source.set(config({ allowedProjectRoots: [allowedRoot, join(base, 'elsewhere')] }));
    assert.equal(code(await s.read('alpha')), 'ok', 'a fence that holds the project applies and allows it');
    s.source.set(config({ allowedProjectRoots: [allowedRoot] }));
    assert.equal(code(await s.read('alpha')), 'project-not-allowed', 'dropping the root that held the project applies on the next call');
    s.source.set(config({ allowedProjectRoots: [allowedRoot, join(base, 'elsewhere')] }));
    const held = await s.read('alpha');
    assert.equal(code(held), 'project-not-allowed', 'adding a root waits for restart');
    assert.ok(held.structuredContent.pendingWidening.includes('/allowedProjectRoots'));
    s.source.set(config());
    assert.equal(code(await s.read('alpha')), 'project-not-allowed', 'removing the key waits for restart');
    assert.equal(s.fake.connects(), 1);
    await s.stop();
  });

  it('holds a per-environment list that replaces a root with another, and applies one that only drops roots', async () => {
    const s = start(config({}, { allowedProjectRoots: [allowedRoot, join(base, 'elsewhere')] }), inside);
    s.source.set(config({}, { allowedProjectRoots: [join(base, 'elsewhere'), join(base, 'third')] }));
    assert.equal(code(await s.read('alpha')), 'ok', 'a list that adds and drops waits whole');
    s.source.set(config({}, { allowedProjectRoots: [join(base, 'elsewhere')] }));
    assert.equal(code(await s.read('alpha')), 'project-not-allowed');
    await s.stop();
  });
});
