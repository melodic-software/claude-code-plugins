import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { PassThrough } from 'node:stream';
import { describe, it } from 'node:test';
import { createFakeClock } from '../../../src/adapters/clock/fake.mjs';
import {
  SECRET_COMMAND_CODES,
  SOFT_EXIT_CODE,
  SecretCommandError,
  createCommandSecretProvider,
} from '../../../src/adapters/secret/command.mjs';

const SENTINEL = 'sentinel-7c-9f31d2a8"\\e';
const ARG_SENTINEL = 'sentinel-7c-argv-55e0';
const LABEL = 'environments.alpha.auth.password';
const FAKE_PID = 424242;

/**
 * A spawner whose children do what `behave` tells them. Every child has a positive fake PID, and
 * every signal path is a recorder, so nothing reaches a real process.
 */
function harness({ platform = 'linux', behave = (child) => child.succeed('v\n'), taskkillError = null, killError = null, ...overrides } = {}) {
  const spawns = [];
  const kills = [];
  const execs = [];
  const clock = createFakeClock();
  const spawn = (file, args, options) => {
    const child = new EventEmitter();
    child.pid = FAKE_PID + spawns.length;
    child.stdout = new PassThrough();
    child.stderr = new PassThrough();
    child.directKills = [];
    child.kill = (signal) => child.directKills.push(signal);
    child.finish = (code, signal, stdout = '') => {
      setImmediate(() => {
        child.stderr.write(SENTINEL);
        if (stdout !== '') child.stdout.write(stdout);
        child.stdout.end();
        child.emit('exit', code, signal);
        setImmediate(() => child.emit('close', code, signal));
      });
    };
    child.succeed = (stdout) => child.finish(0, null, stdout);
    spawns.push({ file, args, options, child });
    behave(child, spawns.length);
    return child;
  };
  const kill = (pid, signal) => {
    kills.push({ pid, signal });
    if (killError) throw killError;
  };
  const execFile = (file, args, options, callback) => {
    execs.push({ file, args });
    setImmediate(() => callback(taskkillError));
  };
  const env = {
    PATH: platform === 'win32' ? 'C:\\Windows\\System32' : '/usr/bin',
    HOME: '/home/u',
    SystemRoot: 'C:\\Windows',
    SQL_SENTINEL_PASSWORD: SENTINEL,
  };
  const provider = createCommandSecretProvider({
    spawn,
    execFile,
    kill,
    platform,
    env,
    allowedEnv: [],
    cwd: platform === 'win32' ? 'C:\\Users\\u\\AppData\\Local\\Temp' : '/tmp',
    timeoutMs: 1000,
    maxStdoutBytes: 64,
    clock,
    ...overrides,
  });
  return { provider, spawns, kills, execs, clock };
}

const HELPER = { linux: '/opt/helpers/secret', win32: 'C:\\tools\\secret.exe' };
const refFor = (platform) => ({ command: [HELPER[platform], '--entry', ARG_SENTINEL] });
const resolveWith = (h, platform = 'linux', key = 'alpha/read', options = {}) =>
  h.provider.resolve(refFor(platform), { key, label: LABEL, ...options });

/** Every place a caller or a log line could read an error from. */
function surfaces(error) {
  const own = Object.getOwnPropertyNames(error).map((name) => String(error[name]));
  return [error.message, String(error), JSON.stringify(error), JSON.stringify(own), ...own];
}

function assertNoContent(error) {
  const escaped = JSON.stringify(SENTINEL).slice(1, -1);
  for (const surface of surfaces(error)) {
    for (const needle of [SENTINEL, escaped, 'sentinel-7c', ARG_SENTINEL, HELPER.linux, HELPER.win32]) {
      assert.equal(surface.includes(needle), false, `error surface leaks ${needle}: ${surface}`);
    }
  }
  assert.ok(error.message.includes(LABEL), `message names the reference: ${error.message}`);
}

describe('the command secret provider: argv rules', () => {
  const refused = {
    linux: [
      ['a relative argv[0]', ['helpers/secret'], 'secret-command-relative'],
      ['a drive-relative argv[0]', ['\\x'], 'secret-command-relative'],
      ['an empty array', [], 'secret-command-invalid'],
      ['an empty element', ['/opt/helpers/secret', ''], 'secret-command-invalid'],
    ],
    win32: [
      ['a relative argv[0]', ['helpers\\secret.exe'], 'secret-command-relative'],
      ['a drive-relative argv[0]', ['\\x'], 'secret-command-relative'],
      ['a drive-qualified relative argv[0]', ['C:secret.exe'], 'secret-command-relative'],
      ['an empty array', [], 'secret-command-invalid'],
      ['an empty element', ['C:\\tools\\secret.exe', ''], 'secret-command-invalid'],
    ],
  };
  for (const [platform, cases] of Object.entries(refused)) {
    for (const [name, command, code] of cases) {
      it(`CMD-ARGV ${platform}: refuses ${name} with zero spawns`, async () => {
        const h = harness({ platform });
        await assert.rejects(h.provider.resolve({ command }, { key: 'k', label: LABEL }), (error) => {
          assert.ok(error instanceof SecretCommandError);
          assert.equal(error.code, code);
          assert.equal(error.soft, false);
          return true;
        });
        assert.equal(h.spawns.length, 0);
      });
    }
  }

  for (const target of ['x.bat', 'x.cmd', 'x.BAT', 'x.Cmd', 'x.cmd.', 'x.bat ', 'x.cmd. .']) {
    it(`CMD-ARGV win32: refuses the batch target ${JSON.stringify(target)} naming the fix, with zero spawns`, async () => {
      const h = harness({ platform: 'win32' });
      await assert.rejects(h.provider.resolve({ command: [`C:\\tools\\${target}`] }, { key: 'k', label: LABEL }), (error) => {
        assert.equal(error.code, 'secret-command-batch');
        assert.match(error.message, /executable/);
        assert.match(error.message, /absolute node or pwsh/);
        assert.equal(error.message.includes('tools'), false, error.message);
        return true;
      });
      assert.equal(h.spawns.length, 0);
    });
  }

  for (const target of ['C:\\tools\\x.cmd::$DATA', 'C:\\tools\\x.cmd:stream', 'C:\\tools\\secret.exe:alt', '\\\\?\\C:\\tools\\x.bat::$DATA', '\\\\host\\share\\x.cmd:s']) {
    it(`CMD-ARGV win32: refuses the stream-suffixed target ${JSON.stringify(target)} with zero spawns`, async () => {
      const h = harness({ platform: 'win32' });
      await assert.rejects(h.provider.resolve({ command: [target] }, { key: 'k', label: LABEL }), { code: 'secret-command-batch', soft: false });
      assert.equal(h.spawns.length, 0);
    });
  }

  for (const target of ['C:\\tools\\secret.exe', '\\\\?\\C:\\tools\\secret.exe', '\\\\host\\share\\secret.exe']) {
    it(`CMD-ARGV win32: accepts the plain target ${JSON.stringify(target)}`, async () => {
      const h = harness({ platform: 'win32' });
      assert.equal(await h.provider.resolve({ command: [target] }, { key: 'k', label: LABEL }), 'v');
      assert.equal(h.spawns.length, 1);
    });
  }

  it('CMD-ARGV a working directory that cannot be prepared fails as a spawn, hard, with zero spawns', async () => {
    const h = harness({ cwd: () => Promise.reject(new Error('EACCES')) });
    await assert.rejects(resolveWith(h), { code: 'secret-command-spawn-failed', soft: false });
    assert.equal(h.spawns.length, 0);
  });

  it('CMD-ARGV a prepared working directory is where the helper runs', async () => {
    const h = harness({ cwd: async () => '/run/user/1000/helper' });
    assert.equal(await resolveWith(h), 'v');
    assert.equal(h.spawns[0].options.cwd, '/run/user/1000/helper');
  });

  it('CMD-ARGV close while the working directory is being prepared ends the fetch with no spawn', async () => {
    let ready;
    const h = harness({ cwd: () => new Promise((resolve) => (ready = resolve)) });
    const pending = resolveWith(h);
    await new Promise((resolve) => setImmediate(resolve));
    await h.provider.close();
    ready('/run/user/1000/helper');
    await assert.rejects(pending, { code: 'secret-command-closed' });
    assert.equal(h.spawns.length, 0);
  });

  it('CMD-ARGV linux: a .cmd name is an ordinary file off win32', async () => {
    const h = harness();
    assert.equal(await h.provider.resolve({ command: ['/opt/helpers/x.cmd'] }, { key: 'k', label: LABEL }), 'v');
    assert.equal(h.spawns.length, 1);
  });

  for (const platform of ['linux', 'win32']) {
    it(`CMD-ARGV ${platform}: an accepted call passes argv as an array with no shell and stderr ignored`, async () => {
      const h = harness({ platform });
      assert.equal(await resolveWith(h, platform), 'v');
      assert.equal(h.spawns.length, 1);
      const [{ file, args, options }] = h.spawns;
      assert.equal(file, HELPER[platform]);
      assert.deepEqual(args, ['--entry', ARG_SENTINEL]);
      assert.notEqual(options.shell, true);
      assert.deepEqual(options.stdio, ['ignore', 'pipe', 'ignore']);
      assert.equal(options.windowsHide, true);
      assert.equal(options.detached, platform !== 'win32');
      assert.equal('timeout' in options, false);
      assert.equal(options.cwd, platform === 'win32' ? 'C:\\Users\\u\\AppData\\Local\\Temp' : '/tmp');
      assert.equal(Object.hasOwn(options.env, 'SQL_SENTINEL_PASSWORD'), false);
      assert.equal(options.env.PATH, platform === 'win32' ? 'C:\\Windows\\System32' : '/usr/bin');
    });
  }

  it('CMD-ARGV describe returns the kind and argument count and no argv element', () => {
    const h = harness();
    const description = h.provider.describe({ command: [HELPER.linux, '--entry', ARG_SENTINEL], cacheLastKnownGood: true });
    assert.deepEqual(description, { kind: 'command', argumentCount: 2, cacheLastKnownGood: true });
  });

  for (const missing of ['timeoutMs', 'maxStdoutBytes', 'cwd', 'clock']) {
    it(`CMD-ARGV construction refuses a missing ${missing}`, () => {
      assert.throws(() => harness({ [missing]: undefined }), TypeError);
    });
  }
});

describe('the command secret provider: exit-code contract', () => {
  it('CMD-EXIT the soft exit code is the 75 the contract section states', () => {
    assert.equal(SOFT_EXIT_CODE, 75);
  });

  for (const [name, stdout] of [
    ['a trailing LF', 'v\n'],
    ['a trailing CRLF', 'v\r\n'],
  ]) {
    it(`CMD-EXIT exit 0 with ${name} gives the value`, async () => {
      const h = harness({ behave: (child) => child.succeed(stdout) });
      assert.equal(await resolveWith(h), 'v');
    });
  }

  const failures = [
    ['the soft exit code', (child) => child.finish(SOFT_EXIT_CODE, null, SENTINEL), { code: 'secret-command-soft-exit', soft: true, exitCode: 75 }],
    ['exit 1', (child) => child.finish(1, null, SENTINEL), { code: 'secret-command-exit', soft: false, exitCode: 1 }],
    ['exit 2', (child) => child.finish(2, null, SENTINEL), { code: 'secret-command-exit', soft: false, exitCode: 2 }],
    ['a foreign signal', (child) => child.finish(null, 'SIGTERM', SENTINEL), { code: 'secret-command-signal', soft: false, signal: 'SIGTERM' }],
    ['extra lines', (child) => child.succeed(`${SENTINEL}\n${SENTINEL}\n`), { code: 'secret-command-output-lines', soft: false, exitCode: 0 }],
    ['a bare CR inside the value', (child) => child.succeed(`${SENTINEL}\r${SENTINEL}`), { code: 'secret-command-output-lines', soft: false }],
    ['empty stdout', (child) => child.succeed('\n'), { code: 'secret-command-output-empty', soft: false, exitCode: 0 }],
  ];
  for (const [name, behave, expected] of failures) {
    it(`CMD-EXIT ${name} is ${expected.soft ? 'soft' : 'hard'} and its error holds no content`, async () => {
      const h = harness({ behave });
      await assert.rejects(resolveWith(h), (error) => {
        assert.ok(error instanceof SecretCommandError);
        for (const [property, value] of Object.entries(expected)) assert.equal(error[property], value, property);
        assert.equal(error.timedOut, false);
        assert.ok(SECRET_COMMAND_CODES.includes(error.code));
        assertNoContent(error);
        return true;
      });
    });
  }

  for (const platform of ['linux', 'win32']) {
    it(`CMD-EXIT ${platform}: stdout over the cap is hard, holds no content and records one tree kill of the fake PID`, async () => {
      const h = harness({ platform, behave: (child) => setImmediate(() => child.stdout.write(SENTINEL.repeat(10))) });
      await assert.rejects(resolveWith(h, platform), (error) => {
        assert.equal(error.code, 'secret-command-output-too-large');
        assert.equal(error.soft, false);
        assertNoContent(error);
        return true;
      });
      if (platform === 'win32') {
        assert.deepEqual(h.execs, [{ file: 'C:\\Windows\\System32\\taskkill.exe', args: ['/pid', String(FAKE_PID), '/T', '/F'] }]);
        assert.deepEqual(h.kills, []);
      } else {
        assert.deepEqual(h.kills, [{ pid: -FAKE_PID, signal: 'SIGKILL' }]);
        assert.deepEqual(h.execs, []);
      }
    });
  }

  it('CMD-EXIT a spawn error is hard and holds no argv element', async () => {
    const h = harness({
      behave: (child) =>
        setImmediate(() => child.emit('error', Object.assign(new Error(`spawn ${HELPER.linux} ENOENT`), { path: HELPER.linux, spawnargs: [ARG_SENTINEL] }))),
    });
    await assert.rejects(resolveWith(h), (error) => {
      assert.equal(error.code, 'secret-command-spawn-failed');
      assert.equal(error.soft, false);
      assertNoContent(error);
      return true;
    });
  });

  it('CMD-EXIT a synchronous spawn throw is hard and holds no argv element', async () => {
    const h = harness({
      spawn: () => {
        throw new Error(`spawn ${ARG_SENTINEL} EINVAL`);
      },
    });
    await assert.rejects(resolveWith(h), (error) => {
      assert.equal(error.code, 'secret-command-spawn-failed');
      assertNoContent(error);
      return true;
    });
  });
});

describe('the command secret provider: single flight', () => {
  it('CMD-FLIGHT five concurrent resolves of one key spawn one child, and a later resolve spawns none', async () => {
    const h = harness();
    const values = await Promise.all(Array.from({ length: 5 }, () => resolveWith(h)));
    assert.deepEqual(values, ['v', 'v', 'v', 'v', 'v']);
    assert.equal(h.spawns.length, 1);
    assert.equal(await resolveWith(h), 'v');
    assert.equal(h.spawns.length, 1);
  });

  it('CMD-FLIGHT an aborted waiter rejects while the shared fetch resolves for a later caller', async () => {
    let release;
    const h = harness({ behave: (child) => (release = () => child.succeed('v\n')) });
    const controller = new AbortController();
    const abandoned = resolveWith(h, 'linux', 'alpha/read', { signal: controller.signal });
    controller.abort();
    await assert.rejects(abandoned, (error) => error.code === 'secret-command-abandoned' && error.soft === false);
    assert.deepEqual(h.kills, []);
    release();
    assert.equal(await resolveWith(h), 'v');
    assert.equal(h.spawns.length, 1);
  });

  it('CMD-FLIGHT a waiter whose signal is already aborted rejects without spawning', async () => {
    const h = harness();
    await assert.rejects(resolveWith(h, 'linux', 'alpha/read', { signal: AbortSignal.abort() }), { code: 'secret-command-abandoned' });
    assert.equal(h.spawns.length, 0);
  });

  it('CMD-FLIGHT key B resolves while key A hangs', async () => {
    const h = harness({ behave: (child, count) => (count === 1 ? undefined : child.succeed('b\n')) });
    const hung = resolveWith(h, 'linux', 'alpha/read');
    assert.equal(await resolveWith(h, 'linux', 'beta/read'), 'b');
    hung.catch(() => {});
    await h.provider.close();
  });

  for (const platform of ['linux', 'win32']) {
    it(`CMD-FLIGHT ${platform}: a hang ends at timeoutMs as a soft timeout with one recorded tree kill`, async () => {
      const h = harness({ platform, behave: () => {} });
      const hung = resolveWith(h, platform);
      let settled = false;
      hung.then(
        () => (settled = true),
        () => (settled = true),
      );
      h.clock.advance(999);
      await new Promise((resolve) => setImmediate(resolve));
      assert.equal(settled, false);
      h.clock.advance(1);
      await assert.rejects(hung, (error) => {
        assert.equal(error.code, 'secret-command-timeout');
        assert.equal(error.timedOut, true);
        assert.equal(error.soft, true);
        assertNoContent(error);
        return true;
      });
      if (platform === 'win32') {
        assert.deepEqual(h.execs, [{ file: 'C:\\Windows\\System32\\taskkill.exe', args: ['/pid', String(FAKE_PID), '/T', '/F'] }]);
        assert.deepEqual(h.kills, []);
      } else {
        assert.deepEqual(h.kills, [{ pid: -FAKE_PID, signal: 'SIGKILL' }]);
        assert.deepEqual(h.execs, []);
      }
      assert.deepEqual(h.spawns[0].child.directKills, []);
    });
  }

  it('CMD-FLIGHT close ends an in-flight fetch with one recorded tree kill and refuses later resolves', async () => {
    const h = harness({ behave: () => {} });
    const hung = resolveWith(h);
    await h.provider.close();
    await assert.rejects(hung, { code: 'secret-command-closed' });
    assert.deepEqual(h.kills, [{ pid: -FAKE_PID, signal: 'SIGKILL' }]);
    await assert.rejects(resolveWith(h), { code: 'secret-command-closed' });
    assert.equal(h.spawns.length, 1);
    assert.equal(h.clock.pending(), 0);
  });

});

describe('the command secret provider: a tree it cannot reach', () => {
  /** Times out a hung child and returns the error and the child. */
  async function timeOut(h, platform = 'linux') {
    const hung = resolveWith(h, platform);
    h.clock.advance(1000);
    const error = await hung.then(
      () => assert.fail('the hung fetch resolved'),
      (rejection) => rejection,
    );
    return { error, child: h.spawns[0].child };
  }

  const assertUnclean = ({ error, child }) => {
    assert.equal(error.code, 'secret-command-timeout-unclean');
    assert.equal(error.soft, false);
    assert.equal(error.timedOut, true);
    assertNoContent(error);
    assert.equal(child.stdout.destroyed, true, 'stdout destroyed');
    assert.equal(child.stderr.destroyed, true, 'stderr destroyed');
  };

  it('CMD-UNCLEAN a child with no positive PID gets no kill and ends hard with its streams destroyed', async () => {
    const h = harness({
      behave: (child) => {
        child.pid = undefined;
      },
    });
    assertUnclean(await timeOut(h));
    assert.deepEqual(h.kills, []);
    assert.deepEqual(h.execs, []);
  });

  it('CMD-UNCLEAN linux: a group kill that finds no process ends hard with the streams destroyed', async () => {
    const h = harness({ behave: () => {}, killError: Object.assign(new Error('kill ESRCH'), { code: 'ESRCH' }) });
    assertUnclean(await timeOut(h));
    assert.deepEqual(h.kills, [{ pid: -FAKE_PID, signal: 'SIGKILL' }]);
  });

  it('CMD-UNCLEAN win32: a failing taskkill ends hard, destroys the streams and falls back to a direct kill', async () => {
    const h = harness({ platform: 'win32', behave: () => {}, taskkillError: Object.assign(new Error('taskkill exited 128'), { code: 128 }) });
    const outcome = await timeOut(h, 'win32');
    assertUnclean(outcome);
    assert.equal(h.execs.length, 1);
    assert.equal(outcome.child.directKills.length, 1);
  });

  it('CMD-UNCLEAN win32: with no SystemRoot to find taskkill, the call ends hard with the streams destroyed', async () => {
    const h = harness({ platform: 'win32', behave: () => {}, env: { PATH: 'C:\\Windows\\System32' } });
    assertUnclean(await timeOut(h, 'win32'));
    assert.deepEqual(h.execs, []);
  });

  // After 'exit' the PID may already name another process, so taskkill by PID could end it.
  it("CMD-UNCLEAN win32: after the child's exit, a descendant holding stdout open past the timeout ends hard with no taskkill", async () => {
    const exited = [];
    const h = harness({ platform: 'win32', behave: (child) => setImmediate(() => exited.push(child.emit('exit', 0, null))) });
    const hung = resolveWith(h, 'win32');
    await new Promise((resolve) => setImmediate(resolve));
    assert.equal(exited.length, 1, 'the direct child exited before the timeout');
    h.clock.advance(1000);
    const error = await hung.then(
      () => assert.fail('the hung fetch resolved'),
      (rejection) => rejection,
    );
    assertUnclean({ error, child: h.spawns[0].child });
    assert.deepEqual(h.execs, [], 'no taskkill names a PID that may have been reused');
    assert.deepEqual(h.spawns[0].child.directKills, []);
  });

  it('CMD-UNCLEAN linux: after the child exits, the group kill still runs, since the group id is not reused while a member lives', async () => {
    const h = harness({ behave: (child) => setImmediate(() => child.emit('exit', 0, null)) });
    const hung = resolveWith(h);
    await new Promise((resolve) => setImmediate(resolve));
    h.clock.advance(1000);
    await assert.rejects(hung, { code: 'secret-command-timeout', soft: true });
    assert.deepEqual(h.kills, [{ pid: -FAKE_PID, signal: 'SIGKILL' }]);
  });
});

describe('the command secret provider: re-fetch', () => {
  it('CMD-REFETCH invalidate after a memo costs one spawn for three concurrent resolves', async () => {
    const h = harness();
    assert.equal(await resolveWith(h), 'v');
    h.provider.invalidate('alpha/read');
    await Promise.all([resolveWith(h), resolveWith(h), resolveWith(h)]);
    assert.equal(h.spawns.length, 2);
  });

  it('CMD-REFETCH invalidate during an in-flight fetch is a no-op', async () => {
    const h = harness();
    const inFlight = resolveWith(h);
    h.provider.invalidate('alpha/read');
    assert.equal(await inFlight, 'v');
    assert.equal(await resolveWith(h), 'v');
    assert.equal(h.spawns.length, 1);
  });

  it('CMD-REFETCH invalidate of an unknown key is a no-op', async () => {
    const h = harness();
    assert.equal(await resolveWith(h), 'v');
    h.provider.invalidate('beta/read');
    assert.equal(await resolveWith(h), 'v');
    assert.equal(h.spawns.length, 1);
  });

  it('CMD-REFETCH a failed fetch is not memoized', async () => {
    const h = harness({ behave: (child, count) => (count === 1 ? child.finish(1, null) : child.succeed('v\n')) });
    await assert.rejects(resolveWith(h), { code: 'secret-command-exit' });
    assert.equal(await resolveWith(h), 'v');
    assert.equal(h.spawns.length, 2);
  });
});
