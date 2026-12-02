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

  it('REDACT-SHORT a short registered value is removed only where the whole text equals it, so the marker is never rescanned', () => {
    const redactor = redactorWith('red', 'sentinel-7c-zz');
    assert.equal(redactor.redact('sentinel-7c-zz'), '[redacted]');
    assert.equal(redactor.redact('a red flag'), 'a red flag', 'a bare substring is not redacted');
    assert.equal(redactor.redact('red'), '[redacted]', 'a whole-string value is');
  });

  it('REDACT does not rescan its own marker for a four-character value inside it', () => {
    assert.equal(redactorWith('dact', 'sentinel-7c-zz').redact('sentinel-7c-zz'), '[redacted]');
  });

  it('REDACT-SHORT a value under four characters leaves ordinary text containing it alone', () => {
    const text = '{"rows":[{"id":"ab12","name":"cab"}],"note":"ab is short"}';
    assert.equal(redactorWith('ab').redact(text), text);
  });

  it('REDACT-SHORT a value under four characters is still removed where a whole message or JSON string equals it', () => {
    const redactor = redactorWith('a"b');
    assert.equal(redactor.redact('a"b'), '[redacted]');
    assert.equal(redactor.redact('{"pw":"a\\"b","x":"a\\"bc"}'), '{"pw":"[redacted]","x":"a\\"bc"}');
    assert.equal(redactor.redact(JSON.stringify({ text: JSON.stringify({ pw: 'a"b' }) })), JSON.stringify({ text: JSON.stringify({ pw: '[redacted]' }) }));
  });

  it('REDACT-SHORT a value of four characters is removed inside other text', () => {
    assert.equal(redactorWith('ab12').redact('id ab12x and xab12'), 'id [redacted]x and x[redacted]');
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

describe('the output redactor: registered values only, for database data', () => {
  const shaped = ['password: open the link', 'pwd: /tmp', 'Server=alpha;Password=x;Database=app', '{"password":"x"}', 'sqlcmd -S alpha -P x'];

  for (const text of shaped) {
    it(`REDACT-DATA redactValues leaves the password-shaped text ${JSON.stringify(text)} unchanged, where redact rewrites it`, () => {
      const redactor = redactorWith('sentinel-7c-pw');
      assert.equal(redactor.redactValues(text), text);
      assert.notEqual(redactor.redact(text), text);
    });
  }

  it('REDACT-DATA redactValues still removes a registered value and its encoded forms', () => {
    const redactor = redactorWith(SECRET);
    assert.equal(redactor.redactValues(`note: ${SECRET} and ${escapeOnce(SECRET)}`), 'note: [redacted] and [redacted]');
  });

  it('REDACT-DATA redactValues removes a short registered value only where the whole text equals it', () => {
    const redactor = redactorWith('q7z');
    assert.equal(redactor.redactValues('q7z'), '[redacted]');
    assert.equal(redactor.redactValues('q7z is short'), 'q7z is short');
  });

  it('REDACT-DATA redactValues works unbound, as serveStdio receives it', () => {
    const { redactValues } = redactorWith('sentinel-7c-pw');
    assert.equal(redactValues('x sentinel-7c-pw y'), 'x [redacted] y');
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

  it('REDACT-PAIR removes a colon pair that opens a later line', () => {
    assert.equal(createRedactor().redact('login failed\n  pwd: hunter-x\ndone'), 'login failed\n  pwd: [redacted]\ndone');
  });

  for (const text of [
    'the passwordHint=blue column and mypwd=1 are not credentials',
    'compassword=x and Compassword: y stay',
    'reset your password today',
    '{"passwordHint":"blue","mypwd":"1"}',
  ]) {
    it(`REDACT-PAIR leaves ordinary text with a password word untouched: ${JSON.stringify(text)}`, () => {
      assert.equal(createRedactor().redact(text), text);
    });
  }

  // The backstop errs toward redaction: prose after a password key and a colon loses its next word.
  for (const [text, expected] of [
    ['{"text":"Reset your password: open the link we sent; it expires in 1 day"}', '{"text":"Reset your password: [redacted] the link we sent; it expires in 1 day"}'],
    ['Your password : must have 8 characters', 'Your password : [redacted] have 8 characters'],
  ]) {
    it(`REDACT-PAIR redacts the word after a mid-line password colon in prose: ${JSON.stringify(text)}`, () => {
      assert.equal(createRedactor().redact(text), expected);
    });
  }

  it('REDACT-PAIR still removes a pair whose key follows an underscore', () => {
    assert.equal(createRedactor().redact('db_password=hunter-x;next'), 'db_password=[redacted];next');
  });

  for (const [text, expected] of [
    ['dbPassword=hunter-x;next', 'dbPassword=[redacted];next'],
    ['AdminPwd=hunter-x;next', 'AdminPwd=[redacted];next'],
    ['NewPassword=hunter-x', 'NewPassword=[redacted]'],
    ['db-password=hunter-x;next', 'db-password=[redacted];next'],
    ['SA_PASSWORD = hunter-x', 'SA_PASSWORD = [redacted]'],
    ['set DBPassword=hunter-x and go', 'set DBPassword=[redacted]'],
    ['run --password=hunter-x', 'run --password=[redacted]'],
    ['run --db-password=hunter-x', 'run --db-password=[redacted]'],
    ['run -pwd=hunter-x', 'run -pwd=[redacted]'],
    ['_password=hunter-x', '_password=[redacted]'],
    ['SA_PASSWORD=hunter-x', 'SA_PASSWORD=[redacted]'],
    ['x.passphrase=hunter-x', 'x.passphrase=[redacted]'],
    ['/pwd=hunter-x', '/pwd=[redacted]'],
    ['dbPWD=hunter-x', 'dbPWD=[redacted]'],
  ]) {
    it(`REDACT-PAIR removes a prefixed or camelCase key's pair: ${JSON.stringify(text)}`, () => {
      assert.equal(createRedactor().redact(text), expected);
    });
  }

  for (const [text, expected] of [
    ['login failed password: hunter-x', 'login failed password: [redacted]'],
    ['login failed; Password:hunter-x; retry', 'login failed; Password:[redacted]; retry'],
    ['Server=alpha;Password:hunter-x', 'Server=alpha;Password:[redacted]'],
    ['note\tdbPassword: hunter-x\nnext', 'note\tdbPassword: [redacted]\nnext'],
    ['{"text":"failed with password: hunter-x"}', '{"text":"failed with password: [redacted]"}'],
    ['login failed password: hunter2 for user sa', 'login failed password: [redacted] for user sa'],
    ['retry with NewPassword: hunter2 now', 'retry with NewPassword: [redacted] now'],
    ['retry with --db-password: hunter2 now', 'retry with --db-password: [redacted] now'],
  ]) {
    it(`REDACT-PAIR removes the next run after a mid-line password colon: ${JSON.stringify(text)}`, () => {
      assert.equal(createRedactor().redact(text), expected);
    });
  }

  for (const [text, expected] of [
    ['reset your password: open the link we sent', 'reset your password: [redacted] the link we sent'],
    ['the admin password: is set by the operator', 'the admin password: [redacted] set by the operator'],
  ]) {
    it(`REDACT-PAIR redacts a mid-line colon pair's next word even when more words follow: ${JSON.stringify(text)}`, () => {
      assert.equal(createRedactor().redact(text), expected);
    });
  }

  for (const [text, expected] of [
    ['password: hunter2 for user sa', 'password: [redacted]'],
    ['NewPassword: hunter2 x', 'NewPassword: [redacted]'],
    ['  SA_PASSWORD: two words\nnext', '  SA_PASSWORD: [redacted]\nnext'],
    ['--db-password: two words; next', '--db-password: [redacted]; next'],
  ]) {
    it(`REDACT-PAIR removes a line-opening colon pair's whole value: ${JSON.stringify(text)}`, () => {
      assert.equal(createRedactor().redact(text), expected);
    });
  }

  for (const [text, expected] of [
    ['{"dbPassword":"hunter-x"}', '{"dbPassword":"[redacted]"}'],
    ['{"db_password":"hunter-x"}', '{"db_password":"[redacted]"}'],
    ['{"Password":"hunter-x"}', '{"Password":"[redacted]"}'],
    ['{"user":"sa","AdminPwd" : "a b"}', '{"user":"sa","AdminPwd" : "[redacted]"}'],
    ['{"--password":"hunter-x"}', '{"--password":"[redacted]"}'],
  ]) {
    it(`REDACT-PAIR removes a JSON member whose key ends in a password key: ${JSON.stringify(text)}`, () => {
      assert.equal(createRedactor().redact(text), expected);
    });
  }

  it('REDACT-PAIR leaves a URL with no userinfo password untouched', () => {
    const text = 'see https://example.test/docs and mssql://alpha:1433/app';
    assert.equal(createRedactor().redact(text), text);
  });

  for (const unit of [
    'pwd={;', 'pwd=";', '"password":"', 'a_', 'aP', 'ab', ' password: x', ' pwd: ab c',
    '"aP', '"a_', '"dbPassword"', '-pwd', 'password: ', 'aPwd', 'PwdPwd:', '"a\\"', '\n aP',
  ]) {
    it(`REDACT-PAIR scans ${JSON.stringify(unit)} repeated to 192,000 bytes in under 200 ms`, () => {
      const text = unit.repeat(Math.ceil(192000 / unit.length)).slice(0, 192000);
      const redactor = createRedactor();
      const started = performance.now();
      redactor.redact(text);
      const elapsed = performance.now() - started;
      assert.ok(elapsed < 200, `took ${elapsed.toFixed(1)} ms`);
    });
  }

  for (const [text, expected] of [
    ['PGPASSWORD=hunter-x psql', 'PGPASSWORD=[redacted]'],
    ['set DBPASSWORD=hunter-x;next', 'set DBPASSWORD=[redacted];next'],
    ['SAPASSWORD=hunter-x', 'SAPASSWORD=[redacted]'],
    ['ADMINPWD=hunter-x', 'ADMINPWD=[redacted]'],
    ['note PGPASSWORD: hunter-x now', 'note PGPASSWORD: [redacted] now'],
  ]) {
    it(`REDACT-PAIR removes an all-capitals prefixed key's pair: ${JSON.stringify(text)}`, () => {
      assert.equal(createRedactor().redact(text), expected);
    });
  }

  it('REDACT-PAIR keeps lower-case run-together words as controls for the all-capitals branch', () => {
    const text = 'mypwd=1 and compassword=x and MyPwdHint=y stay';
    assert.equal(createRedactor().redact(text), text);
  });

  for (const [text, expected] of [
    ['login failed password: "a b c" for sa', 'login failed password: "[redacted]" for sa'],
    ["login failed password: 'a b c' for sa", "login failed password: '[redacted]' for sa"],
    ['{"text":"login failed password: \\"a b\\" for sa"}', '{"text":"login failed password: \\"[redacted]\\" for sa"}'],
    ['{"text":"login failed password: \\"x\\""}', '{"text":"login failed password: \\"[redacted]\\""}'],
  ]) {
    it(`REDACT-PAIR removes a whole quoted value after a mid-line password colon: ${JSON.stringify(text)}`, () => {
      assert.equal(createRedactor().redact(text), expected);
    });
  }

  for (const value of [{ text: 'enter password: ', next: 'y' }, ['your password: ', 'x'], { a: 'password: ', b: 'c d' }]) {
    it(`REDACT-PAIR never takes a JSON string boundary after a password colon for a quoted value: ${JSON.stringify(value)}`, () => {
      const text = JSON.stringify(value);
      assert.equal(createRedactor().redact(text), text);
    });
  }

  for (const [text, expected] of [
    ['"password": hunter-x', '"password": "[redacted]"'],
    ["{'password': 'hunter-x'}", "{'password': '[redacted]'}"],
    ['{"password":12345678}', '{"password":"[redacted]"}'],
    ['{"user":"sa","dbPassword" : 12345678, "n":1}', '{"user":"sa","dbPassword" : "[redacted]", "n":1}'],
    ['stderr: {\\"password\\":\\"hunter-x\\"}', 'stderr: {\\"password\\":\\"[redacted]\\"}'],
    ['stderr: {\\"dbPassword\\": \\"hunter-x\\"}', 'stderr: {\\"dbPassword\\": \\"[redacted]\\"}'],
  ]) {
    it(`REDACT-PAIR removes a value where a quote sits between the key and its colon: ${JSON.stringify(text)}`, () => {
      assert.equal(createRedactor().redact(text), expected);
    });
  }

  it('REDACT-PAIR keeps a password reference object and leaves the redacted JSON parseable', () => {
    const value = { password: { env: 'DB_PASSWORD' }, dbPassword: 12345678, note: 'password: "a b c"' };
    const out = createRedactor().redact(JSON.stringify(value));
    assert.deepEqual(JSON.parse(out), { password: { env: 'DB_PASSWORD' }, dbPassword: '[redacted]', note: 'password: "[redacted]"' });
  });

  for (const [text, expected] of [
    ['connect mssql://sa:p@ss@host/db failed', 'connect mssql://sa:[redacted]@host/db failed'],
    ['mssql://sa:a@b@c@host:1433', 'mssql://sa:[redacted]@host:1433'],
  ]) {
    it(`REDACT-PAIR removes URL userinfo up to the last @ before the host: ${JSON.stringify(text)}`, () => {
      assert.equal(createRedactor().redact(text), expected);
    });
  }

  for (const [text, expected] of [
    ['run --password hunter-x --host h', 'run --password [redacted] --host h'],
    ['run --db-password hunter-x', 'run --db-password [redacted]'],
    ['run -pwd hunter-x', 'run -pwd [redacted]'],
    ['run --password "a b" --host h', 'run --password "[redacted]" --host h'],
  ]) {
    it(`REDACT-PAIR removes the value after a space-separated password flag: ${JSON.stringify(text)}`, () => {
      assert.equal(createRedactor().redact(text), expected);
    });
  }

  for (const text of ['run --no-password --host h', 'run --password-file /run/secrets/db', 'run --password', 'run --bypass cache']) {
    it(`REDACT-PAIR leaves a password flag with no value, or another flag, untouched: ${JSON.stringify(text)}`, () => {
      assert.equal(createRedactor().redact(text), text);
    });
  }

  for (const [text, expected] of [
    ['sqlcmd -S db -U sa -P hunter-x -d app', 'sqlcmd -S db -U sa -P [redacted] -d app'],
    ['C:\\Tools\\SQLCMD.EXE -S db -Phunter-x', 'C:\\Tools\\SQLCMD.EXE -S db -P[redacted]'],
    ['bcp out f -P hunter-x', 'bcp out f -P [redacted]'],
    ['osql -S db -P hunter-x', 'osql -S db -P [redacted]'],
    ['mysql -u root -phunter-x app', 'mysql -u root -p[redacted] app'],
    ['/usr/bin/mariadb-dump -phunter-x', '/usr/bin/mariadb-dump -p[redacted]'],
  ]) {
    it(`REDACT-PAIR removes a known client's short password flag value: ${JSON.stringify(text)}`, () => {
      assert.equal(createRedactor().redact(text), expected);
    });
  }

  for (const text of [
    'tool -P 1433 -p 1',
    'tool -Pfoo',
    'sqlcmd -S db -P -d app',
    'sqlcmd -S db -p 1',
    'mysql -p app',
    'mysql -P 3306',
    'sqlcmd -S db\nnext -P 1433',
  ]) {
    it(`REDACT-PAIR leaves a short flag alone without its client on the line, or in another shape: ${JSON.stringify(text)}`, () => {
      assert.equal(createRedactor().redact(text), text);
    });
  }

  for (const unit of [
    'PWDA', 'APWD', 'password: "', "password: '", 'password: \\"', '"password"', '\\"password\\":', "'pwd':",
    'a://b:', '--a-password ', '-pwd ', '-', 'password: "a', 'password: \\"a',
  ]) {
    it(`REDACT-PAIR scans new-pattern unit ${JSON.stringify(unit)} repeated to 192,000 bytes in under 200 ms`, () => {
      const text = unit.repeat(Math.ceil(192000 / unit.length)).slice(0, 192000);
      const redactor = createRedactor();
      const started = performance.now();
      redactor.redact(text);
      const elapsed = performance.now() - started;
      assert.ok(elapsed < 200, `took ${elapsed.toFixed(1)} ms`);
    });
  }

  for (const [name, text] of [
    ['one URL userinfo followed by @ signs', `x://u:${'@'.repeat(191994)}`],
    ['one URL userinfo with no @', `x://u:${'a'.repeat(191994)}`],
    ['one client line of short flags', `sqlcmd${' -P x'.repeat(47998)}`],
    ['one client line of bare short flags', `sqlcmd${' -P'.repeat(63998)}`],
    ['short flags with no client', ' -P x'.repeat(38400)],
    ['one MySQL line of attached flags', `mysql${' -px'.repeat(47998)}`],
    ['one dash flag followed by blanks', `--password${' '.repeat(191990)}`],
    ['one quoted value never closed', `password: "${'a'.repeat(191989)}`],
    ['one quoted key with blanks and no value', `"password":${' '.repeat(191989)}`],
  ]) {
    it(`REDACT-PAIR scans ${name} of 192,000 bytes in under 200 ms`, () => {
      const redactor = createRedactor();
      const started = performance.now();
      redactor.redact(text);
      const elapsed = performance.now() - started;
      assert.ok(elapsed < 200, `took ${elapsed.toFixed(1)} ms`);
    });
  }

  for (const [name, text] of [
    ['one open JSON string', `"${'a'.repeat(191999)}`],
    ['one line-opening token with no colon', `${'aP'.repeat(95999)}pwd`],
    ['one key followed by blanks and no separator', `password${' '.repeat(191992)}`],
  ]) {
    it(`REDACT-PAIR scans ${name} of 192,000 bytes in under 200 ms`, () => {
      const redactor = createRedactor();
      const started = performance.now();
      redactor.redact(text);
      const elapsed = performance.now() - started;
      assert.ok(elapsed < 200, `took ${elapsed.toFixed(1)} ms`);
    });
  }
});
