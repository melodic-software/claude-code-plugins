import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { compileSchema } from '../../../src/kernel/config/schema-validate.mjs';
import { allowListItemReason, compileAllowList, unsafeNameReason } from '../../../src/kernel/policy/patterns.mjs';

const MATCHES = [
  ['shop_*', 'shop_east', true],
  ['shop_*', 'shop_', true],
  ['shop_*', 'Shop_east', false],
  ['shop_*', 'xshop_east', false],
  ['shop_*', 'myshop_', false],
  ['*_archive', 'sales_archive', true],
  ['*_archive', 'sales_archive2', false],
  ['app?', 'app1', true],
  ['app?', 'app', false],
  ['app?', 'app12', false],
  ['a.b', 'a.b', true],
  ['a.b', 'axb', false],
  ['app', 'app', true],
  ['app', 'APP', false],
  ['App', 'app', false],
  ['café', 'cafe\u0301', false],
  ['café', 'café', true],
  ['shop_*', 'shop_\neast', false],
];

describe('an allow-list item matches the whole name, case-sensitive and byte for byte', () => {
  for (const [item, name, expected] of MATCHES) {
    it(`${JSON.stringify(item)} ${expected ? 'matches' : 'does not match'} ${JSON.stringify(name)}`, () => {
      assert.equal(compileAllowList([item])(name), expected);
    });
  }
});

const UNSAFE = {
  'a control character': 'app\u0001',
  'a tab': 'app\tx',
  'a delete character': 'app\u007F',
  'a line separator': 'app\u2028',
  'a paragraph separator': 'app\u2029',
  'a lone high surrogate': 'app\uD800',
  'a lone low surrogate': '\uDC00app',
  'an opening bracket': 'app[',
  'a closing bracket': 'app]',
  'a single quote': "app'",
  'a double quote': 'app"',
  'a semicolon': 'app;',
  'a trailing space': 'app ',
};

describe('a name of an unsafe class', () => {
  for (const [label, name] of Object.entries(UNSAFE)) {
    it(`holding ${label} is refused, and matches no pattern`, () => {
      assert.notEqual(unsafeNameReason(name), undefined);
      assert.notEqual(allowListItemReason(name), undefined);
      assert.equal(compileAllowList(['*'])(name), false);
    });
  }

  it('is distinct from a safe name, which is accepted', () => {
    assert.equal(unsafeNameReason('app_2024-east'), undefined);
    assert.equal(compileAllowList(['*'])('app_2024-east'), true);
  });
});

const codePoint = (hex) => String.fromCodePoint(hex);
const INVISIBLE_OR_LOOKALIKE = {
  'a C1 control, NEXT LINE': 0x85,
  'a soft hyphen': 0xad,
  'a zero-width space': 0x200b,
  'a zero-width joiner': 0x200d,
  'a right-to-left override': 0x202e,
  'a byte order mark': 0xfeff,
  'a fullwidth left bracket': 0xff3b,
  'a fullwidth right bracket': 0xff3d,
  'a fullwidth apostrophe': 0xff07,
  'a fullwidth quotation mark': 0xff02,
  'a fullwidth semicolon': 0xff1b,
};

describe('a name holding an invisible format or control character, or a lookalike of a refused one', () => {
  const schema = JSON.parse(readFileSync(new URL('../../../schemas/config.v1.schema.json', import.meta.url), 'utf8'));
  const validate = compileSchema(schema);
  const configWith = (database) => ({
    schemaVersion: 1,
    environments: { alpha: { server: 'localhost', databases: [database], auth: { type: 'entra-default' } } },
  });

  for (const [label, hex] of Object.entries(INVISIBLE_OR_LOOKALIKE)) {
    it(`holding ${label} is refused by the policy and by the schema`, () => {
      const name = `app${codePoint(hex)}x`;
      assert.notEqual(unsafeNameReason(name), undefined);
      assert.equal(compileAllowList(['app*'])(name), false);
      assert.deepEqual(validate(configWith(name)).map((error) => error.split(':')[0]), ['/environments/alpha/databases/0']);
    });
  }

  it('is distinct from a name the schema and the policy accept', () => {
    assert.deepEqual(validate(configWith('app_east-1')), []);
    assert.equal(unsafeNameReason('app_east-1'), undefined);
  });
});

describe('an allow-list item with no literal character', () => {
  for (const item of ['*', '?', '**', '*?*']) {
    it(`${JSON.stringify(item)} is refused`, () => assert.equal(allowListItemReason(item), 'a pattern holds at least one literal character'));
  }
  it('is distinct from a pattern with one, which is accepted', () => assert.equal(allowListItemReason('a*'), undefined));
});

describe('an allow-list pattern', () => {
  it('holds only printable ASCII, while an exact name may hold other letters', () => {
    assert.equal(allowListItemReason('shop_é*'), 'a pattern holds only printable ASCII');
    assert.equal(allowListItemReason('café'), undefined);
  });
});
