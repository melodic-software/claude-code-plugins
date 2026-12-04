// test-scope: plugins/sql-server/.claude-plugin/plugin.json
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { MAX_RESULT_CHARS } from '../../src/kernel/config/defaults.mjs';
import { MAX_RESULT_SIZE_CHARS, REQUIRES_USER_INTERACTION } from '../../src/kernel/policy/tool-registry.mjs';
import { createServer } from '../../src/main.mjs';
import { LEGACY_PROTOCOL_VERSION, PROTOCOL_VERSION } from '../../src/mcp/server.mjs';

const modernMeta = { 'io.modelcontextprotocol/protocolVersion': PROTOCOL_VERSION, 'io.modelcontextprotocol/clientCapabilities': {} };
// The hard ceiling Claude Code applies to the value: https://code.claude.com/docs/en/mcp#raise-the-limit-for-a-specific-tool
const RESULT_SIZE_CEILING = 500_000;
const LARGE_RESULT_TOOLS = ['query', 'list_objects', 'describe_object'];

async function listed(state = { environments: new Map() }, { modern = true } = {}) {
  const server = createServer({ state });
  const { result } = await server.handle({ jsonrpc: '2.0', id: 1, method: 'tools/list', params: modern ? { _meta: modernMeta } : {} });
  return result.tools;
}
const byName = (tools) => new Map(tools.map((tool) => [tool.name, tool]));

describe('tool annotations', () => {
  it('mark the six tools that reach no write read-only and write, the script tools and apply_config destructive, in both revisions', async () => {
    for (const modern of [true, false]) {
      const annotations = Object.fromEntries((await listed(undefined, { modern })).map((tool) => [tool.name, tool.annotations]));
      assert.deepEqual(
        annotations,
        {
          describe_environments: { readOnlyHint: true },
          query: { readOnlyHint: true },
          list_databases: { readOnlyHint: true },
          list_objects: { readOnlyHint: true },
          describe_object: { readOnlyHint: true },
          preview_write: { readOnlyHint: true },
          write: { destructiveHint: true },
          script_dry_run: { destructiveHint: true },
          script_commit: { destructiveHint: true },
          apply_config: { destructiveHint: true },
        },
        modern ? PROTOCOL_VERSION : LEGACY_PROTOCOL_VERSION,
      );
    }
  });

  it('never call write read-only or safe to repeat', async () => {
    const write = byName(await listed()).get('write');
    assert.notEqual(write.annotations.readOnlyHint, true);
    assert.notEqual(write.annotations.idempotentHint, true);
  });

  it('carry no annotation title, since each tool has a top-level title', async () => {
    for (const tool of await listed()) {
      assert.equal(typeof tool.title, 'string', tool.name);
      assert.equal(Object.hasOwn(tool.annotations, 'title'), false, tool.name);
    }
  });

  it('sit beside the approval flag, which stays on write, the script tools and apply_config alone', async () => {
    const flagged = (await listed()).filter((tool) => tool._meta?.[REQUIRES_USER_INTERACTION] !== undefined);
    assert.deepEqual(
      flagged.map((tool) => [tool.name, tool._meta[REQUIRES_USER_INTERACTION]]),
      [
        ['write', true],
        ['script_dry_run', true],
        ['script_commit', true],
        ['apply_config', true],
      ],
    );
  });

  it('never call a script tool read-only or safe to repeat, since a dry run runs DML and fires triggers', async () => {
    for (const name of ['script_dry_run', 'script_commit']) {
      const tool = byName(await listed()).get(name);
      assert.notEqual(tool.annotations.readOnlyHint, true, name);
      assert.notEqual(tool.annotations.idempotentHint, true, name);
    }
  });

  it('never call apply_config read-only or safe to repeat', async () => {
    const apply = byName(await listed()).get('apply_config');
    assert.notEqual(apply.annotations.readOnlyHint, true);
    assert.notEqual(apply.annotations.idempotentHint, true);
  });
});

describe('anthropic/maxResultSizeChars', () => {
  it('is one positive integer within the client ceiling on query, list_objects and describe_object', async () => {
    const tools = byName(await listed());
    const values = LARGE_RESULT_TOOLS.map((name) => tools.get(name)._meta?.[MAX_RESULT_SIZE_CHARS]);
    assert.ok(Number.isInteger(values[0]) && values[0] > 0, `got ${values[0]}`);
    assert.ok(values[0] <= RESULT_SIZE_CEILING, `got ${values[0]}`);
    assert.deepEqual(values, [values[0], values[0], values[0]]);
  });

  it('keeps a result within the default size bound inline', async () => {
    const value = byName(await listed()).get('query')._meta?.[MAX_RESULT_SIZE_CHARS];
    assert.ok(value >= MAX_RESULT_CHARS, `got ${value}, below the default bound ${MAX_RESULT_CHARS}`);
  });

  it('is absent on the tools whose results stay small', async () => {
    const small = (await listed()).filter((tool) => !LARGE_RESULT_TOOLS.includes(tool.name));
    assert.ok(small.length > 0);
    for (const tool of small) assert.equal(tool._meta?.[MAX_RESULT_SIZE_CHARS], undefined, tool.name);
  });

  it('is the same on every registration, whatever its state', async () => {
    const invalid = await listed({ failure: 'the config is not in force', environments: new Map() });
    const empty = await listed();
    const pick = (tools) => LARGE_RESULT_TOOLS.map((name) => byName(tools).get(name)._meta?.[MAX_RESULT_SIZE_CHARS]);
    assert.deepEqual(pick(invalid), pick(empty));
  });
});
