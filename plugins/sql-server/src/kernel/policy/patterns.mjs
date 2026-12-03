const UNSAFE_CHARACTERS = /[\p{Cc}\p{Cf}\u2028\u2029[\]'";\uFF02\uFF07\uFF1B\uFF3B\uFF3D]/u;
const WILDCARD = /[*?]/u;
const PRINTABLE_ASCII = /^[ -~]+$/u;

/**
 * Why a database or environment name can never match, or undefined when it may.
 *
 * @param {unknown} name
 * @returns {string | undefined}
 */
export function unsafeNameReason(name) {
  if (typeof name !== 'string' || name === '') return 'it is not a non-empty string';
  if (!name.isWellFormed()) return 'it holds a lone surrogate';
  if (UNSAFE_CHARACTERS.test(name)) {
    return 'it holds a control or format character, a line or paragraph separator, or a bracket, quote or semicolon (fullwidth forms included)';
  }
  if (name.endsWith(' ')) return 'it ends in a space, which SQL Server drops when it resolves the name';
  return undefined;
}

export const isPattern = (item) => WILDCARD.test(item);

/** Why an allow-list item is refused, or undefined when it is a usable name or pattern. */
export function allowListItemReason(item) {
  const unsafe = unsafeNameReason(item);
  if (unsafe) return unsafe;
  if (isPattern(item) && !PRINTABLE_ASCII.test(item)) return 'a pattern holds only printable ASCII';
  if (/^[*?]+$/u.test(item)) return 'a pattern holds at least one literal character';
  return undefined;
}

const escape = (text) => text.replace(/[\\^$.+()|{}[\]]/gu, '\\$&');

/**
 * One matcher per allow-list item: a name matches itself byte for byte, and in a
 * pattern * matches any run of characters and ? exactly one, over the whole name.
 *
 * @param {readonly string[]} items
 * @returns {(name: string) => boolean}
 */
export function compileAllowList(items) {
  const matchers = items.map((item) => {
    if (!isPattern(item)) return (name) => name === item;
    const source = [...item].map((c) => (c === '*' ? '.*' : c === '?' ? '.' : escape(c))).join('');
    const pattern = new RegExp(`^${source}$`, 'su');
    return (name) => pattern.test(name);
  });
  return (name) => unsafeNameReason(name) === undefined && matchers.some((matches) => matches(name));
}
