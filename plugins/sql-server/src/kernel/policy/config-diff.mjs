import {
  ENCRYPT,
  PREVIEW_TOKEN_LIFETIME_MS,
  SCRIPT_BATCH_TIMEOUT_MS,
  SCRIPT_LOCK_TIMEOUT_MS,
  SCRIPT_MAX_BYTES,
  SCRIPT_TOTAL_MS,
  effectiveSettings,
  writeSettings,
} from '../config/defaults.mjs';
import { mergeDefaults, tierDefaultReaches } from '../config/merge.mjs';
import { compileAllowList, isPattern } from './patterns.mjs';

/**
 * @typedef {{ readonly pointer: string, readonly kind: 'added' | 'removed' | 'changed', readonly rule: string }} Change
 * @typedef {{ readonly narrowing: readonly Change[], readonly widening: readonly Change[] }} ConfigDiff
 * @typedef {['narrowing' | 'widening', string]} OneDirection
 * @typedef {OneDirection | OneDirection[] | undefined} Direction A list when one pointer is a narrowing part and a widening part.
 * @typedef {{ previous: object, next: object, segments: string[] }} DiffContext
 * @typedef {(before: unknown, after: unknown, context: DiffContext) => Direction} DirectionRule
 */

const NARROWING = 'narrowing';
const WIDENING = 'widening';

/** A container row: the block adds no Change of its own and its members are compared even when it is absent on one side. */
const LEAVES = Object.freeze({ leaves: true });

const LIMIT_KEYS = ['requestTimeoutMs', 'wallClockMs', 'lockTimeoutMs', 'rowCap', 'maxStatementChars'];

const isObject = (value) => typeof value === 'object' && value !== null && !Array.isArray(value);
const ceiling = (value) => value ?? Number.POSITIVE_INFINITY;
const escapeSegment = (key) => key.replaceAll('~', '~0').replaceAll('/', '~1');

/** @returns {DirectionRule} */
const widening = (rule) => () => [WIDENING, rule];
const BY_DEFAULT = widening('widening-default');
const AUTH = widening('auth-changed');
const ENDPOINT = widening('endpoint-changed');
const READ_MODE = widening('read-mode-changed');

/** @returns {DirectionRule} An object row that is one Change when it is present on only one side. */
const block = (added, removed) => (before, after) => {
  if (before === undefined) return added;
  if (after === undefined) return removed;
  return [WIDENING, 'unclassified'];
};

const merged = (config, name) => mergeDefaults(config.defaults, config.environments[name]);
const sharedEnvironments = ({ previous, next }) => Object.keys(next.environments).filter((name) => Object.hasOwn(previous.environments, name));

/** The limits a call gets, the server's defaults filled in: an absent wallClockMs is requestTimeoutMs plus connectTimeoutMs. */
const effectiveLimits = (config, name) => {
  const { limits, connection } = merged(config, name);
  return effectiveSettings({ limits, connection }).limits;
};

/**
 * The environments on both sides that a limit pointer reaches on either side: its own, or each
 * that takes `key` from the defaults, where a limit written straight under defaults yields to
 * defaults.limits.
 */
function fed({ previous, next, segments }, key) {
  const shared = sharedEnvironments({ previous, next });
  if (segments[0] === 'environments') return shared.filter((name) => name === segments[1]);
  const inherits = (config, name) => config.environments[name].limits?.[key] === undefined && (segments[1] === 'limits' || config.defaults?.limits?.[key] === undefined);
  return shared.filter((name) => inherits(previous, name) || inherits(next, name));
}

const WRITE_LIMIT_KEYS = ['requestTimeoutMs', 'lockTimeoutMs', 'wallClockMs'];

/** The limits an environment's writes get, or undefined when it has no write block. */
const writeLimits = (config, name) => {
  const entry = merged(config, name);
  return entry.write === undefined ? undefined : writeSettings(entry).limits;
};

/**
 * A limit is a ceiling. A pointer that feeds limit `key` narrows only when no environment it
 * feeds gets a higher effective value, so one environment's raise never holds another's lowering.
 * The write limits take each unset key from the read ones, so a timeout key also widens when an
 * environment it feeds with a write block on both sides gets a higher write value.
 *
 * @returns {DirectionRule}
 */
const limit = (key) => (_before, _after, context) => {
  const readRises = (name) => ceiling(effectiveLimits(context.next, name)[key]) > ceiling(effectiveLimits(context.previous, name)[key]);
  const writeRises = (name) => {
    if (!WRITE_LIMIT_KEYS.includes(key)) return false;
    const [before, after] = [writeLimits(context.previous, name), writeLimits(context.next, name)];
    return before !== undefined && after !== undefined && ceiling(after[key]) > ceiling(before[key]);
  };
  const rises = fed(context, key).some((name) => readRises(name) || writeRises(name));
  return rises ? [WIDENING, 'limit-raised'] : [NARROWING, 'limit-lowered'];
};

/**
 * A write limit is a ceiling, judged like limit on the write limits each reached environment
 * gets: write.limits over its read limits, the server's defaults filling the rest.
 *
 * @returns {DirectionRule}
 */
const writeLimit = (key) => (_before, _after, context) => {
  const { segments } = context;
  const shared = sharedEnvironments(context);
  const reached = segments[0] === 'environments' ? shared.filter((name) => name === segments[1]) : shared;
  const of = (config, name) => writeSettings(merged(config, name)).limits[key];
  const rises = reached.some((name) => ceiling(of(context.next, name)) > ceiling(of(context.previous, name)));
  return rises ? [WIDENING, 'write-limit-raised'] : [NARROWING, 'write-limit-lowered'];
};

const resolvedDefault = (entry) => entry.defaultDatabase ?? (isPattern(entry.databases[0]) ? undefined : entry.databases[0]);

const REMOVED = [NARROWING, 'database-removed'];

/**
 * Pattern subsumption is never inferred: any item not already listed is a new database. Removed
 * items narrow even when the resolved default moves or one name is left, since the binding keeps
 * the default and the named-write rule in force until the next start (bindReload); a list that
 * adds and removes is one narrowing part and one widening part. A reorder alone that moves the
 * resolved default, read from `next` or from the previous entry with only this list changed, widens.
 *
 * @type {DirectionRule}
 */
function databases(before, after, { previous, next, segments }) {
  const added = after.some((item) => !before.includes(item));
  if (before.some((item) => !after.includes(item))) return added ? [REMOVED, [WIDENING, 'database-added']] : REMOVED;
  if (added) return [WIDENING, 'database-added'];
  const entry = previous.environments[segments[1]];
  const kept = resolvedDefault(entry);
  if (kept !== resolvedDefault(next.environments[segments[1]]) || kept !== resolvedDefault({ ...entry, databases: after })) {
    return [WIDENING, 'default-database-changed'];
  }
  return REMOVED;
}

/**
 * A defaultDatabase whose value in force the new list no longer allows has to change with the
 * removal, which the binding turns into no default until the next start; any other change widens.
 *
 * @type {DirectionRule}
 */
function defaultDatabase(_before, _after, { previous, next, segments }) {
  const kept = resolvedDefault(previous.environments[segments[1]]);
  const list = next.environments[segments[1]].databases;
  return kept !== undefined && !compileAllowList(list)(kept) ? [NARROWING, 'default-database-removed'] : [WIDENING, 'widening-default'];
}

const trusts = (config, name) => Boolean(merged(config, name).connection.trustServerCertificate);

/**
 * Compared on what each environment gets after the defaults merge, an absent value being false,
 * so an environment's false removed under a defaults true loosens it.
 *
 * @type {DirectionRule}
 */
function trustServerCertificate(_before, _after, context) {
  const shared = sharedEnvironments(context);
  if (shared.some((name) => !trusts(context.previous, name) && trusts(context.next, name))) return [WIDENING, 'tls-loosened'];
  if (shared.some((name) => trusts(context.previous, name) && !trusts(context.next, name))) return [NARROWING, 'tls-tightened'];
  return undefined;
}

/** The roots an environment's project fence takes: its own list, else the top-level one; undefined is no fence. */
const projectRoots = (config, name) => config.environments[name].allowedProjectRoots ?? config.allowedProjectRoots;

/**
 * Compared on each shared environment's roots in force, as written: a root no list held before,
 * or a fence removed, widens; otherwise a root dropped, or a fence added, narrows. A list that adds
 * one root and drops another widens, so it waits whole.
 *
 * @type {DirectionRule}
 */
function allowedProjectRoots(_before, _after, context) {
  const shared = sharedEnvironments(context);
  const widens = (name) => {
    const [before, after] = [projectRoots(context.previous, name), projectRoots(context.next, name)];
    return before !== undefined && (after === undefined || after.some((root) => !before.includes(root)));
  };
  const narrows = (name) => {
    const [before, after] = [projectRoots(context.previous, name), projectRoots(context.next, name)];
    return after !== undefined && (before === undefined || before.some((root) => !after.includes(root)));
  };
  if (shared.some(widens)) return [WIDENING, 'project-roots-widened'];
  if (shared.some(narrows)) return [NARROWING, 'project-roots-narrowed'];
  return undefined;
}

/**
 * A rule over one value each shared environment gets after the defaults merge: a change into a
 * loosened value, or any change not out of one, widens; a change only out of a loosened value
 * narrows, so an environment leaving a local-only relaxation loses it on the next call.
 *
 * @param {(config: object, name: string) => unknown} valueOf
 * @param {(value: unknown) => boolean} loosened
 * @param {[string, string]} rules The widening rule and the narrowing rule.
 * @returns {DirectionRule}
 */
const leavesLoosened = (valueOf, loosened, [widened, narrowed]) => (_before, _after, context) => {
  const changes = sharedEnvironments(context)
    .map((name) => [valueOf(context.previous, name), valueOf(context.next, name)])
    .filter(([before, after]) => before !== after);
  if (changes.some(([before]) => !loosened(before))) return [WIDENING, widened];
  return changes.length === 0 ? undefined : [NARROWING, narrowed];
};

/** read.validate false skips the reject list; absent is true. */
const READ_VALIDATE = leavesLoosened((config, name) => Boolean(merged(config, name).read.validate ?? true), (checked) => !checked, [
  'read-validate-changed',
  'read-validate-on',
]);
/** encrypt optional sends the login without TLS; absent is the server default. */
const ENCRYPT_RULE = leavesLoosened((config, name) => merged(config, name).connection.encrypt ?? ENCRYPT, (encrypt) => encrypt === 'optional', [
  'encrypt-changed',
  'tls-tightened',
]);

/** local true leaving narrows: the environment loses every local-only relaxation on the next call. */
function local(before, after) {
  if (after) return [WIDENING, 'local-changed'];
  return before ? [NARROWING, 'local-removed'] : undefined;
}

/** @type {DirectionRule} */
const writeMode = (_before, after) => (after === 'off' ? [NARROWING, 'write-mode-off'] : [WIDENING, 'write-mode-loosened']);

/** An absent maxRows is no cap. @type {DirectionRule} */
const maxRows = (before, after) => (ceiling(after) < ceiling(before) ? [NARROWING, 'max-rows-lowered'] : [WIDENING, 'max-rows-raised']);

/** An absent confirmAbove asks for no token. @type {DirectionRule} */
const confirmAbove = (before, after) => (ceiling(after) < ceiling(before) ? [NARROWING, 'confirm-above-lowered'] : [WIDENING, 'confirm-above-raised']);

/** An absent lifetime is the server default. @type {DirectionRule} */
const tokenLifetime = (before, after) =>
  (after ?? PREVIEW_TOKEN_LIFETIME_MS) < (before ?? PREVIEW_TOKEN_LIFETIME_MS) ? [NARROWING, 'token-lifetime-lowered'] : [WIDENING, 'token-lifetime-raised'];

/** An absent scripts.mode is off. @type {DirectionRule} */
const scriptsMode = (_before, after) => ((after ?? 'off') === 'off' ? [NARROWING, 'scripts-mode-off'] : [WIDENING, 'scripts-mode-on']);

/** A bound whose absent value is the server default; only a lower value narrows. @returns {DirectionRule} */
const lowerNarrows = (fallback, name) => (before, after) => ((after ?? fallback) < (before ?? fallback) ? [NARROWING, `${name}-lowered`] : [WIDENING, `${name}-raised`]);

/** An absent list takes every client; a list narrows only by dropping names. @type {DirectionRule} */
function acceptedClients(before, after) {
  if (after === undefined) return [WIDENING, 'accepted-clients-removed'];
  if (before === undefined || after.every((name) => before.includes(name))) return [NARROWING, 'accepted-clients-narrowed'];
  return [WIDENING, 'accepted-clients-added'];
}

/**
 * Keeping the text widens what an audit line holds; dropping it narrows. An absent keepText is off.
 * Dropping it applies on the next call, which favors confidentiality over tamper evidence: whoever
 * can write the config can cut what later audit lines keep, so the cut itself is audited.
 *
 * @type {DirectionRule}
 */
function keepText(before, after) {
  if (Boolean(before) === Boolean(after)) return undefined;
  return after ? [WIDENING, 'audit-text-changed'] : [NARROWING, 'audit-text-dropped'];
}

/**
 * A value an environment may take from the defaults (write, scripts, acceptedClients, audit),
 * judged by `direction` on what each environment it reaches gets after the defaults merge. An
 * environment pointer reaches its own environment. A defaults pointer reaches each shared
 * environment the default reaches on both sides (tierDefaultReaches), since adding or removing
 * the tier block is judged on its own, and that takes the value from the defaults on either side.
 * Any reached environment widened widens the pointer; otherwise a change narrows.
 *
 * @param {DirectionRule} direction
 * @returns {DirectionRule}
 */
const inherited = (direction) => (_before, _after, context) => {
  const { previous, next, segments } = context;
  const fromDefaults = segments[0] === 'defaults';
  const path = fromDefaults ? segments.slice(1) : segments.slice(2);
  const reached = fromDefaults
    ? sharedEnvironments(context).filter(
        (name) =>
          [previous, next].every((config) => tierDefaultReaches(config.environments[name], path)) &&
          [previous, next].some((config) => valueAt(config.environments[name], path) === undefined),
      )
    : [segments[1]];
  const directions = reached
    .map((name) => [valueAt(merged(previous, name), path), valueAt(merged(next, name), path)])
    .filter(([before, after]) => !deepEqual(before, after))
    .map(([before, after]) => direction(before, after, context))
    .filter((found) => found !== undefined);
  return directions.find(([side]) => side === WIDENING) ?? directions[0];
};

const OTHER_LIMIT_KEYS = ['deadlockPriority', 'maxDop', 'maxGrantPercent', 'maxQueue', 'maxInFlight', 'maxResultChars'];
const CONNECTION_KEYS = ['encrypt', 'hostNameInCertificate', 'caFile', 'connectTimeoutMs', 'appName', 'poolMax', 'idleTimeoutMs', 'maxLifetimeMs'];
const SECRET_REF_KEYS = ['env', 'command', 'timeoutMs', 'maxStdoutBytes', 'allowedEnv', 'cacheLastKnownGood', 'maxAgeMs'];

const limitRows = (prefix) => ({
  ...Object.fromEntries(LIMIT_KEYS.map((key) => [`${prefix}/${key}`, limit(key)])),
  ...Object.fromEntries(OTHER_LIMIT_KEYS.map((key) => [`${prefix}/${key}`, BY_DEFAULT])),
});
/** Any change to an auth block, a secret reference or a command argv widens (S75). */
const authRows = (prefix) =>
  Object.fromEntries(
    ['', '/type', '/clientId', '/tenantId', ...['user', 'password'].flatMap((field) => [`/${field}`, ...SECRET_REF_KEYS.map((key) => `/${field}/${key}`)])].map(
      (suffix) => [`${prefix}${suffix}`, AUTH],
    ),
  );
/** A block whose members are compared one by one, each widening unless a row says otherwise. */
const blockRows = (prefix, keys) => ({ [prefix]: LEAVES, ...Object.fromEntries(keys.map((key) => [`${prefix}/${key}`, BY_DEFAULT])) });
const connectionRows = (prefix) => ({
  ...blockRows(prefix, CONNECTION_KEYS),
  [`${prefix}/trustServerCertificate`]: trustServerCertificate,
  [`${prefix}/encrypt`]: ENCRYPT_RULE,
});
const retryRows = (prefix) => blockRows(prefix, ['maxRetries', 'baseDelayMs', 'maxDelayMs']);
const breakerRows = (prefix) => blockRows(prefix, ['enabled', 'failureThreshold', 'breakMs', 'maxBreakMs']);

/** The keys an environment may take from the defaults, at the same paths under both. */
const tierRows = (prefix) => ({
  [`${prefix}/write/maxRows`]: inherited(maxRows),
  [`${prefix}/write/confirmAbove`]: inherited(confirmAbove),
  [`${prefix}/write/limits`]: LEAVES,
  ...Object.fromEntries(WRITE_LIMIT_KEYS.map((key) => [`${prefix}/write/limits/${key}`, writeLimit(key)])),
  [`${prefix}/acceptedClients`]: inherited(acceptedClients),
  [`${prefix}/audit`]: LEAVES,
  [`${prefix}/audit/keepText`]: inherited(keepText),
  [`${prefix}/audit/scripts`]: LEAVES,
  [`${prefix}/audit/scripts/keepText`]: inherited(keepText),
  [`${prefix}/scripts`]: LEAVES,
  [`${prefix}/scripts/maxBytes`]: inherited(lowerNarrows(SCRIPT_MAX_BYTES, 'script-max-bytes')),
  [`${prefix}/scripts/limits`]: LEAVES,
  [`${prefix}/scripts/limits/batchTimeoutMs`]: inherited(lowerNarrows(SCRIPT_BATCH_TIMEOUT_MS, 'script-batch-timeout')),
  [`${prefix}/scripts/limits/totalMs`]: inherited(lowerNarrows(SCRIPT_TOTAL_MS, 'script-total')),
  [`${prefix}/scripts/limits/lockTimeoutMs`]: inherited(lowerNarrows(SCRIPT_LOCK_TIMEOUT_MS, 'script-lock-timeout')),
});

/** Widening rules a pointer may still apply alone: judged per environment, one held key can be what raises an environment. */
const TRIED_ALONE = new Set([
  'limit-raised',
  'write-limit-raised',
  'max-rows-raised',
  'confirm-above-raised',
  'accepted-clients-added',
  'accepted-clients-removed',
  'audit-text-changed',
  ...['script-max-bytes', 'script-batch-timeout', 'script-total', 'script-lock-timeout'].map((name) => `${name}-raised`),
]);

const ENVIRONMENT = '/environments/*';

/**
 * One row per schema path, `*` standing for any environment name. A config pointer whose path
 * has no row is widening, on purpose: a missing row only delays a change until the next start,
 * while a key wrongly read as narrowing would widen access with no restart.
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
  '/defaults/read/reader': BY_DEFAULT,
  ...connectionRows('/defaults/connection'),
  ...retryRows('/defaults/retry'),
  ...breakerRows('/defaults/breaker'),
  '/defaults/write': LEAVES,
  ...tierRows('/defaults'),
  ...blockRows('/limits', ['maxPools', 'maxInFlightPerHost']),
  '/audit': block([WIDENING, 'audit-added'], [WIDENING, 'audit-removed']),
  '/audit/dir': widening('audit-moved'),
  '/audit/beforeImageRetentionDays': BY_DEFAULT,
  '/stats': BY_DEFAULT,
  '/stats/dir': BY_DEFAULT,
  '/allowedProjectRoots': allowedProjectRoots,
  '/environments': LEAVES,
  [ENVIRONMENT]: block([WIDENING, 'environment-added'], [NARROWING, 'environment-removed']),
  [`${ENVIRONMENT}/server`]: ENDPOINT,
  [`${ENVIRONMENT}/port`]: ENDPOINT,
  [`${ENVIRONMENT}/databases`]: databases,
  [`${ENVIRONMENT}/defaultDatabase`]: defaultDatabase,
  [`${ENVIRONMENT}/readMode`]: READ_MODE,
  [`${ENVIRONMENT}/allowedProjectRoots`]: allowedProjectRoots,
  [`${ENVIRONMENT}/local`]: local,
  [`${ENVIRONMENT}/read`]: LEAVES,
  [`${ENVIRONMENT}/read/validate`]: READ_VALIDATE,
  [`${ENVIRONMENT}/read/reader`]: BY_DEFAULT,
  [`${ENVIRONMENT}/expect`]: block([NARROWING, 'expect-added'], [WIDENING, 'expect-removed']),
  [`${ENVIRONMENT}/expect/serverName`]: BY_DEFAULT,
  [`${ENVIRONMENT}/expect/engineEdition`]: BY_DEFAULT,
  ...connectionRows(`${ENVIRONMENT}/connection`),
  ...authRows(`${ENVIRONMENT}/auth`),
  [`${ENVIRONMENT}/limits`]: LEAVES,
  ...limitRows(`${ENVIRONMENT}/limits`),
  ...retryRows(`${ENVIRONMENT}/retry`),
  ...breakerRows(`${ENVIRONMENT}/breaker`),
  [`${ENVIRONMENT}/write`]: block([WIDENING, 'write-block-added'], [NARROWING, 'write-block-removed']),
  ...authRows(`${ENVIRONMENT}/write/auth`),
  [`${ENVIRONMENT}/write/mode`]: writeMode,
  [`${ENVIRONMENT}/write/previewTokenLifetimeMs`]: tokenLifetime,
  ...tierRows(ENVIRONMENT),
  [`${ENVIRONMENT}/scripts/mode`]: scriptsMode,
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
  for (const [side, rule] of Array.isArray(direction[0]) ? direction : [direction]) changes[side].push(Object.freeze({ pointer: at.pointer, kind, rule }));
}

const byPointer = (a, b) => (a.pointer < b.pointer ? -1 : a.pointer > b.pointer ? 1 : 0);
const holdAll = (kind, rule) => Object.freeze({ narrowing: Object.freeze([]), widening: Object.freeze([Object.freeze({ pointer: '', kind, rule })]) });
const FIRST_VALID_CONFIG = holdAll('added', 'first-valid-config');
const CLASSIFIER_ERROR = holdAll('changed', 'classifier-error');

/**
 * Classifies each change between two configs as narrowing or widening; planReload decides what
 * applies. A Change names where and why, never a value. Any failure holds the whole diff.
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

const segmentsOf = (pointer) => pointer.split('/').slice(1).map((segment) => segment.replaceAll('~1', '/').replaceAll('~0', '~'));
const valueAt = (config, segments) => segments.reduce((node, key) => (isObject(node) && Object.hasOwn(node, key) ? node[key] : undefined), config);

/** A removal that would leave nothing to serve applies by closing its environment until the next start. */
const CLOSE = Symbol('close the environment');

const LIST_REPLACED = 'a config reload replaced its databases list with one that keeps no database already listed, so removing the old names would leave none';
const ENVIRONMENTS_REPLACED = 'a config reload names no environment already served, so removing the old ones would leave none';

/**
 * The narrowing part of a change whose pointer may also widen, from the file's value, the object it
 * lands in and `next`: a list keeps only the items already listed, a defaultDatabase the list there
 * does not allow is dropped, and a list that keeps none, or an environment removed when `next`
 * keeps none in force, closes its environment.
 */
const NARROWING_PART = {
  'database-removed': (list, entry) => {
    const kept = list.filter((item) => entry.databases.includes(item));
    return kept.length === 0 ? CLOSE : kept;
  },
  'default-database-removed': (name, entry) => (name !== undefined && compileAllowList(entry.databases)(name) ? name : undefined),
  'environment-removed': (_value, environments, next) => (Object.keys(next.environments).some((name) => Object.hasOwn(environments, name)) ? undefined : CLOSE),
};

/**
 * A copy of `config` holding what `next` holds at the change's pointer, or the narrowing part of
 * it; CLOSE when the change closes its environment instead. A missing container on the way is
 * created; one a removal empties goes too when `next` lacks it.
 */
function withChange(config, next, { pointer, rule }) {
  const copy = structuredClone(config);
  const segments = segmentsOf(pointer);
  const parents = [copy];
  for (const key of segments.slice(0, -1)) {
    const parent = parents.at(-1);
    if (!isObject(parent[key])) parent[key] = {};
    parents.push(parent[key]);
  }
  const part = NARROWING_PART[rule];
  const value = part === undefined ? valueAt(next, segments) : part(valueAt(next, segments), parents.at(-1), next);
  if (value === CLOSE) return CLOSE;
  if (value === undefined) delete parents.at(-1)[segments.at(-1)];
  else parents.at(-1)[segments.at(-1)] = structuredClone(value);
  for (let depth = segments.length - 1; depth > 0 && Object.keys(parents[depth]).length === 0 && valueAt(next, segments.slice(0, depth)) === undefined; depth -= 1) {
    delete parents[depth - 1][segments[depth - 1]];
  }
  return copy;
}

const NEEDS_HELD_WIDENING = 'applied without the widening keys held with them, each would widen access';
const NONE = Object.freeze([]);

/**
 * @typedef {object} ReloadPlan
 * @property {object | undefined} config The config to put in force: `next` when nothing is held, `previous` when nothing applies.
 * @property {readonly Change[]} applied The narrowing changes that apply on the next call.
 * @property {readonly Change[]} widening The widening changes held until the next server start.
 * @property {readonly Change[]} held The narrowing changes held with them.
 * @property {readonly { environment: string, reason: string }[]} closed The environments whose every call refuses until the next start.
 * @property {string} [reason] Why `held` is not empty; a pointer and a rule, never a value.
 */

/**
 * What a valid change puts in force (S75): every narrowing key applies on
 * the next call and every widening key waits for the next server start. The config built is the
 * config in force with each narrowing pointer set from `next`, one at a time, and a pointer is
 * kept only while the result still widens nothing against `previous`; a narrowing that widens
 * once a held key is left out is held with it. A widening a default can feed (TRIED_ALONE) is
 * tried the same way, since it may raise only an environment whose own held value still overrides
 * it, or that newly takes the default only because its own value's removal is held. A removal that would
 * leave nothing to serve (a databases list that keeps no name already listed, or every
 * environment replaced) applies by closing its environment: the config keeps its value in force
 * there, and the environment is named in `closed` with an `environment-closed` change. When the
 * result fails `validate`, or nothing can apply, the whole change is held. The result is never
 * wider than `previous`; it holds `next`'s value, or its narrowing part, at each applied pointer
 * and the value in force at each held or closing one.
 *
 * @param {object | undefined} previous The config in force, or undefined when none is valid.
 * @param {object} next A config the parser and the reload rules accepted.
 * @param {(config: object) => string | undefined} validate The first problem of a built config, or undefined.
 * @returns {ReloadPlan}
 */
export function planReload(previous, next, validate) {
  const diff = classifyConfigDiff(previous, next);
  if (diff.widening.length === 0) return Object.freeze({ config: next, applied: diff.narrowing, widening: diff.widening, held: NONE, closed: NONE });
  const holdAll = (reason) =>
    Object.freeze({ config: previous, applied: NONE, widening: diff.widening, held: diff.narrowing, closed: NONE, ...(diff.narrowing.length === 0 ? {} : { reason }) });
  let rest = [...diff.narrowing, ...diff.widening.filter(({ rule }) => TRIED_ALONE.has(rule))];
  if (rest.length === 0) return holdAll();
  let config = previous;
  const applied = [];
  const closed = new Map();
  let problem;
  try {
    for (let progress = true; progress; ) {
      progress = false;
      rest = rest.filter((change) => {
        const trial = withChange(config, next, change);
        if (trial === CLOSE) {
          const environment = segmentsOf(change.pointer)[1];
          closed.set(environment, change.rule === 'environment-removed' ? ENVIRONMENTS_REPLACED : LIST_REPLACED);
          applied.push(Object.freeze({ pointer: change.pointer, kind: change.kind, rule: 'environment-closed' }));
          return false;
        }
        const judged = classifyConfigDiff(previous, trial);
        if (judged.widening.length > 0) return true;
        config = trial;
        applied.push(judged.narrowing.find(({ pointer }) => pointer === change.pointer) ?? change);
        progress = true;
        return false;
      });
    }
    if (applied.length === 0) return holdAll(NEEDS_HELD_WIDENING);
    problem = validate(config);
  } catch {
    return holdAll('the narrowing keys could not be applied alone');
  }
  if (problem !== undefined) return holdAll(`the narrowing keys applied alone do not make a valid config: ${problem}`);
  const remaining = classifyConfigDiff(config, next);
  const closing = new Set(applied.filter(({ rule }) => rule === 'environment-closed').map(({ pointer }) => pointer));
  const held = Object.freeze(remaining.narrowing.filter(({ pointer }) => !closing.has(pointer)));
  return Object.freeze({
    config,
    applied: Object.freeze(applied.sort(byPointer)),
    widening: remaining.widening,
    held,
    closed: Object.freeze([...closed].sort(([a], [b]) => a.localeCompare(b)).map(([environment, reason]) => Object.freeze({ environment, reason }))),
    ...(held.length === 0 ? {} : { reason: NEEDS_HELD_WIDENING }),
  });
}
