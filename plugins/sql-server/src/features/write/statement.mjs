import {
  BATCH_REFUSAL,
  REMOTE_REFUSALS,
  STATEMENT_WORDS,
  isSemicolon,
  isSetOperator,
  refuse,
  tokenizeOrRefuse,
} from '../../kernel/policy/statement.mjs';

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
