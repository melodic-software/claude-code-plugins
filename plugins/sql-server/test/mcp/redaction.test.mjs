// test-scope: plugins/sql-server/src/mcp/server.mjs
import assert from 'node:assert/strict';
import { PassThrough } from 'node:stream';
import { describe, it } from 'node:test';
import { serveStdio } from '../../src/mcp/server.mjs';

describe('the redaction of written lines', () => {
  const redactor = { redact: (text) => text.replaceAll('hush', '[r]'), redactValues: (text) => text.replaceAll('hush', '[v]') };
  const refusal = { message: 'hush failed', code: 'hush' };
  const text = (value) => ({ type: 'text', text: value });
  const cases = [
    ['a JSON success text takes redactValues', { content: [text('{"a":"hush"}'), text('hush')], isError: false }, { content: [text('{"a":"[v]"}'), text('[r]')], isError: false }],
    ['a success text that is not JSON takes redact', { content: [text('hush, plain')], isError: false }, { content: [text('[r], plain')], isError: false }],
    ['an error without structuredContent takes redact', { content: [text('hush failed')], isError: true }, { content: [text('[r] failed')], isError: true }],
    [
      'a refusal text is rebuilt from its scrubbed fields',
      { content: [text('hush failed\n{"code":"hush"}')], structuredContent: refusal, isError: true },
      { content: [text('[r] failed\n{"code":"[r]"}')], structuredContent: { message: '[r] failed', code: '[r]' }, isError: true },
    ],
    [
      'an error text that differs from its structuredContent takes redact',
      { content: [text('other hush')], structuredContent: refusal, isError: true },
      { content: [text('other [r]')], structuredContent: { message: '[r] failed', code: '[r]' }, isError: true },
    ],
    ['a content value outside a tool result takes redact', { content: 'hush' }, { content: '[r]' }],
  ];

  for (const [name, result, expected] of cases) {
    it(name, async () => {
      const input = new PassThrough();
      const output = new PassThrough();
      const done = serveStdio({ handle: async () => ({ jsonrpc: '2.0', id: 1, result }) }, { input, output, ...redactor });
      input.end('{"jsonrpc":"2.0","id":1,"method":"ping"}\n');
      await done;
      assert.equal(String(output.read()), `${JSON.stringify({ jsonrpc: '2.0', id: 1, result: expected })}\n`);
    });
  }
});
