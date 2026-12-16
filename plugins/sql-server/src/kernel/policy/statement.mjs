class TokenizeError extends Error {
  constructor(message) {
    super(message);
    this.name = 'TokenizeError';
  }
}

const COMMENT_END_AMBIGUOUS = /[\u000b\u000c\u0085\u2028\u2029]/u;
const NUMBER = /^(0x[0-9a-f]*|(?:[0-9]+\.?[0-9]*|\.[0-9]+)(?:e[+-]?[0-9]*)?)/iu;
const JOINED_TO_NUMBER = /[\p{L}_@#]/u;
const CONTROL = /[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/u;
const BARE_CR = /\r(?!\n)/u;
const PRINTABLE_ASCII = /^[\x20-\x7e]*$/u;

/**
 * @param {string} sql
 * @param {{ strict?: boolean }} [options] strict refuses what this lexer and T-SQL may read
 *   differently: a non-ASCII character outside a string literal, a delimited identifier or a
 *   comment; a line-end lookalike (vertical tab, form feed, U+0085, U+2028, U+2029), a control
 *   character or a bare CR outside a string literal; a delimited name outside printable ASCII;
 *   a brace (an ODBC escape), a lone colon (a label), and a bare $ or \.
 */
export function tokenize(sql, { strict = false, offsets = false } = {}) {
  const tokens = [];
  const push = (kind, value, start, end) => tokens.push(offsets ? { kind, value, start, end } : { kind, value });
  let i = 0;
  const n = sql.length;
  const checkComment = (text) => {
    if (!strict) return;
    if (COMMENT_END_AMBIGUOUS.test(text)) throw new TokenizeError('a character that may end a comment differently on the server');
    if (CONTROL.test(text)) throw new TokenizeError('a control character in a comment');
    if (BARE_CR.test(text)) throw new TokenizeError('a carriage return not followed by a line feed, in a comment');
  };
  while (i < n) {
    const c = sql[i];
    if (strict) {
      if (COMMENT_END_AMBIGUOUS.test(c)) throw new TokenizeError('a character that may end a comment differently on the server');
      if (c > '\x7f') throw new TokenizeError('non-ASCII character outside a literal');
      if (CONTROL.test(c)) throw new TokenizeError('a control character outside a literal');
      if (c === '\r' && sql[i + 1] !== '\n') throw new TokenizeError('a carriage return not followed by a line feed');
      if (c === '{' || c === '}') throw new TokenizeError('a brace (an ODBC escape) outside a literal');
      if (c === '\\' || (c === '$' && !/^(?:[0-9A-Za-z_]|\.[0-9])/u.test(sql.slice(i + 1, i + 3)))) {
        throw new TokenizeError('a bare $ or \\ outside a literal');
      }
      if (c === ':') {
        if (sql[i + 1] !== ':') throw new TokenizeError('a colon outside :: (a statement label)');
        push('punct', '::', i, i + 2);
        i += 2;
        continue;
      }
      if (c === '$' && /[A-Za-z_]/u.test(sql[i + 1])) {
        const match = /^\$[A-Za-z0-9_]+/u.exec(sql.slice(i));
        push('word', match[0].toUpperCase(), i, i + match[0].length);
        i += match[0].length;
        continue;
      }
    }
    if (/\s/u.test(c)) {
      i += 1;
    } else if (c === '-' && sql[i + 1] === '-') {
      const end = sql.slice(i).search(/[\r\n]/u);
      checkComment(end === -1 ? sql.slice(i) : sql.slice(i, i + end + 2));
      i = end === -1 ? n : i + end + 1;
    } else if (c === '/' && sql[i + 1] === '*') {
      const start = i;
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
      checkComment(sql.slice(start, i));
    } else if (c === "'" || c === '[' || c === '"') {
      const start = i;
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
      if (strict && c !== "'" && !PRINTABLE_ASCII.test(value)) {
        throw new TokenizeError('a delimited name holding a character outside printable ASCII');
      }
      push(c === "'" ? 'string' : 'ident', value, start, j + 1);
      i = j + 1;
    } else if (/[\p{L}_@#]/u.test(c)) {
      const match = (strict ? /^[A-Za-z0-9_@#$]+/u : /^[\p{L}\p{N}_@#$]+/u).exec(sql.slice(i));
      push('word', match[0].toUpperCase(), i, i + match[0].length);
      i += match[0].length;
    } else if (/[0-9.]/u.test(c) && /[0-9]/u.test(c === '.' ? (sql[i + 1] ?? '') : c)) {
      const match = NUMBER.exec(sql.slice(i));
      push('number', match[0], i, i + match[0].length);
      i += match[0].length;
      if (JOINED_TO_NUMBER.test(sql[i] ?? '')) throw new TokenizeError('number joined to a word');
    } else {
      push('punct', c, i, i + 1);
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

export function tokenizeOrRefuse(sql, options) {
  try {
    return { tokens: tokenize(String(sql), options) };
  } catch (error) {
    if (error instanceof TokenizeError) return { refusal: refuse(error.message) };
    throw error;
  }
}
