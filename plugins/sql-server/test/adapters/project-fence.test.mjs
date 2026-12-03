import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, realpathSync, rmSync, symlinkSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, parse, relative, sep } from 'node:path';
import { after, describe, it } from 'node:test';
import { projectInsideRoots, resolveProjectRoot } from '../../src/adapters/config/file.mjs';
import { fenceRefusal, resolveFences } from '../../src/kernel/policy/project-fence.mjs';

const WINDOWS = process.platform === 'win32';
const base = realpathSync.native(mkdtempSync(join(tmpdir(), 'sql-server-fence-')));
after(() => rmSync(base, { recursive: true, force: true }));

const root = join(base, 'allowed');
const project = join(root, 'project');
const outside = join(base, 'outside');
const sibling = join(base, 'allowed-sibling');
for (const dir of [project, join(project, 'sub'), outside, sibling]) mkdirSync(dir, { recursive: true });
/** A directory link: a junction on Windows, which needs no privilege, a symlink elsewhere. */
const link = (target, path) => symlinkSync(target, path, WINDOWS ? 'junction' : 'dir');
const linkedOut = join(root, 'link-out');
link(outside, linkedOut);
const linkedIn = join(outside, 'link-in');
link(project, linkedIn);

/** Whether an environment listing the roots, resolved as a config load resolves them, takes a call from the project. */
const allowed = (projectDir, roots) => {
  const fence = resolveFences({ environments: { e: { allowedProjectRoots: roots } } }, resolveProjectRoot).get('e');
  return fenceRefusal('e', fence, (resolved) => projectInsideRoots(projectDir, resolved)) === undefined;
};

describe('resolveProjectRoot and projectInsideRoots', () => {
  it('allows a project inside a root, at any depth, and the root itself', () => {
    assert.equal(allowed(project, [root]), true);
    assert.equal(allowed(join(project, 'sub'), [root]), true);
    assert.equal(allowed(root, [root]), true);
  });

  it('refuses a project outside every root, a sibling whose name only starts like the root included', () => {
    assert.equal(allowed(outside, [root]), false);
    assert.equal(allowed(sibling, [root]), false);
    assert.equal(allowed(base, [root]), false, 'a parent of the root is not inside it');
  });

  it('resolves the project through a link: a link inside a root to a directory outside is outside', () => {
    assert.equal(allowed(linkedOut, [root]), false);
    assert.deepEqual(projectInsideRoots(linkedOut, [root]).projectDir, realpathSync.native(outside));
  });

  it('resolves the project through a link: a link outside every root to a directory inside is inside', () => {
    assert.equal(allowed(linkedIn, [root]), true);
  });

  it('resolves a root through a link', () => {
    const linkedRoot = join(base, 'root-link');
    link(root, linkedRoot);
    assert.equal(allowed(project, [linkedRoot]), true);
    assert.equal(allowed(outside, [linkedRoot]), false);
  });

  it('reads .. segments and a trailing separator by where they resolve', () => {
    assert.equal(allowed(join(project, '..', '..', 'outside'), [root]), false);
    assert.equal(allowed(`${project}${sep}sub${sep}..`, [root]), true);
    assert.equal(allowed(project, [`${root}${sep}`]), true);
    assert.equal(allowed(outside, [`${root}${sep}..${sep}allowed`]), false);
    assert.equal(allowed(outside, [`${root}${sep}..`]), true, 'a root written with .. means the directory it resolves to');
  });

  it('refuses a project directory that does not resolve, and a list holding a root that does not resolve or is relative', () => {
    assert.deepEqual(projectInsideRoots(join(base, 'missing'), [base]), { allowed: false, projectDir: join(base, 'missing') });
    assert.equal(resolveProjectRoot(join(base, 'missing')), undefined);
    assert.equal(resolveProjectRoot(relative(process.cwd(), root) || '.'), undefined);
    assert.equal(allowed(project, [join(base, 'missing')]), false);
    assert.equal(allowed(project, [relative(process.cwd(), root) || '.']), false);
    assert.equal(allowed(project, [join(base, 'missing'), root]), false, 'a root that does not resolve refuses the environment, whatever the others hold');
  });

  it('reads a relative project directory against the working directory', () => {
    assert.equal(allowed(relative(process.cwd(), project), [root]), true);
  });

  it('on Windows, compares without regard to case and accepts a short-name or a differently cased path to the same place', { skip: !WINDOWS }, () => {
    assert.equal(allowed(project.toUpperCase(), [root.toLowerCase()]), true);
    assert.equal(allowed(outside.toUpperCase(), [root.toLowerCase()]), false);
    assert.equal(allowed(`\\\\?\\${project}`, [root]), true, 'a long-path prefix resolves to the same place');
    // The temporary directory as the system names it may hold 8.3 short names (C:\Users\ABCDEF~1\...); the base above is resolved.
    const asNamed = join(tmpdir(), relative(realpathSync.native(tmpdir()), base));
    assert.equal(allowed(join(asNamed, 'allowed', 'project'), [root]), true);
    assert.equal(allowed(project, [join(asNamed, 'allowed')]), true);
    assert.equal(allowed(join(asNamed, 'outside'), [join(asNamed, 'allowed')]), false);
  });

  it('on Windows, refuses a project on another drive and a UNC path that does not resolve', { skip: !WINDOWS }, () => {
    const { root: drive } = parse(project);
    const other = drive.toUpperCase().startsWith('Z') ? 'Y:\\' : 'Z:\\';
    assert.equal(allowed(project, [other]), false);
    assert.equal(allowed('\\\\no-such-host.invalid\\share\\project', [root]), false);
  });
});
