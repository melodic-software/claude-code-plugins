import {
  BATCH_REFUSAL,
  REMOTE_REFUSALS,
  STATEMENT_WORDS,
  isSemicolon,
  isSetOperator,
  refuse,
  tokenizeOrRefuse,
} from '../../kernel/policy/statement.mjs';
import { WRITE_MAX_ROWS_CEILING } from '../../kernel/config/semantics.mjs';
import { writesAcrossDatabases } from '../../kernel/policy/cross-database.mjs';
import { isName, isPunct, namePart, readNameAt } from '../../kernel/policy/tokens.mjs';

const DML_WORDS = new Set(['INSERT', 'UPDATE', 'DELETE', 'MERGE']);

const WRITE_STATEMENT_WORDS = new Set([
  ...[...STATEMENT_WORDS].filter((word) => !DML_WORDS.has(word) && word !== 'SET'),
  'DISABLE',
  'ENABLE',
  'RECEIVE',
  'SEND',
  'THROW',
]);

const WRITE_REFUSALS = new Map([
  ['OUTPUT', 'an OUTPUT clause returns rows; the write tool returns only the row count'],
  ...REMOTE_REFUSALS,
]);

/** The script tier's cross-database-write rule: a target outside the target database would escape the allow-list. */
const CROSS_DATABASE_REFUSAL =
  'cross-database-write: a write to an object named with a database part, or to an alias or common table expression over one, is not allowed; name the table with at most two parts in the target database';

export function checkWriteStatement(sql) {
  const { tokens, refusal } = tokenizeOrRefuse(sql);
  if (refusal) return refusal;
  const terminated = isSemicolon(tokens.at(-1));
  if (terminated) tokens.pop();
  if (tokens.length === 0) return refuse('the statement is empty');
  if (tokens.some(isSemicolon)) return refuse(BATCH_REFUSAL);
  const first = tokens[0];
  if (first.kind !== 'word' || !(DML_WORDS.has(first.value) || first.value === 'WITH')) {
    return refuse('only one INSERT, UPDATE, DELETE or MERGE, optionally led by WITH, is allowed');
  }

  let depth = 0;
  let main;
  let updates = 0;
  let sets = 0;
  let selects = 0;
  let sourced = false;
  for (let k = 0; k < tokens.length; k += 1) {
    const t = tokens[k];
    if (t.kind === 'punct') {
      if (t.value === '(') depth += 1;
      if (t.value === ')') depth -= 1;
      if (depth < 0) return refuse('unbalanced parentheses');
      continue;
    }
    if (t.kind !== 'word') continue;
    const prev = tokens[k - 1];
    if (WRITE_STATEMENT_WORDS.has(t.value)) return refuse(`${t.value} is not allowed: only one write statement may run`);
    if (WRITE_REFUSALS.has(t.value)) return refuse(WRITE_REFUSALS.get(t.value));
    if (depth > 0) continue;
    if (DML_WORDS.has(t.value)) {
      const mergeAction = main === 'MERGE' && prev?.kind === 'word' && prev.value === 'THEN' && t.value !== 'MERGE';
      if (main !== undefined && !mergeAction) return refuse(`only one statement is allowed; a second ${t.value} follows the first`);
      main ??= t.value;
      if (t.value === 'UPDATE') updates += 1;
    } else if (t.value === 'SET') {
      sets += 1;
      if (sets > updates) return refuse('SET is allowed only in an UPDATE');
    } else if (t.value === 'VALUES' || t.value === 'DEFAULT') {
      if (main === 'INSERT') sourced = true;
    } else if (t.value === 'INTO') {
      if (selects > 0) return refuse('SELECT ... INTO writes a new table');
    } else if (t.value === 'SELECT' && !isSetOperator(prev)) {
      selects += 1;
      if (main !== 'INSERT' || sourced || selects > 1) return refuse('a top-level SELECT is allowed only once, as the source of INSERT ... SELECT');
    }
  }
  if (depth !== 0) return refuse('unbalanced parentheses');
  if (main === undefined) return refuse('a WITH must lead an INSERT, UPDATE, DELETE or MERGE');
  if (writesAcrossDatabases(tokens)) return refuse(CROSS_DATABASE_REFUSAL);
  return { ok: true, terminated };
}

const isWord = (token, value) => token?.kind === 'word' && token.value === value;
const lex = (text) => tokenizeOrRefuse(text, { strict: true }).tokens;
const sameTokens = (a, b) => a.length === b.length && a.every((t, k) => t.kind === b[k].kind && t.value === b[k].value);
const occurrences = (text, word) => [...text.matchAll(new RegExp(word, 'giu'))].map((match) => match.index);

/**
 * Inserts text without re-printing the statement: each candidate offset is tried in order, and the
 * first whose result lexes to the original tokens with exactly the inserted tokens at `index` wins.
 * An offset inside a comment, a literal or a delimited name changes the token list, so it never wins.
 */
function place(text, tokens, index, inserted, candidates) {
  const expected = [...tokens.slice(0, index), ...inserted, ...tokens.slice(index)];
  for (const { offset, insert } of candidates) {
    const candidate = text.slice(0, offset) + insert + text.slice(offset);
    const actual = lex(candidate);
    if (actual !== undefined && sameTokens(actual, expected)) return candidate;
  }
  return undefined;
}

function mainWordIndex(tokens) {
  let depth = 0;
  for (let k = 0; k < tokens.length; k += 1) {
    const t = tokens[k];
    if (t.kind === 'punct' && t.value === '(') depth += 1;
    if (t.kind === 'punct' && t.value === ')') depth -= 1;
    if (depth === 0 && t.kind === 'word' && DML_WORDS.has(t.value)) return k;
  }
  return -1;
}

/**
 * The accepted single write with the server's row bound `TOP (expectedRows + 1)` added after the
 * main DML word.
 *
 * @param {string} sql
 * @param {{ expectedRows: number }} options
 */
export function prepareWrite(sql, { expectedRows } = {}) {
  const checked = checkWriteStatement(sql);
  if (!checked.ok) return checked;
  if (!Number.isInteger(expectedRows) || expectedRows < 0 || expectedRows > WRITE_MAX_ROWS_CEILING) {
    throw new RangeError(`expectedRows must be an integer from 0 to ${WRITE_MAX_ROWS_CEILING}`);
  }
  const text = String(sql);
  const strict = tokenizeOrRefuse(text, { strict: true });
  if (strict.refusal) return strict.refusal;
  const { tokens } = strict;
  const body = checked.terminated ? tokens.slice(0, -1) : tokens;
  const main = mainWordIndex(body);
  const kind = body[main].value;
  if (isWord(body[main + 1], 'TOP')) return refuse(`the server sets the row bound; remove TOP from the ${kind}`);

  const bound = expectedRows + 1;
  const top = `TOP (${bound})`;
  const topTokens = lex(top);
  const bounded = place(
    text,
    tokens,
    main + 1,
    topTokens,
    occurrences(text, kind).map((at) => ({ offset: at + kind.length, insert: ` ${top}` })),
  );
  if (bounded === undefined) return refuse('the server could not place the row bound');
  return Object.freeze({ ok: true, statement: bounded, bound, kind, terminated: checked.terminated });
}

const FROM_CLAUSE_STOPS = new Set([
  'WHERE',
  'OPTION',
  'GROUP',
  'HAVING',
  'ORDER',
  'UNION',
  'EXCEPT',
  'INTERSECT',
  'SET',
  'WHEN',
  'VALUES',
  'OUTPUT',
]);

const ALIAS_STOPS = new Set([
  ...FROM_CLAUSE_STOPS,
  'JOIN',
  'INNER',
  'LEFT',
  'RIGHT',
  'FULL',
  'CROSS',
  'OUTER',
  'ON',
  'APPLY',
  'FROM',
  'WITH',
  'FOR',
  'AS',
  'USING',
  'INTO',
  'PIVOT',
  'UNPIVOT',
  'TABLESAMPLE',
]);

function groupEndIndex(tokens, openIndex) {
  let depth = 0;
  for (let k = openIndex; k < tokens.length; k += 1) {
    if (isPunct(tokens[k], '(')) depth += 1;
    else if (isPunct(tokens[k], ')')) depth -= 1;
    if (depth === 0) return k + 1;
  }
  return tokens.length;
}

function skipTopClause(tokens, index) {
  if (!isWord(tokens[index], 'TOP') || !isPunct(tokens[index + 1], '(')) return index;
  const next = groupEndIndex(tokens, index + 1);
  return isWord(tokens[next], 'PERCENT') ? next + 1 : next;
}

function skipTableHint(tokens, index) {
  if (isWord(tokens[index], 'WITH') && isPunct(tokens[index + 1], '(')) return groupEndIndex(tokens, index + 1);
  return index;
}

/**
 * Resolves a one-part UPDATE/DELETE target alias against the top-level FROM clause of the same
 * statement, returning the source text of the aliased table/view/CTE or undefined if unbound.
 */
function resolveFromAlias(text, tokens, startIndex, aliasUpper) {
  let depth = 0;
  let fromStart = -1;
  for (let k = startIndex; k < tokens.length; k += 1) {
    if (isPunct(tokens[k], '(')) depth += 1;
    else if (isPunct(tokens[k], ')')) depth -= 1;
    else if (depth === 0) {
      if (isWord(tokens[k], 'FROM')) {
        fromStart = k + 1;
        break;
      }
      if (isWord(tokens[k], 'WHERE') || isWord(tokens[k], 'OPTION')) break;
    }
  }
  if (fromStart === -1) return undefined;

  let expectSource = true;
  let fromDepth = 0;
  for (let k = fromStart; k < tokens.length; k += 1) {
    const t = tokens[k];
    if (fromDepth === 0 && t.kind === 'word' && FROM_CLAUSE_STOPS.has(t.value)) break;
    if (expectSource) {
      if (isPunct(t, '(')) {
        if (isWord(tokens[k + 1], 'SELECT')) {
          k = groupEndIndex(tokens, k) - 1;
          expectSource = false;
        } else {
          fromDepth += 1;
        }
        continue;
      }
      const { parts, next } = readNameAt(tokens, k);
      if (parts.length > 0) {
        const sourceText = text.slice(tokens[k].start, tokens[next - 1].end);
        let after = next;
        if (isPunct(tokens[after], '(')) after = groupEndIndex(tokens, after);
        after = skipTableHint(tokens, after);
        let aliasToken;
        if (isWord(tokens[after], 'AS')) {
          aliasToken = tokens[after + 1];
          after += 2;
        } else if (isName(tokens[after]) && (tokens[after].kind === 'ident' || !ALIAS_STOPS.has(tokens[after].value))) {
          aliasToken = tokens[after];
          after += 1;
        }
        if (aliasToken !== undefined && isName(aliasToken) && namePart(aliasToken.value) === aliasUpper) {
          return sourceText;
        }
        after = skipTableHint(tokens, after);
        k = Math.max(k, after - 1);
      }
      expectSource = false;
      continue;
    }
    if (isPunct(t, '(')) {
      k = groupEndIndex(tokens, k) - 1;
    } else if (isPunct(t, ')')) {
      fromDepth = Math.max(0, fromDepth - 1);
    } else if (isWord(t, 'JOIN') || isWord(t, 'APPLY') || (isPunct(t, ',') && fromDepth === 0)) {
      expectSource = true;
    }
  }
  return undefined;
}

function outputInsertIndex(body, kind, afterTarget) {
  let depth = 0;
  if (kind === 'DELETE') return skipTableHint(body, afterTarget);
  if (kind === 'MERGE') {
    for (let k = afterTarget; k < body.length; k += 1) {
      if (isPunct(body[k], '(')) depth += 1;
      else if (isPunct(body[k], ')')) depth -= 1;
      else if (depth === 0 && isWord(body[k], 'OPTION')) return k;
    }
    return body.length;
  }
  let seenSet = false;
  for (let k = afterTarget; k < body.length; k += 1) {
    if (isPunct(body[k], '(')) depth += 1;
    else if (isPunct(body[k], ')')) depth -= 1;
    else if (depth === 0) {
      if (!seenSet) {
        if (isWord(body[k], 'SET')) seenSet = true;
      } else if (isWord(body[k], 'FROM') || isWord(body[k], 'WHERE') || isWord(body[k], 'OPTION')) {
        return k;
      }
    }
  }
  return body.length;
}

/**
 * Builds the target-column probe and the server-added `OUTPUT ... INTO` rewrite for a prepared
 * UPDATE, DELETE or MERGE statement. Returns undefined for INSERT (no pre-existing rows).
 *
 * @param {string} statement A prepared write statement from prepareWrite.
 * @param {'INSERT' | 'UPDATE' | 'DELETE' | 'MERGE'} kind
 */
export function prepareBeforeImageCapture(statement, kind) {
  if (kind === 'INSERT') return undefined;
  const text = String(statement);
  const strict = tokenizeOrRefuse(text, { strict: true, offsets: true });
  if (strict.refusal) throw new Error(`cannot prepare before-image capture: ${strict.refusal.reason}`);
  const { tokens } = strict;
  const terminated = isSemicolon(tokens.at(-1));
  const body = terminated ? tokens.slice(0, -1) : tokens;
  const main = mainWordIndex(body);
  if (main < 0) throw new Error('cannot prepare before-image capture: missing DML keyword');

  const withPrefix = main > 0 ? text.slice(0, body[main].start).trim() : '';
  let targetStart = skipTopClause(body, main + 1);
  if ((kind === 'DELETE' && isWord(body[targetStart], 'FROM')) || (kind === 'MERGE' && isWord(body[targetStart], 'INTO'))) {
    targetStart += 1;
  }
  const { parts: targetParts, next: afterTarget } = readNameAt(body, targetStart);
  if (targetParts.length === 0) throw new Error('cannot prepare before-image capture: missing target table');

  const rawTarget = text.slice(body[targetStart].start, body[afterTarget - 1].end);
  const resolvedTarget =
    (kind === 'UPDATE' || kind === 'DELETE') && targetParts.length === 1
      ? (resolveFromAlias(text, body, afterTarget, targetParts[0]) ?? rawTarget)
      : rawTarget;
  const probeSql = withPrefix === '' ? `SELECT * FROM ${resolvedTarget}` : `${withPrefix} SELECT * FROM ${resolvedTarget}`;
  const insertAt = outputInsertIndex(body, kind, afterTarget);
  const offset = insertAt < body.length ? body[insertAt].start : terminated ? tokens.at(-1).start : text.length;
  const withAction = kind === 'MERGE';

  return Object.freeze({
    probeSql,
    withAction,
    outputSql(tableVar) {
      const clause = withAction ? `OUTPUT $action, deleted.* INTO ${tableVar}` : `OUTPUT deleted.* INTO ${tableVar}`;
      const inserted = lex(clause);
      const prefix = insertAt === body.length || (offset > 0 && !/\s/u.test(text[offset - 1])) ? '\n' : '';
      const suffix = insertAt < body.length ? ' ' : '';
      const candidate = `${text.slice(0, offset)}${prefix}${clause}${suffix}${text.slice(offset)}`;
      const actual = lex(candidate);
      const expected = [...tokens.slice(0, insertAt), ...inserted, ...tokens.slice(insertAt)];
      if (actual === undefined || !sameTokens(actual, expected)) {
        throw new Error('the server could not place the before-image OUTPUT clause');
      }
      return candidate;
    },
  });
}
