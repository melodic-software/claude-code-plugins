// test-scope: plugins/sql-server/schemas/config.v1.schema.json
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { CONFIG_KEY_CLASSES } from '../../../src/kernel/policy/config-diff.mjs';

const schema = JSON.parse(readFileSync(new URL('../../../schemas/config.v1.schema.json', import.meta.url), 'utf8'));

const WALKED_BRANCHES = ['oneOf', 'anyOf'];
const IGNORED = ['propertyNames'];
const REFUSED = [
  'allOf',
  'not',
  'if',
  'then',
  'else',
  'patternProperties',
  'dependentSchemas',
  'dependentRequired',
  'dependencies',
  'prefixItems',
  'contains',
  'additionalItems',
  'unevaluatedProperties',
  'unevaluatedItems',
  '$dynamicRef',
];

function resolveRef(root, ref) {
  assert.ok(ref.startsWith('#/'), `only local $ref values are walked, got ${ref}`);
  return ref
    .slice(2)
    .split('/')
    .map((segment) => segment.replaceAll('~1', '/').replaceAll('~0', '~'))
    .reduce((node, segment) => {
      assert.ok(node !== undefined && Object.hasOwn(node, segment), `$ref ${ref} does not resolve`);
      return node[segment];
    }, root);
}

/**
 * Every config path the schema allows, with `*` for an environment name. It walks properties,
 * $ref, the oneOf and anyOf branches and a schema-valued additionalProperties; it refuses any
 * other applicator so a later block cannot go unwalked.
 */
function walkSchema(root) {
  const paths = new Set();
  const visit = (node, path) => {
    if (typeof node !== 'object' || node === null) return;
    for (const keyword of REFUSED) {
      if (Object.hasOwn(node, keyword)) throw new Error(`${path || '/'}: ${keyword} is not walked`);
    }
    if (Object.hasOwn(node, 'items')) {
      const items = node.items.$ref === undefined ? node.items : resolveRef(root, node.items.$ref);
      if (typeof items === 'object' && items !== null && Object.hasOwn(items, 'properties')) {
        throw new Error(`${path || '/'}: items holding properties is not walked`);
      }
    }
    if (node.$ref !== undefined) visit(resolveRef(root, node.$ref), path);
    for (const keyword of WALKED_BRANCHES) for (const branch of node[keyword] ?? []) visit(branch, path);
    for (const [key, child] of Object.entries(node.properties ?? {})) {
      const at = `${path}/${key.replaceAll('~', '~0').replaceAll('/', '~1')}`;
      paths.add(at);
      visit(child, at);
    }
    if (typeof node.additionalProperties === 'object' && node.additionalProperties !== null) {
      paths.add(`${path}/*`);
      visit(node.additionalProperties, `${path}/*`);
    }
  };
  visit(root, '');
  return [...paths].sort();
}

const coverageGaps = (walked) => ({
  missing: walked.filter((path) => !Object.hasOwn(CONFIG_KEY_CLASSES, path)),
  stale: Object.keys(CONFIG_KEY_CLASSES)
    .filter((path) => !walked.includes(path))
    .sort(),
});

describe('config-diff key coverage', () => {
  const walked = walkSchema(schema);

  it('walks as many config paths from the schema as CONFIG_KEY_CLASSES has rows, none missing and none stale', () => {
    const gaps = coverageGaps(walked);
    assert.deepEqual(
      { walked: walked.length, missing: gaps.missing.length, stale: gaps.stale.length },
      { walked: Object.keys(CONFIG_KEY_CLASSES).length, missing: 0, stale: 0 },
      JSON.stringify(gaps),
    );
  });

  it('reaches deep paths through $ref, oneOf and the defaults block', () => {
    for (const path of [
      '/environments/*/write/auth/password/env',
      '/environments/*/auth/password/command',
      '/defaults/connection/trustServerCertificate',
      '/limits/maxPools',
      '/environments/*/auth/clientId',
      '/defaults/limits/rowCap',
      '/defaults/requestTimeoutMs',
    ]) {
      assert.ok(walked.includes(path), `the walk misses ${path}`);
    }
  });

  it('has a CONFIG_KEY_CLASSES row for every walked path and no row for an unwalked one', () => {
    assert.deepEqual(coverageGaps(walked), { missing: [], stale: [] });
  });

  it('reports both new paths when a limit key is added to the schema', () => {
    const grown = structuredClone(schema);
    grown.$defs.limits.properties.futureLimit = { type: 'integer' };
    assert.deepEqual(coverageGaps(walkSchema(grown)), {
      missing: ['/defaults/limits/futureLimit', '/environments/*/limits/futureLimit'],
      stale: [],
    });
  });

  it('classifies the rows that gate a local-only relaxation', () => {
    for (const path of [
      '/environments/*/local',
      '/environments/*/read/validate',
      '/defaults/read/validate',
      '/environments/*/connection/trustServerCertificate',
      '/environments/*/readMode',
      '/defaults/readMode',
    ]) {
      assert.ok(Object.hasOwn(CONFIG_KEY_CLASSES, path), `no class row for ${path}`);
    }
  });

  it('unions the oneOf and anyOf branches', () => {
    for (const keyword of WALKED_BRANCHES) {
      const synthetic = {
        properties: { a: { [keyword]: [{ properties: { x: {}, shared: {} } }, { properties: { y: {}, shared: {} } }] } },
      };
      assert.deepEqual(walkSchema(synthetic), ['/a', '/a/shared', '/a/x', '/a/y'], keyword);
    }
  });

  it('ignores propertyNames, boolean additionalProperties and items without properties', () => {
    const synthetic = {
      properties: {
        names: { type: 'object', [IGNORED[0]]: { pattern: '^a$' }, additionalProperties: false },
        list: { type: 'array', items: { $ref: '#/$defs/item' } },
      },
      $defs: { item: { type: 'string' } },
    };
    assert.deepEqual(walkSchema(synthetic), ['/list', '/names']);
  });

  it('throws naming the path on every applicator it does not walk', () => {
    for (const keyword of REFUSED) {
      const synthetic = structuredClone(schema);
      synthetic.$defs.environment[keyword] = [{ properties: { hidden: {} } }];
      assert.throws(() => walkSchema(synthetic), { message: `/environments/*: ${keyword} is not walked` }, keyword);
    }
    const itemsWithProperties = structuredClone(schema);
    itemsWithProperties.$defs.environment.properties.databases.items = { properties: { name: {} } };
    assert.throws(() => walkSchema(itemsWithProperties), {
      message: '/environments/*/databases: items holding properties is not walked',
    });
  });
});
