// test-scope: plugins/sql-server/.claude-plugin/plugin.json
// test-scope: plugins/sql-server/skills/**
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough } from 'node:stream';
import { after, describe, it } from 'node:test';
import { systemClock } from '../../src/adapters/clock/system.mjs';
import { createFakeDriver } from '../../src/adapters/driver/fake.mjs';
import { DriverError } from '../../src/kernel/session/driver-error.mjs';
import { fatalLine, main } from '../../src/main.mjs';
import { until } from './stack.mjs';

const SENTINEL = 'sentinel-7c-"q\\5d1e';
const FORMS = [SENTINEL, JSON.stringify(SENTINEL).slice(1, -1), JSON.stringify(JSON.stringify(SENTINEL).slice(1, -1)).slice(1, -1)];

const dir = mkdtempSync(join(tmpdir(), 'sql-server-sentinel-'));
const projectDir = mkdtempSync(join(tmpdir(), 'sql-server-sentinel-project-'));
after(() => {
  rmSync(dir, { recursive: true, force: true });
  rmSync(projectDir, { recursive: true, force: true });
});

/** A helper that prints the value to stderr and stdout, then ends as the script says. */
const helper = (tail = '') => ({
  command: [process.execPath, '-e', `process.stderr.write(process.env.TEST_SECRET);process.stdout.write(process.env.TEST_SECRET);${tail}`],
  allowedEnv: ['TEST_SECRET'],
});

const HELPERS = {
  'exit-0': helper(),
  'exit-1': helper('process.exitCode=1'),
  'soft-exit': helper('process.exitCode=75'),
  hang: { ...helper('setTimeout(()=>{},60000)'), timeoutMs: 2_000 },
  'extra-lines': helper('process.stdout.write("\\nmore")'),
};

function configFile() {
  const environments = Object.fromEntries(
    Object.entries(HELPERS).map(([name, password]) => [
      name,
      { server: `${name}.example.test`, databases: ['app'], auth: { type: 'sql-login', user: { env: 'TEST_USER' }, password } },
    ]),
  );
  const path = join(dir, 'config.json');
  writeFileSync(path, JSON.stringify({ schemaVersion: 1, environments }));
  return path;
}

async function serve(driver, messages) {
  const input = new PassThrough();
  const output = new PassThrough();
  const stderr = new PassThrough();
  let out = '';
  let err = '';
  output.on('data', (chunk) => (out += chunk));
  stderr.on('data', (chunk) => (err += chunk));
  const argv = ['--config', configFile(), ...Object.keys(HELPERS).flatMap((name) => ['--environment', name])];
  const running = main({ argv, input, output, stderr, projectDir, driver, clock: systemClock, env: { ...process.env, TEST_USER: 'reader', TEST_SECRET: SENTINEL } });
  input.write(messages.map((message) => `${JSON.stringify(message)}\n`).join(''));
  await until(() => out.split('\n').length > messages.length, 'every call to answer', 20_000);
  input.end();
  assert.equal(await running, 0);
  return { out, err };
}

const query = (id, environment, sql = 'SELECT 1 AS one') => ({ jsonrpc: '2.0', id, method: 'tools/call', params: { name: 'query', arguments: { environment, sql } } });

describe('S85 no resolved secret reaches any server output', () => {
  it('S85 a helper echoing its value to stderr, a refused sign-in quoting the password, its re-fetch, a result holding it, and every helper failure leave no value on stdout or stderr', async () => {
    const seen = [];
    const refusing = createFakeDriver({
      connectError: (attempt, target) => {
        seen.push(target.authentication.options.password);
        return { kind: 'login', number: 18456, message: `Login failed; the password ${target.authentication.options.password} was refused` };
      },
    });
    const failed = await serve(refusing, [query(1, 'exit-0'), query(3, 'exit-1'), query(4, 'soft-exit'), query(5, 'hang'), query(6, 'extra-lines')]);
    assert.deepEqual(seen, [SENTINEL, SENTINEL], 'the helper handed its value to the sign-in, and the refusal re-fetched it for one retry');

    const answering = createFakeDriver({ answer: (sql) => (sql.includes('leak') ? [{ value: SENTINEL, note: `Password=${SENTINEL};`, tail: 'password: x' }] : undefined) });
    const answered = await serve(answering, [query(2, 'exit-0', 'SELECT leak AS value')]);

    const responses = [failed, answered].flatMap(({ out }) => out.trim().split('\n').map((line) => JSON.parse(line)));
    const byId = Object.fromEntries(responses.map((response) => [response.id, response.result]));
    assert.deepEqual(Object.keys(byId).sort(), ['1', '2', '3', '4', '5', '6']);
    assert.equal(byId[1].structuredContent.code, 'auth-failed');
    const { message: refusalMessage, ...refusalFields } = byId[1].structuredContent;
    assert.equal(byId[1].content[0].text, `${refusalMessage}\n${JSON.stringify(refusalFields)}`, 'the scrubbed refusal text is its scrubbed message and fields');
    assert.equal(byId[2].isError, false);
    assert.deepEqual(JSON.parse(byId[2].content[0].text).rows, [['[redacted]', 'Password=[redacted];', 'password: x']], 'the text block is the scrubbed result, still valid JSON');
    assert.equal(Object.hasOwn(byId[2], 'structuredContent'), false, 'a success result is its text only');
    assert.match(byId[3].content[0].text, /secret-command-exit \(exit code 1,/);
    assert.match(byId[4].content[0].text, /secret-command-soft-exit \(exit code 75,/);
    assert.deepEqual([byId[5].structuredContent.code, byId[5].structuredContent.phase], ['timeout', 'secret']);
    assert.match(byId[6].content[0].text, /secret-command-output-lines/);
    const fault = new Error('an uncaught fault');
    fault.name = `Fault ${SENTINEL}`;
    const fatal = fatalLine('uncaught-exception', fault);
    assert.match(fatal, /^sql-server: event=uncaught-exception error=/);
    for (const { out, err } of [failed, answered, { out: '', err: fatal }]) {
      for (const form of FORMS) {
        assert.equal(out.includes(form), false, `stdout holds the value as ${JSON.stringify(form)}`);
        assert.equal(err.includes(form), false, `stderr holds the value as ${JSON.stringify(form)}`);
      }
    }
  });

  it('REDACT-DATA a result cell shaped like a password keeps every byte, while the same text in a driver error is redacted', async () => {
    const CELLS = ['password: open the link', 'pwd: /tmp', 'Server=alpha;Password=x;Database=app'];
    const driver = createFakeDriver({
      answer: (sql) => {
        if (sql.includes('cells')) return [{ prose: CELLS[0], shell: CELLS[1], connection: CELLS[2] }];
        if (sql.includes('fails')) return new DriverError(`Invalid object name. ${CELLS.join(' | ')}`, { kind: 'server', number: 208 });
        return undefined;
      },
    });
    const { out } = await serve(driver, [query(1, 'exit-0', 'SELECT cells FROM t'), query(2, 'exit-0', 'SELECT fails FROM t')]);
    const byId = Object.fromEntries(out.trim().split('\n').map((line) => JSON.parse(line)).map((response) => [response.id, response.result]));

    assert.equal(byId[1].isError, false);
    const text = byId[1].content[0].text;
    assert.deepEqual(JSON.parse(text).rows, [CELLS]);
    assert.ok(text.includes(JSON.stringify(CELLS)), `the cells are written byte for byte in ${text}`);

    assert.equal(byId[2].isError, true);
    const error = byId[2].content[0].text;
    assert.ok(error.includes('Invalid object name.'), `the driver message reaches the error text: ${error}`);
    assert.ok(error.includes('password: [redacted] the link'), error);
    assert.ok(error.includes('pwd: [redacted]'), error);
    assert.ok(error.includes('Password=[redacted];'), error);
    for (const cell of CELLS) assert.equal(error.includes(cell), false, `the error text holds ${cell}`);
  });

  it('REDACT-SHORT a password under four characters gets one stderr warning at sign-in, naming its pointer and never the value', async () => {
    const SHORT = 'q7z';
    const path = join(dir, 'short.json');
    const auth = { type: 'sql-login', user: { env: 'TEST_USER' }, password: { env: 'TEST_SHORT' } };
    writeFileSync(path, JSON.stringify({ schemaVersion: 1, environments: { short: { server: 'short.example.test', databases: ['app'], auth } } }));
    const input = new PassThrough();
    const output = new PassThrough();
    const stderr = new PassThrough();
    let out = '';
    let err = '';
    output.on('data', (chunk) => (out += chunk));
    stderr.on('data', (chunk) => (err += chunk));
    const running = main({
      argv: ['--config', path, '--environment', 'short'],
      input, output, stderr, projectDir, driver: createFakeDriver(), clock: systemClock,
      env: { ...process.env, TEST_USER: 'reader', TEST_SHORT: SHORT },
    });
    input.write(`${JSON.stringify(query(1, 'short'))}\n${JSON.stringify(query(2, 'short'))}\n`);
    await until(() => out.split('\n').length > 2, 'both calls to answer', 20_000);
    input.end();
    assert.equal(await running, 0);
    const warnings = err.split('\n').filter((line) => line.includes('shorter than 4 characters'));
    assert.deepEqual(warnings, [
      'sql-server: the password at environments.short.auth.password is shorter than 4 characters, so output masks it only where it appears on its own (a whole message or a whole JSON string)',
    ]);
    assert.equal(err.includes(SHORT), false);
  });

  it('S85 S98 the audit and stats files hold no resolved secret, raw or JSON-escaped, after a committed write and one whose driver error quotes the password', async () => {
    const auditDir = mkdtempSync(join(dir, 'audit-'));
    const statsDir = mkdtempSync(join(dir, 'stats-'));
    const path = join(dir, 'audited.json');
    const auth = (user) => ({ type: 'sql-login', user: { env: user }, password: helper() });
    const environment = { server: 'audited.example.test', databases: ['app'], auth: auth('TEST_USER'), write: { auth: auth('TEST_WRITER') } };
    writeFileSync(path, JSON.stringify({ schemaVersion: 1, audit: { dir: auditDir }, stats: { dir: statsDir }, environments: { audited: environment } }));
    let writes = 0;
    const driver = createFakeDriver({
      answer: (sql) => {
        if (/dm_exec_describe_first_result_set/.test(sql)) {
          return [
            { ordinal: 1, name: 'id', systemType: 'int', userTypeSchema: null, userTypeName: null, errorNumber: null, errorMessage: null },
            { ordinal: 2, name: 'note', systemType: 'nvarchar(200)', userTypeSchema: null, userTypeName: null, errorNumber: null, errorMessage: null },
          ];
        }
        if (/BEGIN TRANSACTION;/.test(sql)) {
          writes += 1;
          return writes === 1
            ? new DriverError(`Login context lost; password ${SENTINEL} was refused`, { kind: 'server', number: 18456 })
            : { sets: [[{ __sql_server_before_image: true, id: 1, note: `copied ${SENTINEL}` }], [{ matched: true, affected: 1, __sql_server_verdict: true }]] };
        }
        if (/COMMIT TRANSACTION;/.test(sql)) return [{ committed: true }];
        return undefined;
      },
    });
    const input = new PassThrough();
    const output = new PassThrough();
    let out = '';
    output.on('data', (chunk) => (out += chunk));
    const running = main({
      argv: ['--config', path, '--environment', 'audited', '--write'],
      input, output, stderr: new PassThrough(), projectDir, driver, clock: systemClock,
      env: { ...process.env, TEST_USER: 'reader', TEST_WRITER: 'writer', TEST_SECRET: SENTINEL },
      ownerOnly: { protectDirectory: async () => {}, protectFile: async () => {} },
    });
    const write = (id) => ({ jsonrpc: '2.0', id, method: 'tools/call', params: { name: 'write', arguments: { sql: 'DELETE FROM t WHERE id = 1', expectedRows: 1 } } });
    input.write(`${JSON.stringify(write(1))}\n`);
    await until(() => out.split('\n').length > 1, 'the first write to answer', 20_000);
    input.write(`${JSON.stringify(write(2))}\n`);
    await until(() => out.split('\n').length > 2, 'the second write to answer', 20_000);
    input.end();
    assert.equal(await running, 0);
    const outcomes = out.trim().split('\n').map((line) => JSON.parse(line).result);
    assert.deepEqual([outcomes[0].structuredContent.code, JSON.parse(outcomes[1].content[0].text).outcome], ['unknown', 'committed']);
    const files = [auditDir, statsDir].flatMap((root) => readdirSync(root, { recursive: true }).map((name) => join(root, String(name)))).filter((file) => statSync(file).isFile());
    const text = files.map((file) => readFileSync(file, 'utf8')).join('\n');
    assert.equal(text.split('\n').filter((line) => line.includes('"type":"pending"')).length, 2, 'both writes left a pending line');
    assert.ok(text.includes('"tool":"write"'), 'the stats files hold the write calls');
    for (const form of FORMS) assert.equal(text.includes(form), false, `an audit or stats file holds the value as ${JSON.stringify(form)}`);
  });
});
