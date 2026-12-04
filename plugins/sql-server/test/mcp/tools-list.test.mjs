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
});
