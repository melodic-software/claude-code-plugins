import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, it } from 'node:test';
import { parseRegistrationArgs } from '../../src/mcp/launch-args.mjs';
import { printedCommands, registrationArgv } from '../../skills/setup/scripts/launch-command.mjs';
import { serverLaunchPath } from '../../skills/setup/scripts/install.mjs';

const dataDir = mkdtempSync(join(tmpdir(), 'sql-server-setup-launch-'));
after(() => rmSync(dataDir, { recursive: true, force: true }));

const nodePath = process.execPath;
const launchPath = serverLaunchPath(dataDir);
const configPath = join(dataDir, 'sql-server.json');
const base = {
  envNames: ['SQL_READER_USER', 'SQL_READER_PASSWORD'],
  nodePath,
  launchPath,
  configPath,
  dataDir,
  environments: ['alpha', 'beta'],
  write: false,
};
const argvOf = (overrides = {}) => {
  const result = registrationArgv({ ...base, ...overrides });
  assert.equal(result.ok, true, result.reason);
  return result.argv;
};

describe('registrationArgv builds the claude mcp add argv for one registration', () => {
  it('builds the documented shape, with each variable named by a literal reference', () => {
    assert.deepEqual(argvOf(), [
      'mcp', 'add',
      '--env', 'SQL_READER_USER=${SQL_READER_USER}',
      '--env', 'SQL_READER_PASSWORD=${SQL_READER_PASSWORD}',
      '--scope', 'user', '--transport', 'stdio',
      'sql-server', '--',
      nodePath, launchPath, '--config', configPath, '--data-dir', dataDir,
      '--environment', 'alpha', '--environment', 'beta',
    ]);
  });

  it('puts an option, not the name, right after the last --env pair', () => {
    const argv = argvOf();
    const afterLastPair = argv.lastIndexOf('--env') + 2;
    assert.equal(argv[afterLastPair], '--scope');
  });

  it('uses the given registration name in place of sql-server', () => {
    const argv = argvOf({ name: 'db-tools' });
    assert.equal(argv[argv.indexOf('--') - 1], 'db-tools');
    assert.ok(!argv.includes('sql-server'));
  });

  it('adds --write exactly once when write is true, and --no-approval only when asked', () => {
    const writing = argvOf({ write: true });
    assert.equal(writing.filter((arg) => arg === '--write').length, 1);
    assert.equal(writing.at(-1), '--write');
    assert.ok(!argvOf().includes('--write'));
    assert.ok(!writing.includes('--no-approval') && !argvOf().includes('--no-approval'));
    const optedOut = argvOf({ write: true, approvalOptOut: true });
    assert.deepEqual(optedOut.slice(-2), ['--write', '--no-approval']);
  });

  it('refuses --no-approval without --write', () => {
    const result = registrationArgv({ ...base, approvalOptOut: true });
    assert.equal(result.ok, false);
    assert.match(result.reason, /--no-approval needs --write/);
  });

  it('passes no --env when no variable is named', () => {
    const argv = argvOf({ envNames: [] });
    assert.ok(!argv.includes('--env'));
    assert.deepEqual(argv.slice(0, 6), ['mcp', 'add', '--scope', 'user', '--transport', 'stdio']);
  });

  for (const [write, approvalOptOut] of [[false, false], [true, false], [true, true]]) {
    it(`round-trips the server tail through parseRegistrationArgs (write ${write}, no-approval ${approvalOptOut})`, () => {
      const argv = argvOf({ write, approvalOptOut });
      assert.equal(argv[argv.indexOf('--') + 2], serverLaunchPath(dataDir));
      const tail = argv.slice(argv.indexOf(launchPath) + 1);
      assert.deepEqual(parseRegistrationArgs(tail), {
        configPath,
        environments: ['alpha', 'beta'],
        write,
        ...(approvalOptOut ? { approvalOptOut: true } : {}),
        dataDir,
      });
    });
  }

  for (const [label, overrides, named] of [
    ['an env name with a hyphen', { envNames: ['SQL-READER'] }, /SQL-READER/],
    ['an env name starting with a digit', { envNames: ['1PASSWORD'] }, /1PASSWORD/],
    ['an env name holding =', { envNames: ['A=B'] }, /A=B/],
    ['no environments', { environments: [] }, /environment/],
    ['a duplicate environment', { environments: ['alpha', 'alpha'] }, /alpha/],
    ['an empty environment', { environments: [''] }, /environment/],
    ['an empty registration name', { name: '' }, /name/],
    ['a registration name starting with -', { name: '-x' }, /-x/],
    ['a relative node path', { nodePath: 'node' }, /nodePath/],
    ['a relative launch path', { launchPath: join('server', 'src', 'launch.mjs') }, /launchPath/],
    ['a relative config path', { configPath: 'sql-server.json' }, /configPath/],
    ['an empty data dir', { dataDir: '' }, /dataDir/],
    ['a relative data dir', { dataDir: 'data' }, /dataDir/],
  ]) {
    it(`refuses ${label}, naming the input`, () => {
      const result = registrationArgv({ ...base, ...overrides });
      assert.equal(result.ok, false);
      assert.equal(result.argv, undefined);
      assert.match(result.reason, named);
    });
  }
});

describe('printedCommands prints the argv for bash and for PowerShell', () => {
  const small = [
    'mcp', 'add', '--env', 'A=${A}', '--scope', 'user', '--transport', 'stdio', 'sql-server', '--',
    '/usr/bin/node', '/data/server/src/launch.mjs', '--config', '/etc/sql.json', '--environment', 'alpha',
  ];

  it('prints one bash and one powershell entry, each starting claude', () => {
    const printed = printedCommands(small, { platform: 'linux' });
    assert.deepEqual(printed.map((entry) => entry.shell), ['bash', 'powershell']);
    for (const { text } of printed) assert.ok(text.startsWith('claude '), text);
  });

  it('single-quotes the variable reference and leaves plain words bare', () => {
    const expected =
      "claude mcp add --env 'A=${A}' --scope user --transport stdio sql-server -- /usr/bin/node /data/server/src/launch.mjs --config /etc/sql.json --environment alpha";
    const [bash, powershell] = printedCommands(small, { platform: 'linux' });
    assert.equal(bash.text, expected);
    assert.equal(powershell.text, expected);
  });

  it('single-quotes every ${ element in both shells', () => {
    const argv = argvOf();
    for (const { text } of printedCommands(argv, { platform: 'linux' })) {
      assert.ok(text.includes("'SQL_READER_USER=${SQL_READER_USER}'"), text);
      assert.ok(text.includes("'SQL_READER_PASSWORD=${SQL_READER_PASSWORD}'"), text);
    }
  });

  it("escapes a ' the way each shell reads it", () => {
    const argv = [...small.slice(0, 12), '--config', "/srv/alpha's config/sql.json"];
    const [bash, powershell] = printedCommands(argv, { platform: 'linux' });
    assert.ok(bash.text.endsWith("--config '/srv/alpha'\\''s config/sql.json'"), bash.text);
    assert.ok(powershell.text.endsWith("--config '/srv/alpha''s config/sql.json'"), powershell.text);
  });

  it('quotes a comma and a leading @ for PowerShell only', () => {
    const argv = [...small, '--environment', 'a,b', '--environment', '@team'];
    const [bash, powershell] = printedCommands(argv, { platform: 'linux' });
    assert.ok(bash.text.endsWith('--environment a,b --environment @team'), bash.text);
    assert.ok(powershell.text.endsWith("--environment 'a,b' --environment '@team'"), powershell.text);
  });

  it('prints Windows paths with forward slashes and names MSYS_NO_PATHCONV=1 for bash on win32', () => {
    const argv = [
      'mcp', 'add', '--scope', 'user', '--transport', 'stdio', 'sql-server', '--',
      'C:\\Program Files\\nodejs\\node.exe', 'C:\\data\\server\\src\\launch.mjs', '--config', 'C:\\cfg\\sql.json', '--environment', 'alpha',
    ];
    const [bash, powershell] = printedCommands(argv, { platform: 'win32' });
    for (const { text } of [bash, powershell]) {
      assert.ok(text.includes("'C:/Program Files/nodejs/node.exe' C:/data/server/src/launch.mjs --config C:/cfg/sql.json"), text);
      assert.ok(!text.includes('\\'), text);
    }
    assert.match(bash.note, /MSYS_NO_PATHCONV=1/);
    assert.equal(printedCommands(argv, { platform: 'linux' })[0].note, undefined);
  });
});
