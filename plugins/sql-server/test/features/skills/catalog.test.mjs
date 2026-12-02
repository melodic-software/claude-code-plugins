import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { loadSkillCatalog } from '../../../src/features/skills/catalog.mjs';

const SERVED = fileURLToPath(new URL('../../fixtures/skills/served/', import.meta.url));
const fixtureBytes = (path) => readFileSync(join(SERVED, ...path.split('/')));
const sha256 = (bytes) => `sha256:${createHash('sha256').update(bytes).digest('hex')}`;
const MIB = 1024 * 1024;
const BODY_MARKER = 'body-marker-text';

const skillMd = (name, { eol = '\n' } = {}) =>
  ['---', `name: ${name}`, `description: Notes for ${name}.`, '---', '', BODY_MARKER, ''].join(eol);

/** Builds a skills root from { '<skill>/<path>': string | Buffer } in a fresh temp directory, runs fn, then removes it. */
function withTree(files, fn) {
  const root = mkdtempSync(join(tmpdir(), 'sql-server-skills-'));
  try {
    for (const [path, content] of Object.entries(files)) {
      const file = join(root, ...path.split('/'));
      mkdirSync(dirname(file), { recursive: true });
      writeFileSync(file, content);
    }
    const lines = [];
    const catalog = loadSkillCatalog(root, { log: (line) => lines.push(line) });
    return fn({ root, catalog, lines });
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

const servedSkills = (catalog) => catalog.skills.map((skill) => skill.frontmatter.name);

function isDeepFrozen(value, seen = new Set()) {
  if ((typeof value !== 'object' && typeof value !== 'function') || value === null || seen.has(value)) return true;
  seen.add(value);
  return Object.isFrozen(value) && Object.values(value).every((child) => isDeepFrozen(child, seen));
}

describe('the skill catalog over the committed fixture tree', () => {
  const lines = [];
  const catalog = loadSkillCatalog(SERVED, { log: (line) => lines.push(line) });

  it('lists one resource per file, with the frontmatter name and description on each SKILL.md', () => {
    assert.deepEqual(catalog.resources, [
      {
        uri: 'skill://alpha-guide/SKILL.md',
        name: 'alpha-guide',
        description: 'Reads the alpha tables in the app database: list them, then query one.',
        mimeType: 'text/markdown',
        size: fixtureBytes('alpha-guide/SKILL.md').length,
      },
      { uri: 'skill://alpha-guide/reference/notes.md', name: 'alpha-guide/reference/notes.md', mimeType: 'text/markdown', size: fixtureBytes('alpha-guide/reference/notes.md').length },
      { uri: 'skill://beta-tips/SKILL.md', name: 'beta-tips', description: 'Tips for reading the beta environment.', mimeType: 'text/markdown', size: fixtureBytes('beta-tips/SKILL.md').length },
    ]);
    assert.deepEqual(lines, []);
  });

  it('gives each skill its verbatim frontmatter and the digest and size of every file', () => {
    assert.deepEqual(catalog.skills[0], {
      uri: 'skill://alpha-guide/SKILL.md',
      frontmatter: { name: 'alpha-guide', description: 'Reads the alpha tables in the app database: list them, then query one.', 'user-invocable': true },
      resources: [
        { uri: 'skill://alpha-guide/SKILL.md', digest: sha256(fixtureBytes('alpha-guide/SKILL.md')), size: fixtureBytes('alpha-guide/SKILL.md').length },
        { uri: 'skill://alpha-guide/reference/notes.md', digest: sha256(fixtureBytes('alpha-guide/reference/notes.md')), size: fixtureBytes('alpha-guide/reference/notes.md').length },
      ],
    });
    assert.equal(catalog.skills[1].uri, 'skill://beta-tips/SKILL.md');
    assert.match(catalog.skills[0].resources[0].digest, /^sha256:[0-9a-f]{64}$/);
  });

  it('reads each served file as its text and finds each skill by its SKILL.md URI', () => {
    assert.deepEqual(catalog.read('skill://alpha-guide/reference/notes.md'), {
      uri: 'skill://alpha-guide/reference/notes.md',
      mimeType: 'text/markdown',
      text: fixtureBytes('alpha-guide/reference/notes.md').toString('utf8'),
    });
    assert.equal(catalog.get('skill://beta-tips/SKILL.md'), catalog.skills[1]);
  });

  it('answers undefined for anything it does not serve', () => {
    for (const uri of ['skill://alpha-guide/reference/../SKILL.md', 'skill://alpha-guide/missing.md', 'skill://alpha-guide', 'SKILL://alpha-guide/SKILL.md', 42, undefined]) {
      assert.equal(catalog.read(uri), undefined, String(uri));
      assert.equal(catalog.get(uri), undefined, String(uri));
    }
    assert.equal(catalog.get('skill://alpha-guide/reference/notes.md'), undefined, 'get takes only a SKILL.md URI');
  });

  it('is deep-frozen', () => {
    assert.equal(isDeepFrozen(catalog), true);
    assert.equal(isDeepFrozen(catalog.read('skill://alpha-guide/SKILL.md')), true);
  });
});

describe('the served-skill contract, one case per rule', () => {
  const cases = [
    ['a .mjs file', { 'gamma-notes/SKILL.md': skillMd('gamma-notes'), 'gamma-notes/scripts/run.mjs': 'export {};\n' }, 'file-type'],
    ['a file with no extension', { 'gamma-notes/SKILL.md': skillMd('gamma-notes'), 'gamma-notes/LICENSE': 'text\n' }, 'file-type'],
    ['a path segment outside [A-Za-z0-9._-]', { 'gamma-notes/SKILL.md': skillMd('gamma-notes'), 'gamma-notes/two words.md': 'text\n' }, 'path-segment'],
    ['a byte-order mark', { 'gamma-notes/SKILL.md': Buffer.concat([Buffer.from([0xef, 0xbb, 0xbf]), Buffer.from(skillMd('gamma-notes'))]) }, 'byte-order-mark'],
    ['invalid UTF-8', { 'gamma-notes/SKILL.md': skillMd('gamma-notes'), 'gamma-notes/more.md': Buffer.from([0x61, 0xc3, 0x28, 0x0a]) }, 'utf-8'],
    ['a lone carriage return', { 'gamma-notes/SKILL.md': skillMd('gamma-notes'), 'gamma-notes/more.md': 'one\rtwo\n' }, 'line-ends'],
    ['no SKILL.md', { 'gamma-notes/readme.md': 'text\n' }, 'skill-md-missing'],
    ['SKILL.md without frontmatter', { 'gamma-notes/SKILL.md': `# Title\n${BODY_MARKER}\n` }, 'frontmatter-start'],
    ['a name that differs from its directory', { 'gamma-notes/SKILL.md': skillMd('other-notes') }, 'name-mismatch'],
  ];
  for (const [label, files, rule] of cases) {
    it(`refuses ${label} (${rule}), logs one line naming the directory and the rule, and still serves the others`, () => {
      withTree({ 'alpha-guide/SKILL.md': skillMd('alpha-guide'), ...files }, ({ root, catalog, lines }) => {
        assert.deepEqual(servedSkills(catalog), ['alpha-guide']);
        assert.deepEqual(catalog.resources.map((resource) => resource.uri), ['skill://alpha-guide/SKILL.md']);
        assert.equal(lines.length, 1);
        assert.ok(lines[0].includes(join(root, 'gamma-notes')), lines[0]);
        assert.ok(lines[0].includes(rule), lines[0]);
        assert.ok(!lines[0].includes(BODY_MARKER), 'the log line holds no file content');
      });
    });
  }

  it('does not serve a skill named setup that holds a script', () => {
    withTree({ 'setup/SKILL.md': skillMd('setup'), 'setup/scripts/install.mjs': 'export {};\n', 'alpha-guide/SKILL.md': skillMd('alpha-guide') }, ({ catalog, lines }) => {
      assert.deepEqual(servedSkills(catalog), ['alpha-guide']);
      assert.equal(lines.length, 1);
      assert.match(lines[0], /file-type/);
    });
  });

  it('serves a skill of 512 files and refuses one of 513', () => {
    const files = (count) => Object.fromEntries(Array.from({ length: count - 1 }, (_, i) => [`gamma-notes/f${i}.md`, 'x\n']));
    withTree({ 'gamma-notes/SKILL.md': skillMd('gamma-notes'), ...files(512) }, ({ catalog }) => {
      assert.equal(catalog.skills[0].resources.length, 512);
    });
    withTree({ 'alpha-guide/SKILL.md': skillMd('alpha-guide'), 'gamma-notes/SKILL.md': skillMd('gamma-notes'), ...files(513) }, ({ catalog, lines }) => {
      assert.deepEqual(servedSkills(catalog), ['alpha-guide']);
      assert.match(lines[0], /file-count/);
    });
  });

  it('serves a skill of exactly 16 MiB and refuses one a byte over', () => {
    const head = Buffer.from(skillMd('gamma-notes'));
    const filler = (total) => Buffer.alloc(total - head.length, 'a');
    withTree({ 'gamma-notes/SKILL.md': head, 'gamma-notes/big.md': filler(16 * MIB) }, ({ catalog }) => {
      assert.equal(catalog.skills[0].resources.reduce((sum, resource) => sum + resource.size, 0), 16 * MIB);
    });
    withTree({ 'alpha-guide/SKILL.md': skillMd('alpha-guide'), 'gamma-notes/SKILL.md': head, 'gamma-notes/big.md': filler(16 * MIB + 1) }, ({ catalog, lines }) => {
      assert.deepEqual(servedSkills(catalog), ['alpha-guide']);
      assert.match(lines[0], /total-size/);
    });
  });

  it('serves a CRLF file as written: digest and size over its raw bytes, text that re-encodes to them', () => {
    const bytes = Buffer.from(skillMd('gamma-notes', { eol: '\r\n' }));
    assert.ok(bytes.includes('\r\n'));
    withTree({ 'gamma-notes/SKILL.md': bytes }, ({ catalog, lines }) => {
      assert.deepEqual(lines, []);
      const [entry] = catalog.skills[0].resources;
      assert.equal(entry.size, bytes.length);
      assert.equal(entry.digest, sha256(bytes));
      assert.deepEqual(Buffer.from(catalog.read(entry.uri).text, 'utf8'), bytes);
      assert.equal(catalog.skills[0].frontmatter.description, 'Notes for gamma-notes.');
    });
  });

  it('builds an empty catalog and logs one line when the skills directory is missing', () => {
    const lines = [];
    const missing = join(tmpdir(), 'sql-server-skills-missing-root-does-not-exist');
    const catalog = loadSkillCatalog(missing, { log: (line) => lines.push(line) });
    assert.deepEqual(catalog.resources, []);
    assert.deepEqual(catalog.skills, []);
    assert.equal(catalog.read('skill://alpha-guide/SKILL.md'), undefined);
    assert.equal(lines.length, 1);
    assert.ok(lines[0].includes(missing), lines[0]);
  });
});
