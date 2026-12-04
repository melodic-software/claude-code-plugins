// test-scope: plugins/sql-server/.claude-plugin/plugin.json
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import * as defaults from '../../src/kernel/config/defaults.mjs';
import { createServer } from '../../src/main.mjs';

async function listedTools() {
  const server = createServer({ state: { environments: new Map() } });
  return (await server.handle({ jsonrpc: '2.0', id: 1, method: 'tools/list' })).result.tools;
}

function descriptions(node, at) {
  if (typeof node !== 'object' || node === null) return [];
  return Object.entries(node).flatMap(([key, value]) => {
    const path = `${at}/${key}`;
    if ((key === 'description' || key === 'title') && typeof value === 'string') return [{ path, text: value }];
    return descriptions(value, path);
  });
}

const defaultNumbers = Object.values(defaults)
  .flatMap((value) => (typeof value === 'object' && value !== null ? Object.values(value) : [value]))
  .filter((value) => typeof value === 'number');

const spellings = (value) => [value, ...(value % 1000 === 0 ? [value / 1000] : [])].map(String);

const numbersIn = (text) => [...text.matchAll(/\d[\d,]*/g)].map(([match]) => match.replaceAll(',', ''));

describe('tool and schema descriptions in tools/list', () => {
  it('state no default from the defaults module, in milliseconds, seconds or with thousands separators', async () => {
    const found = descriptions(await listedTools(), '').flatMap(({ path, text }) =>
      numbersIn(text)
        .filter((number) => defaultNumbers.some((value) => spellings(value).includes(number)))
        .map((number) => `${path}: ${number}`),
    );
    assert.deepEqual(found, []);
  });

  it('are read from every tool, and checked against the defaults module', async () => {
    assert.equal((await listedTools()).length, 10);
    assert.ok(defaultNumbers.includes(defaults.DEFAULT_LIMITS.rowCap));
    assert.ok(defaultNumbers.includes(defaults.DEFAULT_LIMITS.requestTimeoutMs));
  });
});
