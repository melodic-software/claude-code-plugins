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

describe('the output redactor: encoded forms of a registered value', () => {
  const encoded = [
    ['URL-encoded', 'sentinel-7c p&w/x', 'GET /fetch?token=sentinel-7c%20p%26w%2Fx&next=1', 'GET /fetch?token=[redacted]&next=1'],
    ['form-encoded with + for spaces', 'sentinel-7c p&w/x', 'token=sentinel-7c+p%26w%2Fx&next=1', 'token=[redacted]&next=1'],
    ['T-SQL doubled quotes', "sentinel-7c-it's", "EXEC p @pw = N'sentinel-7c-it''s';", "EXEC p @pw = N'[redacted]';"],
    ['connection-string doubled braces', 'sentinel-7c-a}b', 'Token={sentinel-7c-a}}b};Database=app', 'Token={[redacted]};Database=app'],
    ['a connection-string quoted value with doubled quotes', 'sentinel-7c-a"b', 'x "sentinel-7c-a""b" y', 'x [redacted] y'],
    ['\\u JSON escapes for non-ASCII', 'sentinel-7c-ö€', '{"e":"sentinel-7c-\\u00f6\\u20ac"}', '{"e":"[redacted]"}'],
    ['XML entities', `sentinel-7c-<&>"'`, '<e v="sentinel-7c-&lt;&amp;&gt;&quot;&apos;"/>', '<e v="[redacted]"/>'],
    ['XML numeric apostrophe', "sentinel-7c-a'b", '<e>sentinel-7c-a&#39;b</e>', '<e>[redacted]</e>'],
  ];
  for (const [name, value, text, expected] of encoded) {
    it(`REDACT-ENC removes the value ${name}`, () => {
      assert.equal(redactorWith(value).redact(text), expected);
    });
  }

  const SECRET_33 = 'sentinel-7c-0123456789abcdefghijk';
  for (const offset of [0, 1, 2]) {
    for (const [alphabet, toText] of [
      ['base64', (bytes) => bytes.toString('base64')],
      ['base64url', (bytes) => bytes.toString('base64url')],
    ]) {
      it(`REDACT-ENC removes the value inside a ${alphabet} blob at byte offset ${offset}`, () => {
        const blob = toText(Buffer.from(`${'x'.repeat(offset)}${SECRET_33}-trailing-bytes`));
        const firstInnerChar = 4 * Math.ceil(offset / 3);
        const inside = blob.slice(firstInnerChar + 4, firstInnerChar + 16);
        const out = redactorWith(SECRET_33).redact(`Authorization: Basic ${blob}`);
        assert.ok(out.includes('[redacted]'), out);
        assert.equal(out.includes(inside), false, `a run of the encoded value survived: ${out}`);
      });
    }
  }
});

describe('the output redactor: password pairs', () => {
  const pairs = [
    ['a JSON password member', '{"user":"reader","password":"hunter-x\\"y"}', '{"user":"reader","password":"[redacted]"}'],
    ['a colon with spaces', 'Password : x y\nnext line', 'Password : [redacted]\nnext line'],
    ['URL userinfo', 'connect mssql://reader:s3cr%40t@alpha:1433/app failed', 'connect mssql://reader:[redacted]@alpha:1433/app failed'],
    ['URL userinfo of another scheme', 'https://u:p4ss@example.test/x', 'https://u:[redacted]@example.test/x'],
  ];
  for (const [name, text, expected] of pairs) {
    it(`REDACT-PAIR removes ${name}`, () => {
      assert.equal(createRedactor().redact(text), expected);
    });
  }

  it('REDACT-PAIR leaves a URL with no userinfo password untouched', () => {
    const text = 'see https://example.test/docs and mssql://alpha:1433/app';
    assert.equal(createRedactor().redact(text), text);
  });

  for (const unit of ['pwd={;', 'pwd=";', '"password":"']) {
    it(`REDACT-PAIR scans ${JSON.stringify(unit)} repeated to 192,000 bytes in under 200 ms`, () => {
      const text = unit.repeat(Math.ceil(192000 / unit.length)).slice(0, 192000);
      const redactor = createRedactor();
      const started = performance.now();
      redactor.redact(text);
      const elapsed = performance.now() - started;
      assert.ok(elapsed < 200, `took ${elapsed.toFixed(1)} ms`);
    });
  }
});
