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
  return { ok: true, terminated };
}

const BEFORE_IMAGE_VARIABLE = '@sql_server_before_image';
const CAPTURE = `OUTPUT deleted.* INTO ${BEFORE_IMAGE_VARIABLE}`;
const CAPTURED_KINDS = new Set(['UPDATE', 'DELETE', 'MERGE']);
const TYPE_NAME = /^[A-Za-z][A-Za-z0-9_ ]*(?:\((?:max|[0-9]+|[0-9]+ *, *[0-9]+)\))?$/iu;
const ROW_VERSION_TYPES = new Set(['timestamp', 'rowversion']);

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
    if (actual !== undefined && sameTokens(actual, expected)) return { text: candidate, tokens: expected };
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

/** Where OUTPUT goes: before the first depth-0 stop word after the target, else at the end. */
function captureStop(tokens, main, kind) {
  const stops = kind === 'MERGE' ? ['OPTION'] : ['FROM', 'WHERE', 'OPTION'];
  let start = main + 1;
  if (kind === 'DELETE' && isWord(tokens[start], 'FROM')) start += 1;
  let depth = 0;
  for (let k = start; k < tokens.length; k += 1) {
    const t = tokens[k];
    if (t.kind === 'punct' && t.value === '(') depth += 1;
    if (t.kind === 'punct' && t.value === ')') depth -= 1;
    if (depth === 0 && t.kind === 'word' && stops.includes(t.value)) return { index: k, word: t.value };
  }
  return { index: tokens.length };
}

function declareBeforeImage(columns) {
  if (!Array.isArray(columns) || columns.length === 0) return refuse("a before-image needs the target's columns");
  const declared = [];
  for (const [k, column] of columns.entries()) {
    if (typeof column?.name !== 'string' || column.name === '' || typeof column.type !== 'string') {
      return refuse(`before-image column ${k + 1} needs a name and a type`);
    }
    const type = column.type.trim();
    if (!TYPE_NAME.test(type)) return refuse(`before-image column ${k + 1} has a type that is not a plain type name`);
    declared.push(`[${column.name.replaceAll(']', ']]')}] ${ROW_VERSION_TYPES.has(type.toLowerCase()) ? 'binary(8)' : type}`);
  }
  return { ok: true, declare: `DECLARE ${BEFORE_IMAGE_VARIABLE} TABLE (${declared.join(', ')})` };
}

/**
 * The accepted single write with the server's row bound `TOP (expectedRows + 1)` added after the
 * main DML word and, for UPDATE, DELETE and MERGE given the target's columns, an
 * `OUTPUT deleted.* INTO` capture of the rows as they were.
 *
 * @param {string} sql
 * @param {{ expectedRows: number, beforeImage?: { columns: { name: string, type: string }[] } }} options
 */
export function prepareWrite(sql, { expectedRows, beforeImage } = {}) {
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
  const prepared = { ok: true, statement: bounded.text, bound, kind, terminated: checked.terminated };
  if (beforeImage === undefined || !CAPTURED_KINDS.has(kind)) return Object.freeze(prepared);

  const plan = declareBeforeImage(beforeImage?.columns);
  if (!plan.ok) return plan;
  const stop = captureStop(body, main, kind);
  let candidates;
  if (stop.word !== undefined) {
    candidates = occurrences(bounded.text, stop.word).map((offset) => ({ offset, insert: `${CAPTURE} ` }));
  } else if (checked.terminated) {
    candidates = [...bounded.text.matchAll(/;/gu)].map(({ index: offset }) => ({ offset, insert: ` ${CAPTURE}` }));
  } else {
    candidates = [{ offset: bounded.text.length, insert: `\n${CAPTURE}` }];
  }
  const captured = place(bounded.text, bounded.tokens, stop.index + topTokens.length, lex(CAPTURE), candidates);
  if (captured === undefined) return refuse('the server could not place the before-image capture');
  return Object.freeze({
    ...prepared,
    statement: captured.text,
    beforeImage: Object.freeze({ variable: BEFORE_IMAGE_VARIABLE, declare: plan.declare }),
  });
}
