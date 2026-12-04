import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { parseFrontmatter } from '../../../src/features/skills/frontmatter.mjs';

const HEAD = 'name: alpha-guide\ndescription: Reads the alpha tables.\n';
const withLines = (...lines) => `---\n${HEAD}${lines.map((line) => `${line}\n`).join('')}---\nBody text.\n`;
const BASE = { name: 'alpha-guide', description: 'Reads the alpha tables.' };

describe('parseFrontmatter accepts the served subset', () => {
  const accepted = [
    ['name and description', `---\n${HEAD}---\nBody text.\n`, BASE],
    ['CRLF line ends', `---\r\n${HEAD.replaceAll('\n', '\r\n')}---\r\nBody text.\r\n`, BASE],
    ['a closing line at the end of the file', `---\n${HEAD}---`, BASE],
    ['the booleans true and false', withLines('user-invocable: true', 'disable-model-invocation: false'), { ...BASE, 'user-invocable': true, 'disable-model-invocation': false }],
    ['a double-quoted string with its two escapes', withLines('hint: "say \\"hi\\" in C:\\\\app"'), { ...BASE, hint: 'say "hi" in C:\\app' }],
    ['a double-quoted string holding indicators, ": " and " #"', withLines('hint: "- a: b #c"'), { ...BASE, hint: '- a: b #c' }],
    ['a plain string with a colon and a hash not followed or led by a space', withLines('hint: a:b#c'), { ...BASE, hint: 'a:b#c' }],
    ['a plain string that only looks like a version', withLines('hint: 1.2.3'), { ...BASE, hint: '1.2.3' }],
    ['a plain string YAML 1.2 keeps as a string', withLines('hint: yes'), { ...BASE, hint: 'yes' }],
    ['a plain string led by a plus sign that is not a number', withLines('hint: +x'), { ...BASE, hint: '+x' }],
    ['a plain string with inner spaces', withLines('hint: two words here'), { ...BASE, hint: 'two words here' }],
  ];
  for (const [label, text, fields] of accepted) {
    it(label, () => {
      assert.deepEqual(parseFrontmatter(text), { ok: true, fields });
    });
  }
});

describe('parseFrontmatter refuses text outside the subset, naming the rule', () => {
  const refused = [
    ['text that does not begin with ---', `# Title\n---\n${HEAD}---\n`, 'frontmatter-start'],
    ['a blank line before ---', `\n---\n${HEAD}---\n`, 'frontmatter-start'],
    ['an opening line with a trailing space', `--- \n${HEAD}---\n`, 'frontmatter-start'],
    ['no closing line', `---\n${HEAD}`, 'frontmatter-end'],
    ['an uppercase key', withLines('Hint: x'), 'frontmatter-line'],
    ['a key led by a digit', withLines('1hint: x'), 'frontmatter-line'],
    ['no space after the colon', withLines('hint:x'), 'frontmatter-line'],
    ['an indented line', withLines('  hint: x'), 'frontmatter-line'],
    ['a list item', withLines('- x'), 'frontmatter-line'],
    ['a blank line', withLines(''), 'frontmatter-line'],
    ['a repeated key', withLines('hint: a', 'hint: b'), 'frontmatter-key-repeated'],
    ['an empty value', withLines('hint: '), 'frontmatter-value'],
    ['an unterminated double-quoted string', withLines('hint: "abc'), 'frontmatter-value'],
    ['text after a closing quote', withLines('hint: "a" b'), 'frontmatter-value'],
    ['an escape other than \\" and \\\\', withLines('hint: "a\\nb"'), 'frontmatter-value'],
    ['a single-quoted string', withLines("hint: 'a'"), 'frontmatter-value'],
    ['a plain string ending in a space', withLines('hint: a '), 'frontmatter-value'],
    ['a plain string ending in a colon', withLines('hint: a:'), 'frontmatter-value'],
    ['a plain string holding ": "', withLines('hint: a: b'), 'frontmatter-value'],
    ['a plain string holding " #"', withLines('hint: a #b'), 'frontmatter-value'],
    ['a control character in a double-quoted value', withLines('hint: "a\u001bb"'), 'frontmatter-value'],
    ['a tab in a value', withLines('hint: a\tb'), 'frontmatter-value'],
  ];
  for (const indicator of ['-', '?', ':', ',', '[', ']', '{', '}', '#', '&', '*', '!', '|', '>', "'", '%', '@', '`']) {
    refused.push([`a plain string led by ${indicator}`, withLines(`hint: ${indicator}x`), 'frontmatter-value']);
  }
  for (const form of ['null', 'Null', 'NULL', '~', 'True', 'TRUE', 'False', 'FALSE', '42', '+7', '0o17', '0x1F', '1.5', '.5', '1.', '1e3', '2.5E-3', '.inf', '+.INF', '.Inf', '.nan', '.NaN', '.NAN', '.iNf']) {
    refused.push([`the YAML 1.2 null, boolean or number form ${form}`, withLines(`hint: ${form}`), 'frontmatter-value']);
  }
  refused.push(
    ['no name', '---\ndescription: Reads the alpha tables.\n---\n', 'frontmatter-name'],
    ['a name with an uppercase letter', '---\nname: Alpha\ndescription: d\n---\n', 'frontmatter-name'],
    ['a name with a doubled hyphen', '---\nname: a--b\ndescription: d\n---\n', 'frontmatter-name'],
    ['a name with a trailing hyphen', '---\nname: a-\ndescription: d\n---\n', 'frontmatter-name'],
    ['a name of 65 characters', `---\nname: ${'a'.repeat(65)}\ndescription: d\n---\n`, 'frontmatter-name'],
    ['a boolean name', '---\nname: true\ndescription: d\n---\n', 'frontmatter-name'],
    ['no description', '---\nname: alpha-guide\n---\n', 'frontmatter-description'],
    ['a boolean description', '---\nname: alpha-guide\ndescription: false\n---\n', 'frontmatter-description'],
  );
  for (const [label, text, rule] of refused) {
    it(label, () => {
      assert.deepEqual(parseFrontmatter(text), { refused: { rule } });
    });
  }

  it('accepts a name of exactly 64 characters', () => {
    const name = 'a'.repeat(64);
    assert.deepEqual(parseFrontmatter(`---\nname: ${name}\ndescription: d\n---\n`), { ok: true, fields: { name, description: 'd' } });
  });
});
