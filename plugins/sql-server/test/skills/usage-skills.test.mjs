// test-scope: plugins/sql-server/skills/choose-environment/SKILL.md
// test-scope: plugins/sql-server/skills/query-safely/SKILL.md
// test-scope: plugins/sql-server/skills/write-rows/SKILL.md
// test-scope: plugins/sql-server/skills/run-scripts/SKILL.md
// test-scope: plugins/sql-server/test/fixtures/tools-list.json
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, it } from 'node:test';
import * as defaults from '../../src/kernel/config/defaults.mjs';
import { REFUSALS } from '../../src/kernel/policy/refusals.mjs';

const pluginRoot = join(import.meta.dirname, '..', '..');
const SKILLS = ['choose-environment', 'query-safely', 'write-rows', 'run-scripts'];
const LATER_TOOLS = ['script_dry_run', 'script_commit', 'apply_config'];

const skillDir = (name) => join(pluginRoot, 'skills', name);
const readSkill = (name) => readFileSync(join(skillDir(name), 'SKILL.md'), 'utf8');

const listedTools = JSON.parse(readFileSync(join(pluginRoot, 'test', 'fixtures', 'tools-list.json'), 'utf8')).map((tool) => tool.name);

const defaultNumbers = Object.values(defaults)
  .flatMap((value) => (typeof value === 'object' && value !== null ? Object.values(value) : [value]))
  .filter((value) => typeof value === 'number');

const spellings = (value) => [value, ...(value % 1000 === 0 ? [value / 1000] : [])].map(String);

const numbersIn = (text) => [...text.matchAll(/\d[\d,]*/g)].map(([match]) => match.replaceAll(',', ''));

/** The lines between the opening and closing `---`, or null when the file does not open with frontmatter. */
function frontmatterLines(text) {
  if (!text.startsWith('---\n')) return null;
  const end = text.indexOf('\n---\n', 3);
  if (end === -1) return null;
  return text.slice(4, end).split('\n');
}

const CALL_VERB = /^(call|calls|run|runs|use|uses|invoke|invokes)$/i;
const CALL_NOUN = /^(tool|tools|tool's|call|calls)[.,;:]?$/i;

/** A snake_case token anywhere, or a one-word token a call verb leads or a tool or call noun follows. */
const toolShapedTokens = (text) =>
  [...text.matchAll(/`([^`\n]+)`/g)]
    .filter(({ 1: token, index, 0: whole }) => {
      if (/^[a-z]+(_[a-z]+)+$/.test(token)) return true;
      if (!/^[a-z]+$/.test(token)) return false;
      const before = text.slice(0, index).match(/(\S+)\s*$/)?.[1] ?? '';
      const after = text.slice(index + whole.length).match(/^\s*(\S+)/)?.[1] ?? '';
      return CALL_VERB.test(before) || CALL_NOUN.test(after);
    })
    .map(({ 1: token }) => token);

const defaultNumbersIn = (text) => numbersIn(text).filter((number) => defaultNumbers.some((value) => spellings(value).includes(number)));
const refusalCodesIn = (text) => Object.keys(REFUSALS).filter((code) => text.includes(code));
const unknownToolsIn = (text) => {
  const known = new Set([...listedTools, ...LATER_TOOLS]);
  return toolShapedTokens(text).filter((token) => !known.has(token));
};

describe('usage-skill detectors catch a planted violation', () => {
  it('finds a default number in milliseconds, in seconds and with a thousands separator', () => {
    assert.deepEqual(defaultNumbersIn('wait 30,000 ms, that is 30 seconds, for 1000 rows'), ['30000', '30', '1000']);
  });

  it('finds a refusal code from the catalog', () => {
    assert.deepEqual(refusalCodesIn('the call came back statement-refused'), ['statement-refused']);
  });

  it('finds a backticked tool name the server does not list', () => {
    assert.deepEqual(unknownToolsIn('call `drop_table` after `query` and `list_objects`'), ['drop_table']);
  });

  it('finds a one-word tool name the server does not list, when a call names it', () => {
    assert.deepEqual(unknownToolsIn('run `query`, then call `commit`; the `purge` tool clears it; report `committed`'), ['commit', 'purge']);
  });
});

describe('usage skills served over MCP', () => {
  for (const name of SKILLS) {
    describe(name, () => {
      it('holds only SKILL.md, with the three-key frontmatter profile in order', () => {
        assert.deepEqual(readdirSync(skillDir(name)), ['SKILL.md'], 'the skill directory holds exactly one file');
        const text = readSkill(name);
        assert.notEqual(text.charCodeAt(0), 0xfeff, 'no byte-order mark');
        assert.equal(text.includes('\r'), false, 'LF line endings only');
        const lines = frontmatterLines(text);
        assert.notEqual(lines, null, 'the file opens with --- and a closing --- line');
        assert.equal(lines.length, 3, 'exactly three frontmatter keys');
        assert.equal(lines[0], `name: ${name}`, 'name is plain and equals the directory');
        assert.match(name, /^[a-z0-9]+(-[a-z0-9]+)*$/, 'name matches the Agent Skills pattern');
        assert.ok(name.length <= 64, 'name is at most 64 characters');
        assert.match(lines[1], /^description: "[^"\\]+"$/, 'description is double-quoted with no quote or backslash inside');
        assert.equal(lines[2], 'disable-model-invocation: false', 'model invocation is written out and left on');
      });

      it('states no default number from the defaults module', () => {
        assert.deepEqual(defaultNumbersIn(readSkill(name)), []);
      });

      it('names no refusal code', () => {
        assert.deepEqual(refusalCodesIn(readSkill(name)), []);
      });

      it('backticks only tools the server lists or the script and config tools', () => {
        assert.deepEqual(unknownToolsIn(readSkill(name)), []);
      });

      it('names the script and config tools only in run-scripts, behind the tool-list gate', () => {
        const text = readSkill(name);
        const named = LATER_TOOLS.filter((tool) => text.includes(tool));
        if (name !== 'run-scripts') {
          assert.deepEqual(named, []);
          return;
        }
        assert.ok(named.includes('script_dry_run'), 'run-scripts names script_dry_run');
        const firstNaming = text.split(/\n\s*\n/).find((paragraph) => paragraph.includes('script_dry_run'));
        assert.match(firstNaming, /tool list/, 'the first paragraph naming script_dry_run gates it on the tool list');
      });
    });
  }
});
