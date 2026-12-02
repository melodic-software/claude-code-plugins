import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { createRedactor } from '../../../src/kernel/policy/redactor.mjs';

const SECRET = 'sentinel-7c-"q\\uote';
const escapeOnce = (value) => JSON.stringify(value).slice(1, -1);

const redactorWith = (...values) => {
  const redactor = createRedactor();
  for (const value of values) redactor.register(value);
  return redactor;
};

describe('the output redactor', () => {
  const placements = {
    raw: (value) => `login failed: ${value} rejected`,
    'JSON-escaped once': (value) => `{"text":"${escapeOnce(value)}"}`,
    'JSON-escaped twice': (value) => `{"rpc":"${escapeOnce(escapeOnce(value))}"}`,
    'inside a JSON text result inside a JSON-RPC line': (value) => JSON.stringify({ text: JSON.stringify({ e: value }) }),
  };
  for (const [placement, build] of Object.entries(placements)) {
    it(`REDACT removes a registered value written ${placement}`, () => {
      const text = build(SECRET);
      assert.ok(text.includes(escapeOnce(SECRET).slice(0, 12)), 'the input holds the value');
      const out = redactorWith(SECRET).redact(text);
      assert.equal(out.includes('sentinel-7c'), false, `fragment left in ${out}`);
      assert.ok(out.includes('[redacted]'), out);
    });
  }

  const connectionStrings = [
    ['Server=alpha;Password=a1;Database=app', 'Server=alpha;Password=[redacted];Database=app'],
    ['Server=alpha;pwd = {a;b};Database=app', 'Server=alpha;pwd = [redacted];Database=app'],
    ['Server=alpha;PASSWORD="x y";Database=app', 'Server=alpha;PASSWORD=[redacted];Database=app'],
    ["Server=alpha;Pwd='z';Database=app", 'Server=alpha;Pwd=[redacted];Database=app'],
  ];
  for (const [text, expected] of connectionStrings) {
    it(`REDACT removes an unregistered password in connection-string text ${JSON.stringify(text)}`, () => {
      assert.equal(createRedactor().redact(text), expected);
    });
  }

  it('REDACT leaves an unregistered user name and a User ID pair untouched', () => {
    const text = 'Server=alpha;User ID=reader;Database=app; SUSER_SNAME() returned shop_reader';
    assert.equal(redactorWith('sentinel-7c-pw').redact(text), text);
  });

  it('REDACT leaves no fragment when one registered value is a prefix of another', () => {
    const out = redactorWith('sentinel-7c-ab', 'sentinel-7c-abcdef').redact('x sentinel-7c-abcdef y sentinel-7c-ab z');
    assert.equal(out, 'x [redacted] y [redacted] z');
  });

  it('REDACT does not rescan its own marker for a short registered value', () => {
    assert.equal(redactorWith('red', 'sentinel-7c-zz').redact('sentinel-7c-zz'), '[redacted]');
  });

  it('REDACT returns text with no match unchanged', () => {
    const text = 'SELECT 1 AS one -- nothing secret here';
    assert.equal(redactorWith('sentinel-7c-pw').redact(text), text);
  });

  it('REDACT ignores empty and non-string registrations', () => {
    const redactor = redactorWith('', undefined, null, 42, { toString: () => 'SELECT' });
    const text = 'SELECT 42 AS answer';
    assert.equal(redactor.redact(text), text);
  });
});
