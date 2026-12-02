import { withDefaultLimits } from '../config/defaults.mjs';
import { mergeDefaults } from '../config/merge.mjs';
import { isPattern } from './patterns.mjs';

/**
 * @typedef {{ readonly pointer: string, readonly kind: 'added' | 'removed' | 'changed', readonly rule: string }} Change
 * @typedef {{ readonly narrowing: readonly Change[], readonly widening: readonly Change[] }} ConfigDiff
 * @typedef {['narrowing' | 'widening', string] | undefined} Direction
 * @typedef {{ previous: object, next: object, segments: string[] }} DiffContext
 * @typedef {(before: unknown, after: unknown, context: DiffContext) => Direction} DirectionRule
 */

const NARROWING = 'narrowing';
const WIDENING = 'widening';

/** A container row: the block adds no Change of its own and its members are compared even when it is absent on one side. */
const LEAVES = Object.freeze({ leaves: true });

const LIMIT_KEYS = ['requestTimeoutMs', 'wallClockMs', 'lockTimeoutMs', 'rowCap'];

const isObject = (value) => typeof value === 'object' && value !== null && !Array.isArray(value);
const ceiling = (value) => value ?? Number.POSITIVE_INFINITY;
const escapeSegment = (key) => key.replaceAll('~', '~0').replaceAll('/', '~1');

/** @returns {DirectionRule} */
const widening = (rule) => () => [WIDENING, rule];
const BY_DEFAULT = widening('widening-default');
const AUTH = widening('auth-changed');
const ENDPOINT = widening('endpoint-changed');
const READ_MODE = widening('read-mode-changed');
const READ_VALIDATE = widening('read-validate-changed');

/** @returns {DirectionRule} An object row that is one Change when it is present on only one side. */
const block = (added, removed) => (before, after) => {
  if (before === undefined) return added;
  if (after === undefined) return removed;
  return [WIDENING, 'unclassified'];
};

const effectiveLimits = (config, name) => withDefaultLimits(mergeDefaults(config.defaults, config.environments[name]).limits);

/**
 * A limit is a ceiling, and an absent wallClockMs is no budget. A pointer that feeds limit `key`
 * narrows only when no environment on both sides gets a higher effective value.
 *
 * @returns {DirectionRule}
 */
const limit = (key) => (_before, _after, { previous, next }) => {
  const rises = Object.keys(next.environments)
    .filter((name) => Object.hasOwn(previous.environments, name))
    .some((name) => ceiling(effectiveLimits(next, name)[key]) > ceiling(effectiveLimits(previous, name)[key]));
  return rises ? [WIDENING, 'limit-raised'] : [NARROWING, 'limit-lowered'];
};

const resolvedDefault = (entry) => entry.defaultDatabase ?? (isPattern(entry.databases[0]) ? undefined : entry.databases[0]);

/** The test engine.mjs:34-35 applies: while it holds, a write that names no database is refused. */
const several = (list) => list.length > 1 || isPattern(list[0]);

/**
 * Pattern subsumption is never inferred: any item not already listed is a new database. The
 * resolved default must not move, whether read from `next` or from the previous entry with only
 * this list changed, and a list that stops being several lets a write omit its database.
 *
 * @type {DirectionRule}
 */
function databases(before, after, { previous, next, segments }) {
  if (after.some((item) => !before.includes(item))) return [WIDENING, 'database-added'];
  const entry = previous.environments[segments[1]];
  const kept = resolvedDefault(entry);
  if (kept !== resolvedDefault(next.environments[segments[1]]) || kept !== resolvedDefault({ ...entry, databases: after })) {
    return [WIDENING, 'default-database-changed'];
  }
  if (several(before) && !several(after)) return [WIDENING, 'write-database-implicit'];
  return [NARROWING, 'database-removed'];
}

/** An absent trustServerCertificate is false. @type {DirectionRule} */
function trustServerCertificate(before, after) {
  const was = before === true;
  if (was === (after === true)) return undefined;
  return was ? [NARROWING, 'tls-tightened'] : [WIDENING, 'tls-loosened'];
}

/** @type {DirectionRule} */
const writeMode = (_before, after) => (after === 'off' ? [NARROWING, 'write-mode-off'] : [WIDENING, 'write-mode-loosened']);

/** An absent maxRows is no cap. @type {DirectionRule} */
const maxRows = (before, after) => (ceiling(after) < ceiling(before) ? [NARROWING, 'max-rows-lowered'] : [WIDENING, 'max-rows-raised']);

const limitRows = (prefix) => Object.fromEntries(LIMIT_KEYS.map((key) => [`${prefix}/${key}`, limit(key)]));
const authRows = (prefix) =>
  Object.fromEntries(['', '/type', '/user', '/user/env', '/password', '/password/env', '/clientId'].map((suffix) => [`${prefix}${suffix}`, AUTH]));

const ENVIRONMENT = '/environments/*';

/**
 * One row per schema path, `*` standing for any environment name. A config pointer whose path
 * has no row is widening.
 */
export const CONFIG_KEY_CLASSES = Object.freeze({
  '/$schema': BY_DEFAULT,
  '/schemaVersion': BY_DEFAULT,
  '/defaults': LEAVES,
  ...limitRows('/defaults'),
  '/defaults/limits': LEAVES,
  ...limitRows('/defaults/limits'),
  '/defaults/readMode': READ_MODE,
  '/defaults/read': LEAVES,
  '/defaults/read/validate': READ_VALIDATE,
  '/environments': LEAVES,
  [ENVIRONMENT]: block([WIDENING, 'environment-added'], [NARROWING, 'environment-removed']),
  [`${ENVIRONMENT}/server`]: ENDPOINT,
  [`${ENVIRONMENT}/port`]: ENDPOINT,
  [`${ENVIRONMENT}/databases`]: databases,
  [`${ENVIRONMENT}/defaultDatabase`]: BY_DEFAULT,
  [`${ENVIRONMENT}/readMode`]: READ_MODE,
  [`${ENVIRONMENT}/local`]: widening('local-changed'),
  [`${ENVIRONMENT}/read`]: LEAVES,
  [`${ENVIRONMENT}/read/validate`]: READ_VALIDATE,
  [`${ENVIRONMENT}/expect`]: block([NARROWING, 'expect-added'], [WIDENING, 'expect-removed']),
  [`${ENVIRONMENT}/expect/serverName`]: BY_DEFAULT,
  [`${ENVIRONMENT}/expect/engineEdition`]: BY_DEFAULT,
  [`${ENVIRONMENT}/connection`]: LEAVES,
  [`${ENVIRONMENT}/connection/trustServerCertificate`]: trustServerCertificate,
  ...authRows(`${ENVIRONMENT}/auth`),
  [`${ENVIRONMENT}/limits`]: LEAVES,
  ...limitRows(`${ENVIRONMENT}/limits`),
  [`${ENVIRONMENT}/write`]: block([WIDENING, 'write-block-added'], [NARROWING, 'write-block-removed']),
  ...authRows(`${ENVIRONMENT}/write/auth`),
  [`${ENVIRONMENT}/write/mode`]: writeMode,
  [`${ENVIRONMENT}/write/maxRows`]: maxRows,
});

function deepEqual(a, b) {
  if (a === b) return true;
  if (Array.isArray(a)) return Array.isArray(b) && a.length === b.length && a.every((item, i) => deepEqual(item, b[i]));
  if (!isObject(a) || !isObject(b)) return false;
  const keys = Object.keys(a);
  return keys.length === Object.keys(b).length && keys.every((key) => Object.hasOwn(b, key) && deepEqual(a[key], b[key]));
}

const objectOrAbsent = (value) => value === undefined || isObject(value);

function compareMembers(before, after, at, context, changes) {
  const keys = new Set([...Object.keys(before ?? {}), ...Object.keys(after ?? {})]);
  for (const key of keys) {
    const segment = escapeSegment(key);
    const path = at.path === '/environments' ? ENVIRONMENT : `${at.path}/${segment}`;
    compare(before?.[key], after?.[key], { pointer: `${at.pointer}/${segment}`, path, segments: [...at.segments, key] }, context, changes);
  }
}

function compare(before, after, at, context, changes) {
  if (deepEqual(before, after)) return;
  const row = CONFIG_KEY_CLASSES[at.path];
  if (row === LEAVES ? objectOrAbsent(before) && objectOrAbsent(after) : row !== undefined && isObject(before) && isObject(after)) {
    compareMembers(before, after, at, context, changes);
    return;
  }
  const direction = typeof row === 'function' ? row(before, after, { ...context, segments: at.segments }) : [WIDENING, 'unclassified'];
  if (direction === undefined) return;
  const kind = before === undefined ? 'added' : after === undefined ? 'removed' : 'changed';
  changes[direction[0]].push(Object.freeze({ pointer: at.pointer, kind, rule: direction[1] }));
}

const byPointer = (a, b) => (a.pointer < b.pointer ? -1 : a.pointer > b.pointer ? 1 : 0);
const holdAll = (kind, rule) => Object.freeze({ narrowing: Object.freeze([]), widening: Object.freeze([Object.freeze({ pointer: '', kind, rule })]) });
const FIRST_VALID_CONFIG = holdAll('added', 'first-valid-config');
const CLASSIFIER_ERROR = holdAll('changed', 'classifier-error');

/**
 * Classifies each change between two configs as narrowing or widening. The caller applies `next`
 * whole on the next call only when `widening` is empty; otherwise it keeps `previous` whole and
 * `next` takes effect at the next server start. Changes are never applied one pointer at a time.
 * A Change names where and why, never a value. Any failure holds the whole diff.
 *
 * @param {object | undefined} previous The config in force, or undefined when none is valid.
 * @param {object} next A config the parser accepted.
 * @returns {ConfigDiff}
 */
export function classifyConfigDiff(previous, next) {
  try {
    if (previous === undefined) return FIRST_VALID_CONFIG;
    const changes = { [NARROWING]: [], [WIDENING]: [] };
    compareMembers(previous, next, { pointer: '', path: '', segments: [] }, { previous, next }, changes);
    return Object.freeze({
      narrowing: Object.freeze(changes[NARROWING].sort(byPointer)),
      widening: Object.freeze(changes[WIDENING].sort(byPointer)),
    });
  } catch {
    return CLASSIFIER_ERROR;
  }
}
