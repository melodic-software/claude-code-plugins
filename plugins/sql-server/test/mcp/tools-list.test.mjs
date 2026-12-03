// test-scope: plugins/sql-server/.claude-plugin/plugin.json
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { createServer } from '../../src/main.mjs';

const pinned = JSON.parse(readFileSync(new URL('../fixtures/tools-list.json', import.meta.url), 'utf8'));

describe('tools/list', () => {
  it('serializes byte for byte as the pinned tools list', async () => {
    const server = createServer({ state: { environments: new Map() } });
    const { result } = await server.handle({ jsonrpc: '2.0', id: 1, method: 'tools/list' });
    assert.equal(JSON.stringify(result.tools), JSON.stringify(pinned));
  });

  // S139: the list costs no more than the 15,683-byte baseline and does not grow with the environment count.
  it('is byte-identical under one, two and five environments, within the S139 byte baseline', async () => {
    const lists = [];
    for (const count of [1, 2, 5]) {
      const environments = new Map(Array.from({ length: count }, (_, i) => [`env-${i}`, {}]));
      const { result } = await createServer({ state: { environments } }).handle({ jsonrpc: '2.0', id: 1, method: 'tools/list' });
      lists.push(JSON.stringify(result));
    }
    assert.equal(new Set(lists).size, 1);
    assert.ok(Buffer.byteLength(JSON.stringify(pinned)) <= 15_683, `${Buffer.byteLength(JSON.stringify(pinned))} bytes`);
    assert.equal(pinned.length, 9);
  });
});
