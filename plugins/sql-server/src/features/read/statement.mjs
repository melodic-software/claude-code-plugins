import {
  BATCH_REFUSAL,
  REMOTE_REFUSALS,
  STATEMENT_WORDS,
  isSemicolon,
  isSetOperator,
  refuse,
  tokenizeOrRefuse,
} from '../../kernel/policy/statement.mjs';

const SELECT_REFUSALS = new Map([
  ['INTO', 'SELECT ... INTO writes a table'],
  ['OPTION', 'a user OPTION (...) clause can override the per-call settings'],
  ...REMOTE_REFUSALS,
]);

export const LOCK_HINTS = Object.freeze([
  'HOLDLOCK',
  'SERIALIZABLE',
  'REPEATABLEREAD',
  'UPDLOCK',
  'XLOCK',
  'PAGLOCK',
  'TABLOCK',
  'TABLOCKX',
]);

export function checkStatement(sql) {
  const { tokens, refusal } = tokenizeOrRefuse(sql);
  if (refusal) return refusal;
  while (isSemicolon(tokens.at(-1))) tokens.pop();
  if (tokens.length === 0) return refuse('the statement is empty');
  if (tokens.some(isSemicolon)) return refuse(BATCH_REFUSAL);
  const first = tokens[0];
  if (first.kind !== 'word' || (first.value !== 'SELECT' && first.value !== 'WITH')) {
    return refuse('only a SELECT, optionally led by WITH, is allowed');
  }

  let depth = 0;
  let mainSeen = first.value === 'SELECT';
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
    if (STATEMENT_WORDS.has(t.value)) return refuse(`${t.value} is not allowed: only one read statement may run`);
    if (t.value === 'FETCH' && !(prev?.kind === 'word' && (prev.value === 'ROW' || prev.value === 'ROWS'))) {
      return refuse('FETCH outside OFFSET ... FETCH is not allowed');
    }
    if (SELECT_REFUSALS.has(t.value)) return refuse(SELECT_REFUSALS.get(t.value));
    if (LOCK_HINTS.includes(t.value)) return refuse(`the ${t.value} lock hint is not allowed`);
    if (t.value === 'SELECT' && depth === 0 && k > 0) {
      if (isSetOperator(prev)) continue;
      if (!mainSeen) {
        mainSeen = true;
        continue;
      }
      return refuse('only one statement is allowed; a second SELECT follows the first');
    }
  }
  if (depth !== 0) return refuse('unbalanced parentheses');
  if (!mainSeen) return refuse('a WITH must lead a SELECT');
  return { ok: true };
}
