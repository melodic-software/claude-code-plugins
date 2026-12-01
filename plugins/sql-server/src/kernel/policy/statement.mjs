export class TokenizeError extends Error {
  constructor(message) {
    super(message);
    this.name = 'TokenizeError';
  }
}

export function tokenize(sql) {
  const tokens = [];
  let i = 0;
  const n = sql.length;
  while (i < n) {
    const c = sql[i];
    if (/\s/u.test(c)) {
      i += 1;
    } else if (c === '-' && sql[i + 1] === '-') {
      const end = sql.slice(i).search(/[\r\n]/u);
      i = end === -1 ? n : i + end + 1;
    } else if (c === '/' && sql[i + 1] === '*') {
      let depth = 1;
      i += 2;
      while (i < n && depth > 0) {
        if (sql[i] === '/' && sql[i + 1] === '*') {
          depth += 1;
          i += 2;
        } else if (sql[i] === '*' && sql[i + 1] === '/') {
          depth -= 1;
          i += 2;
        } else {
          i += 1;
        }
      }
      if (depth > 0) throw new TokenizeError('unterminated /* comment');
    } else if (c === "'" || c === '[' || c === '"') {
      const close = c === '[' ? ']' : c;
      let j = i + 1;
      let value = '';
      for (;;) {
        if (j >= n) throw new TokenizeError(`unterminated ${c === "'" ? 'string literal' : 'identifier'}`);
        if (sql[j] === close) {
          if (sql[j + 1] !== close) break;
          value += close;
          j += 2;
        } else {
          value += sql[j];
          j += 1;
        }
      }
      tokens.push({ kind: c === "'" ? 'string' : 'ident', value });
      i = j + 1;
    } else if (/[\p{L}_@#]/u.test(c)) {
      const match = /^[\p{L}\p{N}_@#$]+/u.exec(sql.slice(i));
      tokens.push({ kind: 'word', value: match[0].toUpperCase() });
      i += match[0].length;
    } else if (/[0-9.]/u.test(c) && /[0-9]/u.test(c === '.' ? (sql[i + 1] ?? '') : c)) {
      const match = /^(0x[0-9a-f]*|[0-9]*\.?[0-9]+(e[+-]?[0-9]+)?|[0-9]+\.)/iu.exec(sql.slice(i));
      tokens.push({ kind: 'number', value: match[0] });
      i += match[0].length;
    } else {
      tokens.push({ kind: 'punct', value: c });
      i += 1;
    }
  }
  return tokens;
}

export const STATEMENT_WORDS = new Set([
  'ADD',
  'ALTER',
  'BACKUP',
  'BEGIN',
  'BULK',
  'CHECKPOINT',
  'CLOSE',
  'COMMIT',
  'CREATE',
  'DBCC',
  'DEALLOCATE',
  'DECLARE',
  'DELETE',
  'DENY',
  'DROP',
  'EXEC',
  'EXECUTE',
  'GOTO',
  'GRANT',
  'IF',
  'INSERT',
  'KILL',
  'MERGE',
  'OPEN',
  'PRINT',
  'RAISERROR',
  'READTEXT',
  'RECONFIGURE',
  'RESTORE',
  'RETURN',
  'REVERT',
  'REVOKE',
  'ROLLBACK',
  'SAVE',
  'SET',
  'SETUSER',
  'SHUTDOWN',
  'TRUNCATE',
  'UPDATE',
  'UPDATETEXT',
  'USE',
  'WAITFOR',
  'WHILE',
  'WRITETEXT',
]);

export const STATEMENT_WORD_LIST = Object.freeze([...STATEMENT_WORDS]);

export const REMOTE_REFUSALS = ['OPENROWSET', 'OPENQUERY', 'OPENDATASOURCE'].map((word) => [
  word,
  `${word} reaches outside the registered server`,
]);

const SET_OPERATORS = new Set(['UNION', 'ALL', 'EXCEPT', 'INTERSECT']);
export const isSetOperator = (t) => t?.kind === 'word' && SET_OPERATORS.has(t.value);

export const refuse = (reason) => ({ ok: false, reason });
export const isSemicolon = (t) => t?.kind === 'punct' && t.value === ';';
export const BATCH_REFUSAL = 'only one statement is allowed; the text holds a batch of several';

export function tokenizeOrRefuse(sql) {
  try {
    return { tokens: tokenize(String(sql)) };
  } catch (error) {
    if (error instanceof TokenizeError) return { refusal: refuse(error.message) };
    throw error;
  }
}
