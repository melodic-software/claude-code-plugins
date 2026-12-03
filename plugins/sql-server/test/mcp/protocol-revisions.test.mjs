// test-scope: plugins/sql-server/.claude-plugin/plugin.json
// test-scope: plugins/sql-server/test/fixtures/skills/served/**
import assert from 'node:assert/strict';
import { PassThrough } from 'node:stream';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { loadSkillCatalog } from '../../src/features/skills/catalog.mjs';
import { createServer } from '../../src/main.mjs';
import { CACHE_HINTS, LEGACY_PROTOCOL_VERSION, PROTOCOL_VERSION, serveStdio } from '../../src/mcp/server.mjs';

const modernMeta = { 'io.modelcontextprotocol/protocolVersion': PROTOCOL_VERSION, 'io.modelcontextprotocol/clientCapabilities': {} };
const skills = loadSkillCatalog(fileURLToPath(new URL('../fixtures/skills/served/', import.meta.url)));
const SKILL_URI = 'skill://alpha-guide/SKILL.md';

function setup() {
  const server = createServer({ state: { environments: new Map() }, skills });
  let nextId = 1;
  const request = (method, params = {}, { modern = true } = {}) =>
    server.handle({ jsonrpc: '2.0', id: nextId++, method, params: modern ? { ...params, _meta: modernMeta } : params });
  return { request };
}

/** Sends each message as one stdio line and returns the responses keyed by id. */
async function overStdio(messages) {
  const server = createServer({ state: { environments: new Map() }, skills });
  const input = new PassThrough();
  const output = new PassThrough();
  const chunks = [];
  output.on('data', (chunk) => chunks.push(chunk));
  const done = serveStdio(server, { input, output });
  for (const message of messages) input.write(`${JSON.stringify({ jsonrpc: '2.0', ...message })}\n`);
  input.end();
  await done;
  await new Promise((resolve) => setImmediate(resolve));
  const responses = Buffer.concat(chunks).toString('utf8').trimEnd().split('\n').map((line) => JSON.parse(line));
  return new Map(responses.map((response) => [response.id, response]));
}

const CACHEABLE = [
  ['server/discover', {}],
  ['tools/list', {}],
  ['resources/list', {}],
  ['resources/templates/list', {}],
  ['resources/read', { uri: SKILL_URI }],
  ['skills/list', {}],
  ['skills/get', { uri: SKILL_URI }],
];

describe('cache hints', () => {
  it('are one public scope and one positive ttlMs constant', () => {
    assert.equal(CACHE_HINTS.cacheScope, 'public');
    assert.ok(Number.isInteger(CACHE_HINTS.ttlMs) && CACHE_HINTS.ttlMs > 0, `got ${CACHE_HINTS.ttlMs}`);
    assert.equal(Object.isFrozen(CACHE_HINTS), true);
  });

  for (const [method, params] of CACHEABLE) {
    it(`ride on the 2026-07-28 ${method} result`, async () => {
      const { result, error } = await setup().request(method, params);
      assert.equal(error, undefined, JSON.stringify(error));
      assert.equal(result.resultType, 'complete');
      assert.equal(result.cacheScope, 'public');
      assert.equal(result.ttlMs, CACHE_HINTS.ttlMs);
    });
  }

  for (const [method, params] of CACHEABLE.filter(([method]) => ['tools/list', 'resources/list', 'resources/templates/list', 'resources/read'].includes(method))) {
    it(`stay off the 2025-11-25 ${method} result`, async () => {
      const { result, error } = await setup().request(method, params, { modern: false });
      assert.equal(error, undefined, JSON.stringify(error));
      assert.equal(Object.hasOwn(result, 'ttlMs'), false);
      assert.equal(Object.hasOwn(result, 'cacheScope'), false);
    });
  }

  it('stay off results that are not cacheable', async () => {
    const { result } = await setup().request('ping');
    assert.deepEqual(Object.keys(result).sort(), ['_meta', 'resultType']);
  });
});

describe('protocol revisions', () => {
  it('serve one revision-independent tools/list over stdio, identical across calls', async () => {
    const byId = await overStdio([
      { id: 1, method: 'initialize', params: { protocolVersion: LEGACY_PROTOCOL_VERSION, capabilities: {}, clientInfo: { name: 'probe', version: '0' } } },
      { method: 'notifications/initialized' },
      { id: 2, method: 'tools/list' },
      { id: 3, method: 'tools/list', params: { _meta: modernMeta } },
      { id: 4, method: 'tools/list' },
      { id: 5, method: 'tools/list', params: { _meta: modernMeta } },
    ]);
    assert.equal(byId.get(1).result.protocolVersion, LEGACY_PROTOCOL_VERSION);
    const lists = [2, 3, 4, 5].map((id) => byId.get(id).result.tools);
    assert.ok(lists[0].length > 0);
    for (const list of lists.slice(1)) assert.deepEqual(list, lists[0]);
    assert.equal(byId.get(3).result.resultType, 'complete');
    assert.equal(byId.get(2).result.resultType, undefined);
  });

  it('answer server/discover sent as the first line, before any initialize', async () => {
    const byId = await overStdio([{ id: 'probe', method: 'server/discover', params: { _meta: modernMeta } }]);
    const { result } = byId.get('probe');
    assert.equal(result.resultType, 'complete');
    assert.deepEqual(result.supportedVersions, [PROTOCOL_VERSION]);
  });

  it('answer server/discover with a result or a JSON-RPC error for any _meta shape, and keep serving', async () => {
    const shapes = [
      undefined,
      null,
      [],
      'text',
      {},
      { 'io.modelcontextprotocol/protocolVersion': PROTOCOL_VERSION },
      { 'io.modelcontextprotocol/protocolVersion': LEGACY_PROTOCOL_VERSION, 'io.modelcontextprotocol/clientCapabilities': {} },
      { 'io.modelcontextprotocol/protocolVersion': 20260728, 'io.modelcontextprotocol/clientCapabilities': {} },
      { 'io.modelcontextprotocol/protocolVersion': { nested: true }, 'io.modelcontextprotocol/clientCapabilities': null },
    ];
    const messages = shapes.map((_meta, id) => ({ id, method: 'server/discover', params: _meta === undefined ? {} : { _meta } }));
    messages.push({ id: 'after', method: 'tools/list', params: { _meta: modernMeta } });
    const byId = await overStdio(messages);
    for (const [id] of shapes.entries()) {
      const response = byId.get(id);
      assert.ok(response !== undefined, `no answer for shape ${id}`);
      assert.ok((response.result === undefined) !== (response.error === undefined), `shape ${id}: ${JSON.stringify(response)}`);
      if (response.error) assert.equal(Number.isInteger(response.error.code), true);
    }
    assert.ok(byId.get('after').result.tools.length > 0);
  });
});
