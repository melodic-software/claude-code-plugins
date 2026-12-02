import { createHash } from 'node:crypto';
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { parseFrontmatter } from './frontmatter.mjs';

const SEGMENT = /^[A-Za-z0-9._-]+$/;
const SKILL_FILE = 'SKILL.md';
const MIME_TYPE = 'text/markdown';
const LONE_CR = /\r(?!\n)/;
// The ext-skills beta spec, "Limits": https://github.com/modelcontextprotocol/ext-skills/blob/c040fe23ec084fbb540390f994a50c8c75e72f7b/specification/beta/skills.mdx
const MAX_FILES = 512;
const MAX_BYTES = 16 * 1024 * 1024;
// The setup skill runs scripts on the person's machine, so it stays a plugin skill: never served, never reported.
const PLUGIN_ONLY = 'setup';

const utf8 = new TextDecoder('utf-8', { fatal: true, ignoreBOM: true });

class Refusal extends Error {
  constructor(rule) {
    super(rule);
    this.rule = rule;
  }
}

const byName = (a, b) => (a.name < b.name ? -1 : a.name > b.name ? 1 : 0);

function deepFreeze(value) {
  if ((typeof value === 'object' && value !== null) || typeof value === 'function') {
    Object.values(value).forEach(deepFreeze);
    Object.freeze(value);
  }
  return value;
}

function listFiles(dir, prefix, files) {
  for (const entry of readdirSync(dir, { withFileTypes: true }).sort(byName)) {
    if (!SEGMENT.test(entry.name)) throw new Refusal('path-segment');
    const segments = [...prefix, entry.name];
    if (entry.isDirectory()) {
      listFiles(join(dir, entry.name), segments, files);
    } else if (!entry.isFile() || !entry.name.endsWith('.md')) {
      throw new Refusal('file-type');
    } else {
      files.push({ segments, path: join(dir, entry.name) });
      if (files.length > MAX_FILES) throw new Refusal('file-count');
    }
  }
  return files;
}

function decode(bytes) {
  if (bytes[0] === 0xef && bytes[1] === 0xbb && bytes[2] === 0xbf) throw new Refusal('byte-order-mark');
  let text;
  try {
    text = utf8.decode(bytes);
  } catch (error) {
    if (error instanceof TypeError) throw new Refusal('utf-8');
    throw error;
  }
  if (LONE_CR.test(text)) throw new Refusal('line-ends');
  return text;
}

function loadSkill(dir, name) {
  const files = listFiles(dir, [], []);
  if (files.reduce((sum, file) => sum + statSync(file.path).size, 0) > MAX_BYTES) throw new Refusal('total-size');
  if (!files.some(({ segments }) => segments.length === 1 && segments[0] === SKILL_FILE)) throw new Refusal('skill-md-missing');

  const read = files.map(({ segments, path }) => {
    const bytes = readFileSync(path);
    return { path: segments.join('/'), bytes, text: decode(bytes) };
  });
  if (read.reduce((sum, file) => sum + file.bytes.length, 0) > MAX_BYTES) throw new Refusal('total-size');

  const parsed = parseFrontmatter(read.find((file) => file.path === SKILL_FILE).text);
  if (parsed.refused) throw new Refusal(parsed.refused.rule);
  if (parsed.fields.name !== name) throw new Refusal('name-mismatch');
  const { fields } = parsed;

  const uriOf = (path) => `skill://${name}/${path}`;
  return {
    resources: read.map(({ path, bytes }) =>
      path === SKILL_FILE
        ? { uri: uriOf(path), name: fields.name, description: fields.description, mimeType: MIME_TYPE, size: bytes.length }
        : { uri: uriOf(path), name: `${name}/${path}`, mimeType: MIME_TYPE, size: bytes.length },
    ),
    contents: read.map(({ path, text }) => ({ uri: uriOf(path), mimeType: MIME_TYPE, text })),
    skill: {
      uri: uriOf(SKILL_FILE),
      frontmatter: fields,
      resources: read.map(({ path, bytes }) => ({
        uri: uriOf(path),
        digest: `sha256:${createHash('sha256').update(bytes).digest('hex')}`,
        size: bytes.length,
      })),
    },
  };
}

function catalogOf(loaded) {
  const contents = new Map(loaded.flatMap((skill) => skill.contents.map((content) => [content.uri, deepFreeze(content)])));
  const skills = loaded.map((skill) => skill.skill);
  const byUri = new Map(skills.map((skill) => [skill.uri, skill]));
  return deepFreeze({
    resources: loaded.flatMap((skill) => skill.resources),
    skills,
    read: (uri) => contents.get(uri),
    get: (uri) => byUri.get(uri),
  });
}

/**
 * Reads the instruction-only skills under a skills directory once; nothing is read after this
 * returns. A direct subdirectory is served when it meets the served-skill contract; one that does
 * not is skipped with one log line naming it and the rule it breaks. The setup skill is skipped
 * without a line.
 *
 * @param {string} root The skills directory.
 * @param {{ log?: (line: string) => void }} [options] Where a skipped skill or an unreadable directory is reported; never stdout.
 */
export function loadSkillCatalog(root, { log = () => {} } = {}) {
  let entries;
  try {
    entries = readdirSync(root, { withFileTypes: true }).sort(byName);
  } catch (error) {
    log(`sql-server: no skill is served: the skills directory ${root} cannot be read: ${error.code ?? error.name}`);
    return catalogOf([]);
  }
  const loaded = [];
  for (const entry of entries.filter((candidate) => candidate.isDirectory() && candidate.name !== PLUGIN_ONLY)) {
    const dir = join(root, entry.name);
    try {
      loaded.push(loadSkill(dir, entry.name));
    } catch (error) {
      const rule = error instanceof Refusal ? error.rule : `unreadable: ${error.code ?? error.name}`;
      log(`sql-server: the skill directory ${SEGMENT.test(entry.name) ? dir : JSON.stringify(dir)} is not served: ${rule}`);
    }
  }
  return catalogOf(loaded);
}
