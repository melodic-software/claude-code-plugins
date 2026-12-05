import assert from 'node:assert/strict';
import { execFile } from 'node:child_process';
import { mkdirSync, mkdtempSync, readdirSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, join } from 'node:path';
import { after, describe, it } from 'node:test';
import { promisify } from 'node:util';
import { createSecretCache } from '../../../src/adapters/secret/cache.mjs';
import { NUMERIC_SIDS, checkSddl, createWindowsAcl, parseVerifyOutput } from '../../../src/adapters/secret/windows-acl.mjs';

const ENTRA_USER = 'S-1-12-1-1111111111-2222222222-3333333333-4444444444';
const DOMAIN_USER = 'S-1-5-21-1000000001-1000000002-1000000003-1001';
const OTHER_USER = 'S-1-5-21-1000000001-1000000002-1000000003-1002';
const LOCAL_ADMIN = 'S-1-5-21-1000000001-1000000002-1000000003-500';

describe('checkSddl', () => {
  const accepted = [
    ['the user and SYSTEM by alias', ENTRA_USER, `O:${ENTRA_USER}D:P(A;;FA;;;${ENTRA_USER})(A;;FA;;;SY)`],
    ['the user and SYSTEM by number', ENTRA_USER, `O:${ENTRA_USER}D:P(A;;FA;;;${ENTRA_USER})(A;;FA;;;S-1-5-18)`],
    ['a domain-shaped user with inheritable directory grants and AI', DOMAIN_USER, `O:${DOMAIN_USER}D:PAI(A;OICI;FA;;;${DOMAIN_USER})(A;OICI;FA;;;SY)`],
  ];
  for (const [name, user, sddl] of accepted) {
    it(`ACL-SDDL accepts ${name}`, () => assert.equal(checkSddl(sddl, user), true));
  }

  const base = (owner, flags, extra) => `O:${owner}D:${flags}(A;;FA;;;${ENTRA_USER})(A;;FA;;;SY)${extra}`;
  const refused = [
    ['a DACL without P', base(ENTRA_USER, 'AI', '')],
    ['an inherited ACE', `O:${ENTRA_USER}D:P(A;ID;FA;;;${ENTRA_USER})(A;;FA;;;SY)`],
    ['a deny ACE', base(ENTRA_USER, 'P', `(D;;FA;;;${OTHER_USER})`)],
    ['an Everyone ACE by number', base(ENTRA_USER, 'P', '(A;;FR;;;S-1-1-0)')],
    ['an Everyone ACE by alias WD', base(ENTRA_USER, 'P', '(A;;FR;;;WD)')],
    ['an Administrators ACE by number', base(ENTRA_USER, 'P', '(A;;FA;;;S-1-5-32-544)')],
    ['an Administrators ACE by alias BA', base(ENTRA_USER, 'P', '(A;;FA;;;BA)')],
    ['owner Administrators by number', base('S-1-5-32-544', 'P', '')],
    ['owner Administrators by alias O:BA', base('BA', 'P', '')],
    ['owner another user', base(OTHER_USER, 'P', '')],
    ['an ACE for another user', base(ENTRA_USER, 'P', `(A;;FR;;;${OTHER_USER})`)],
    ['an empty SDDL', ''],
    ['an unparsable SDDL', 'not an sddl'],
    ['a DACL with no access control flag', `O:${ENTRA_USER}D:NO_ACCESS_CONTROL`],
    ['an ACE with too few fields', `O:${ENTRA_USER}D:P(A;;FA;;)`],
  ];
  for (const [name, sddl] of refused) {
    it(`ACL-SDDL refuses ${name}`, () => assert.equal(checkSddl(sddl, ENTRA_USER), false));
  }

  it('ACL-SDDL refuses when the user SID is malformed', () => {
    assert.equal(checkSddl(`O:SYD:P(A;;FA;;;SY)`, 'SY'), false);
  });

  it('ACL-SDDL refuses an LA alias even for a RID-500 user: aliases resolve on Windows, never by guess', () => {
    assert.equal(checkSddl('O:LAD:PAI(A;OICI;FA;;;SY)(A;OICI;FA;;;LA)', LOCAL_ADMIN), false);
  });

  it('ACL-SDDL accepts a RID-500 user once its SID is numeric', () => {
    assert.equal(checkSddl(`O:${LOCAL_ADMIN}D:PAI(A;OICI;FA;;;SY)(A;OICI;FA;;;${LOCAL_ADMIN})`, LOCAL_ADMIN), true);
  });

  it('ACL-SDDL refuses a numeric RID-500 owner that is not the user', () => {
    assert.equal(checkSddl(`O:${LOCAL_ADMIN}D:PAI(A;OICI;FA;;;SY)(A;OICI;FA;;;${DOMAIN_USER})`, DOMAIN_USER), false);
  });
});

describe('parseVerifyOutput', () => {
  it('ACL-SDDL reads the user SID and SDDL lines', () => {
    assert.deepEqual(parseVerifyOutput(`user=${ENTRA_USER}\r\nsddl=O:${ENTRA_USER}D:P(A;;FA;;;SY)\r\n`), {
      userSid: ENTRA_USER,
      sddl: `O:${ENTRA_USER}D:P(A;;FA;;;SY)`,
    });
  });

  const malformed = [
    ['empty output', ''],
    ['a missing SDDL line', `user=${ENTRA_USER}\n`],
    ['an extra line', `user=${ENTRA_USER}\nsddl=O:SYD:P\nmore\n`],
    ['lines out of order', `sddl=O:SYD:P\nuser=${ENTRA_USER}\n`],
    ['a malformed user SID', 'user=someone\nsddl=O:SYD:P\n'],
    ['an empty SDDL', `user=${ENTRA_USER}\nsddl=\n`],
    ['a non-string', undefined],
  ];
  for (const [name, text] of malformed) {
    it(`ACL-SDDL parseVerifyOutput refuses ${name}`, () => assert.equal(parseVerifyOutput(text), undefined));
  }
});

describe('owner handling under an elevated token', () => {
  it('ACL-SDDL refuses verify output whose owner is Administrators', () => {
    const parsed = parseVerifyOutput(`user=${ENTRA_USER}\nsddl=O:BAD:P(A;;FA;;;${ENTRA_USER})(A;;FA;;;SY)\n`);
    assert.equal(parsed.sddl.startsWith('O:BA'), true);
    assert.equal(checkSddl(parsed.sddl, parsed.userSid), false);
  });

  /**
   * A scripted Windows: icacls calls are recorded, and each object reads its own owner, by default
   * Administrators (what an elevated token's new objects get), until /setowner runs on it.
   * `setOwnerWorks: false` models a /setowner that exits 0 and changes nothing.
   */
  function elevatedWindows({ owners = {}, setOwnerWorks = true } = {}) {
    const icaclsCalls = [];
    const scripts = [];
    const ownerOf = new Map(Object.entries(owners));
    const execFile = (file, args, options, callback) => {
      const name = file.split('\\').pop().toLowerCase();
      if (name === 'whoami.exe') return setImmediate(() => callback(null, `"azuread\\someone","${ENTRA_USER}"\r\n`, ''));
      if (name === 'icacls.exe') {
        icaclsCalls.push(args.slice(1));
        if (args.includes('/setowner') && setOwnerWorks) ownerOf.set(args[0], ENTRA_USER);
        return setImmediate(() => callback(null, '', ''));
      }
      scripts.push(args.at(-1));
      const target = options.env.SQL_SERVER_ACL_TARGET;
      const sddl = `O:${ownerOf.get(target) ?? 'BA'}D:PAI(A;OICI;FA;;;SY)(A;OICI;FA;;;${ENTRA_USER})`;
      return setImmediate(() => callback(null, `user=${ENTRA_USER}\nsddl=${sddl}\n`, ''));
    };
    return { acl: createWindowsAcl({ execFile, env: { SystemRoot: 'C:\\Windows' }, timeoutMs: 1000 }), icaclsCalls, scripts };
  }

  it('ACL-OWNER every descriptor read turns SID aliases into numbers before the check', async () => {
    const { acl, scripts } = elevatedWindows({ owners: { 'C:\\cache\\f.tmp': ENTRA_USER } });
    assert.equal(await acl.verify('C:\\cache\\f.tmp'), true);
    assert.equal(scripts.length, 1);
    assert.ok(scripts[0].includes(NUMERIC_SIDS), 'the inspect script carries the alias rewrite');
  });

  it('ACL-OWNER protectFile sets the user as owner of an Administrators-owned file even when the directory was already the user\'s', async () => {
    const { acl, icaclsCalls } = elevatedWindows({ owners: { 'C:\\cache': ENTRA_USER } });
    await acl.protectDirectory('C:\\cache');
    assert.equal(icaclsCalls.some((args) => args.includes('/setowner')), false, 'the directory needed no new owner');
    icaclsCalls.length = 0;
    await acl.protectFile('C:\\cache\\f.tmp');
    assert.deepEqual(icaclsCalls, [
      ['/reset'],
      ['/inheritance:r', '/grant:r', `*${ENTRA_USER}:F`, '*S-1-5-18:F'],
      ['/setowner', `*${ENTRA_USER}`],
    ]);
  });

  it('ACL-OWNER protectFile resets, then grants, and runs no /setowner on a file the user already owns', async () => {
    const { acl, icaclsCalls } = elevatedWindows({ owners: { 'C:\\cache\\f.tmp': ENTRA_USER } });
    await acl.protectFile('C:\\cache\\f.tmp');
    assert.deepEqual(icaclsCalls, [['/reset'], ['/inheritance:r', '/grant:r', `*${ENTRA_USER}:F`, '*S-1-5-18:F']]);
  });

  it('ACL-OWNER protectFile fails when the file still does not verify after /setowner', async () => {
    const { acl } = elevatedWindows({ setOwnerWorks: false });
    await assert.rejects(acl.protectFile('C:\\cache\\f.tmp'), /could not be made owner-only/);
  });

  it('ACL-OWNER protectDirectory resets, grants, then sets the user as owner when Administrators owns the directory', async () => {
    const { acl, icaclsCalls } = elevatedWindows();
    await acl.protectDirectory('C:\\cache');
    assert.deepEqual(icaclsCalls, [
      ['/reset'],
      ['/inheritance:r', '/grant:r', `*${ENTRA_USER}:(OI)(CI)F`, '*S-1-5-18:(OI)(CI)F'],
      ['/setowner', `*${ENTRA_USER}`],
    ]);
  });

  it('ACL-OWNER protectFile also sets the user as owner after the directory needed it', async () => {
    const { acl, icaclsCalls } = elevatedWindows();
    await acl.protectDirectory('C:\\cache');
    icaclsCalls.length = 0;
    await acl.protectFile('C:\\cache\\f.tmp');
    assert.deepEqual(icaclsCalls, [
      ['/reset'],
      ['/inheritance:r', '/grant:r', `*${ENTRA_USER}:F`, '*S-1-5-18:F'],
      ['/setowner', `*${ENTRA_USER}`],
    ]);
  });
});

const WIN = process.platform === 'win32';
const run = promisify(execFile);
const SYSTEM32 = WIN ? join(process.env.SystemRoot, 'System32') : '';
const icacls = (...args) => run(join(SYSTEM32, 'icacls.exe'), args, { windowsHide: true });

/** An independent read of a descriptor with SID aliases resolved: the test's own PowerShell call, not the module's. */
async function descriptorOf(target) {
  const env = Object.fromEntries(Object.entries(process.env).filter(([name]) => name.toUpperCase() !== 'PSMODULEPATH'));
  env.ACL_TEST_TARGET = target;
  const script =
    '$t = $env:ACL_TEST_TARGET; ' +
    'if ([System.IO.Directory]::Exists($t)) { $s = [System.IO.Directory]::GetAccessControl($t) } else { $s = [System.IO.File]::GetAccessControl($t) }; ' +
    "$d = $s.GetSecurityDescriptorSddlForm('Access, Owner'); " +
    "$d =[regex]::Replace($d, '(?<=^O:|;)[A-Z]{2}(?=D:|\\))', [System.Text.RegularExpressions.MatchEvaluator] { param($m) ([System.Security.Principal.SecurityIdentifier]$m.Value).Value }); " +
    "[Console]::Out.Write([System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value + '|' + $d)";
  const shell = join(SYSTEM32, 'WindowsPowerShell', 'v1.0', 'powershell.exe');
  const { stdout } = await run(shell, ['-NoLogo', '-NoProfile', '-NonInteractive', '-Command', script], { env, windowsHide: true });
  const [user, sddl] = stdout.trim().split('|');
  const owner = /^O:([^D]+)D:/.exec(sddl)?.[1];
  const aces = [...sddl.matchAll(/\(([^()]*)\)/g)].map(([, ace]) => ace.split(';'));
  return { user, owner, aces };
}

const dirs = [];
after(() => dirs.forEach((dir) => rmSync(dir, { recursive: true, force: true })));
const tempDir = () => {
  const dir = mkdtempSync(join(tmpdir(), 'sql-server-acl-'));
  dirs.push(dir);
  return dir;
};

/** The real helper, with every icacls call recorded by its arguments. */
function recordedAcl() {
  const icaclsCalls = [];
  const recording = (file, args, options, callback) => {
    if (basename(file).toLowerCase() === 'icacls.exe') icaclsCalls.push(args.slice(1));
    return execFile(file, args, options, callback);
  };
  return { acl: createWindowsAcl({ execFile: recording, env: process.env, timeoutMs: 20000 }), icaclsCalls };
}

const trustees = (aces) => aces.map((ace) => ace[5]);
const onlyUserAndSystem = ({ user, aces }) => trustees(aces).every((sid) => sid === user || sid === 'SY' || sid === 'S-1-5-18');

describe('the Windows ACL helper on this machine', { skip: !WIN && 'Windows only' }, () => {
  it('ACL-WIN protectDirectory leaves a directory that verifies and names only the user and SYSTEM', async (t) => {
    const { acl, icaclsCalls } = recordedAcl();
    const dir = join(tempDir(), 'cache');
    mkdirSync(dir);
    const before = await descriptorOf(dir);
    const ownerClass = before.owner === before.user ? 'user SID' : before.owner === 'S-1-5-32-544' ? 'Administrators' : 'another principal';
    t.diagnostic(`owner class of a fresh directory: ${ownerClass}; user is RID 500: ${/-500$/.test(before.user) ? 'yes' : 'no'}`);
    await acl.protectDirectory(dir);
    assert.equal(await acl.verify(dir), true);
    const descriptor = await descriptorOf(dir);
    assert.ok(onlyUserAndSystem(descriptor), 'the directory names a trustee other than the user and SYSTEM');
    assert.ok(trustees(descriptor.aces).includes(descriptor.user), 'the directory grants the user');
    assert.equal(descriptor.owner, descriptor.user, 'the directory owner is the user');
    const setOwner = icaclsCalls.some((args) => args.includes('/setowner'));
    t.diagnostic(`/setowner ran: ${setOwner ? 'yes' : 'no'}`);
  });

  it('ACL-WIN the inspect rewrite reads this machine\'s RID-500 Administrator as its number, not LA', async () => {
    const shell = join(SYSTEM32, 'WindowsPowerShell', 'v1.0', 'powershell.exe');
    const script = [
      "$ErrorActionPreference = 'Stop'",
      "$sddl = (New-Object System.Security.AccessControl.RawSecurityDescriptor('O:LAD:P(A;;FA;;;LA)(A;;FA;;;SY)')).GetSddlForm('Access, Owner')",
      NUMERIC_SIDS,
      "[Console]::Out.Write([System.Security.Principal.SecurityIdentifier]::new('LA').Value + '|' + $sddl)",
    ].join('; ');
    const { stdout } = await run(shell, ['-NoLogo', '-NoProfile', '-NonInteractive', '-Command', script], { windowsHide: true });
    const [admin, sddl] = stdout.split('|');
    assert.match(admin, /^S-1-5-21-\d+-\d+-\d+-500$/);
    assert.equal(sddl, `O:${admin}D:P(A;;FA;;;${admin})(A;;FA;;;S-1-5-18)`);
    assert.equal(checkSddl(sddl, admin), true);
  });

  it('ACL-WIN a cache write leaves a file that verifies after the rename and carries no inherited ACE', async () => {
    const { acl } = recordedAcl();
    const dir = join(tempDir(), 'cache');
    const cache = createSecretCache({ dir, platform: 'win32', acl });
    await cache.write('alpha/read', 'sentinel-7c-acl-1');
    const [file] = readdirSync(dir);
    assert.equal(await acl.verify(join(dir, file)), true);
    const descriptor = await descriptorOf(join(dir, file));
    assert.ok(onlyUserAndSystem(descriptor), 'the file names a trustee other than the user and SYSTEM');
    assert.equal(descriptor.aces.some((ace) => /ID/.test(ace[1])), false, 'the file carries an inherited ACE');
    assert.deepEqual(await cache.read('alpha/read'), { hit: true, value: 'sentinel-7c-acl-1' });
  });

  it('ACL-WIN an extra Everyone ACE on the file makes the read a miss', async () => {
    const { acl } = recordedAcl();
    const dir = join(tempDir(), 'cache');
    const cache = createSecretCache({ dir, platform: 'win32', acl });
    await cache.write('alpha/read', 'sentinel-7c-acl-2');
    const [file] = readdirSync(dir);
    await icacls(join(dir, file), '/grant', '*S-1-1-0:(R)');
    assert.deepEqual(await cache.read('alpha/read'), { hit: false, reason: 'acl-refused' });
  });

  it('ACL-WIN a file whose inheritance is turned back on makes the read a miss', async () => {
    const { acl } = recordedAcl();
    const dir = join(tempDir(), 'cache');
    const cache = createSecretCache({ dir, platform: 'win32', acl });
    await cache.write('alpha/read', 'sentinel-7c-acl-3');
    const [file] = readdirSync(dir);
    await icacls(join(dir, file), '/inheritance:e');
    assert.deepEqual(await cache.read('alpha/read'), { hit: false, reason: 'acl-refused' });
  });
});
