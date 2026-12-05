// test-scope: plugins/sql-server/.claude-plugin/plugin.json
// test-scope: plugins/sql-server/skills/**
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { PassThrough } from 'node:stream';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { loadSkillCatalog } from '../../src/features/skills/catalog.mjs';
import { bindRegistration } from '../../src/kernel/config/registration.mjs';
import { createRedactor } from '../../src/kernel/policy/redactor.mjs';
import { createServer } from '../../src/main.mjs';
import { ERROR_CODES, PROTOCOL_VERSION, serveStdio } from '../../src/mcp/server.mjs';

const FIXTURE_ROOT = fileURLToPath(new URL('../fixtures/skills/served/', import.meta.url));
const PLUGIN_SKILLS = fileURLToPath(new URL('../../skills/', import.meta.url));
const modernMeta = { 'io.modelcontextprotocol/protocolVersion': PROTOCOL_VERSION, 'io.modelcontextprotocol/clientCapabilities': {} };
const sha256 = (bytes) => `sha256:${createHash('sha256').update(bytes).digest('hex')}`;

/** Every file under the fixture root, as POSIX paths relative to it, read straight off disk. */
function filesOnDisk(dir, prefix = '') {
  return readdirSync(dir, { withFileTypes: true }).flatMap((entry) =>
    entry.isDirectory() ? filesOnDisk(join(dir, entry.name), `${prefix}${entry.name}/`) : [`${prefix}${entry.name}`],
  );
}
const fileOf = (uri) => join(FIXTURE_ROOT, ...uri.slice('skill://'.length).split('/'));

/** Runs requests over serveStdio against one server and returns the responses in request order. */
async function exchange(server, requests) {
  const input = new PassThrough();
  const output = new PassThrough();
  const chunks = [];
  output.on('data', (chunk) => chunks.push(chunk));
  const done = serveStdio(server, { input, output });
  requests.forEach(({ method, params = {}, modern = true }, id) => {
    input.write(`${JSON.stringify({ jsonrpc: '2.0', id, method, params: modern ? { ...params, _meta: modernMeta } : params })}\n`);
  });
  input.end();
  await done;
  await new Promise((resolve) => setImmediate(resolve));
  const byId = new Map(Buffer.concat(chunks).toString('utf8').trimEnd().split('\n').map((line) => {
    const response = JSON.parse(line);
    return [response.id, response];
  }));
  return requests.map((_, id) => byId.get(id));
}

const fixtureServer = (state = { environments: new Map() }) => createServer({ state, skills: loadSkillCatalog(FIXTURE_ROOT) });

describe('skill resources over stdio', () => {
  it('list one skill:// resource per fixture skill file', async () => {
    const onDisk = filesOnDisk(FIXTURE_ROOT);
    assert.ok(onDisk.length >= 1);
    const [response] = await exchange(fixtureServer(), [{ method: 'resources/list' }]);
    const uris = response.result.resources.map((resource) => resource.uri);
    assert.deepEqual([...uris].sort(), onDisk.map((path) => `skill://${path}`).sort());
    for (const resource of response.result.resources) assert.equal(resource.mimeType, 'text/markdown');
    assert.equal(Object.hasOwn(response.result, 'nextCursor'), false);
  });

  it('read each skill resource as its file text, byte for byte', async () => {
    const [list] = await exchange(fixtureServer(), [{ method: 'resources/list' }]);
    const uris = list.result.resources.map((resource) => resource.uri);
    assert.ok(uris.length > 0);
    const reads = await exchange(fixtureServer(), uris.map((uri) => ({ method: 'resources/read', params: { uri } })));
    assert.equal(reads.length, uris.length);
    reads.forEach((response, i) => {
      assert.deepEqual(response.result.contents, [{ uri: uris[i], mimeType: 'text/markdown', text: readFileSync(fileOf(uris[i]), 'utf8') }]);
      assert.deepEqual(Buffer.from(response.result.contents[0].text, 'utf8'), readFileSync(fileOf(uris[i])));
    });
  });

  it('list skills whose digests and sizes match the text resources/read returns, named for their last path segment', async () => {
    const [list] = await exchange(fixtureServer(), [{ method: 'skills/list' }]);
    const { skills } = list.result;
    assert.ok(skills.length >= 1);
    for (const skill of skills) {
      assert.equal(skill.uri.split('/').at(-2), skill.frontmatter.name);
      assert.ok(skill.resources.some((resource) => resource.uri === skill.uri), 'the resources include SKILL.md');
      const reads = await exchange(fixtureServer(), skill.resources.map(({ uri }) => ({ method: 'resources/read', params: { uri } })));
      reads.forEach((response, i) => {
        const bytes = Buffer.from(response.result.contents[0].text, 'utf8');
        assert.equal(skill.resources[i].digest, sha256(bytes));
        assert.equal(skill.resources[i].size, bytes.length);
      });
    }
  });

  it('get a known skill as its skills/list entry, and refuse an unknown skill URI', async () => {
    const [list, known, unknown, file] = await exchange(fixtureServer(), [
      { method: 'skills/list' },
      { method: 'skills/get', params: { uri: 'skill://alpha-guide/SKILL.md' } },
      { method: 'skills/get', params: { uri: 'skill://gamma-notes/SKILL.md' } },
      { method: 'skills/get', params: { uri: 'skill://alpha-guide/reference/notes.md' } },
    ]);
    assert.deepEqual(known.result.skill, list.result.skills.find((skill) => skill.uri === 'skill://alpha-guide/SKILL.md'));
    assert.equal(unknown.error.code, ERROR_CODES.invalidParams);
    assert.equal(file.error.code, ERROR_CODES.invalidParams);
  });

  it('refuse a skill URI read that is unserved or malformed: invalid params in 2026-07-28, resource not found in 2025-11-25', async () => {
    const uris = [
      'skill://../x',
      'skill://alpha-guide/../beta-tips/SKILL.md',
      '/etc/passwd',
      'C:\\Windows\\win.ini',
      'file:///etc/passwd',
      'skill://alpha-guide/%2e%2e/beta-tips/SKILL.md',
      'skill://alpha-guide/reference%2Fnotes.md',
      'skill://alpha-guide\\SKILL.md',
      'skill://alpha-guide/missing.md',
      42,
      null,
      { uri: 'skill://alpha-guide/SKILL.md' },
    ];
    for (const modern of [true, false]) {
      const responses = await exchange(fixtureServer(), uris.map((uri) => ({ method: 'resources/read', params: { uri }, modern })));
      assert.equal(responses.length, uris.length);
      responses.forEach((response, i) => {
        assert.equal(response.result, undefined, JSON.stringify(uris[i]));
        assert.equal(response.error.code, modern ? ERROR_CODES.invalidParams : ERROR_CODES.resourceNotFound, JSON.stringify(uris[i]));
      });
    }
  });

  it('answer skills/list and skills/get on a 2025-11-25 request with method not found', async () => {
    const responses = await exchange(fixtureServer(), [
      { method: 'skills/list', modern: false },
      { method: 'skills/get', params: { uri: 'skill://alpha-guide/SKILL.md' }, modern: false },
    ]);
    assert.equal(responses.length, 2);
    for (const response of responses) assert.equal(response.error.code, ERROR_CODES.methodNotFound);
  });

  it('list no resource template', async () => {
    const [response] = await exchange(fixtureServer(), [{ method: 'resources/templates/list' }]);
    assert.deepEqual(response.result.resourceTemplates, []);
  });
});

describe('the lists every registration serves', () => {
  const reader = { type: 'sql-login', user: { env: 'TEST_READER_USER' }, password: { env: 'TEST_READER_PASSWORD' } };
  const writer = { type: 'sql-login', user: { env: 'TEST_WRITER_USER' }, password: { env: 'TEST_WRITER_PASSWORD' } };
  const config = {
    environments: {
      alpha: { server: 'localhost', databases: ['app'], auth: reader, write: { auth: writer } },
      beta: { server: 'localhost', databases: ['shop_*'], auth: reader },
    },
  };
  const served = (name, write) => [name, { binding: bindRegistration(config, name, { write }), executor: {} }];
  const STATES = [
    ['alpha only, without --write', { write: false, environments: new Map([served('alpha', false)]) }],
    ['beta only, without --write', { write: false, environments: new Map([served('beta', false)]) }],
    ['alpha only, with --write', { write: true, environments: new Map([served('alpha', true)]) }],
    ['an invalid config', { failure: 'no environment is served: the config is not in force', environments: new Map() }],
  ];

  async function serialized(state) {
    const server = fixtureServer(state);
    const [list] = await exchange(server, [{ method: 'skills/list' }]);
    const requests = [{ method: 'tools/list' }, { method: 'resources/list' }, { method: 'skills/list' }];
    requests.push(...list.result.skills.map(({ uri }) => ({ method: 'skills/get', params: { uri } })));
    const twice = [...requests, ...requests, ...requests.map((request) => ({ ...request, modern: false })).slice(0, 2)];
    const responses = await exchange(server, twice);
    const lines = responses.map((response) => JSON.stringify(response.result));
    assert.deepEqual(lines.slice(requests.length, 2 * requests.length), lines.slice(0, requests.length), 'identical across two calls');
    return lines;
  }

  it('are byte-identical across registrations, allow-lists, --write and an invalid config, and across calls', async () => {
    const [first, ...rest] = await Promise.all(STATES.map(([, state]) => serialized(state)));
    assert.ok(first.every((line) => line !== undefined && line.length > 2));
    rest.forEach((lines, i) => assert.deepEqual(lines, first, STATES[i + 1][0]));
  });
});

describe('the plugin tree', () => {
  it('serves at least one usage guide and never setup', () => {
    const lines = [];
    const catalog = loadSkillCatalog(PLUGIN_SKILLS, { log: (line) => lines.push(line) });
    const names = catalog.skills.map((skill) => skill.frontmatter.name);
    assert.equal(names.includes('setup'), false);
    assert.ok(names.length >= 1, `no usage skill is served from ${PLUGIN_SKILLS}; skipped: ${lines.join(' | ')}`);
    assert.deepEqual(lines, [], 'every skill directory but setup is served, and setup is skipped without a line');
  });

  it('serves text the output redactor leaves unchanged, so each digest holds on the wire', () => {
    const redactor = createRedactor();
    redactor.register('plugin-tree-sentinel-secret');
    const catalog = loadSkillCatalog(PLUGIN_SKILLS);
    assert.ok(catalog.resources.length >= 1);
    for (const { uri } of catalog.resources) {
      const { text } = catalog.read(uri);
      assert.equal(redactor.redact(text), text, uri);
    }
  });
});
