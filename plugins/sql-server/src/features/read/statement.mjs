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

const READABLE_GLOBALS = new Set(['@@SERVERNAME', '@@VERSION', '@@SPID']);
const SYSTEM_INFORMATION_CALLS = new Set(['HOST_NAME', 'USER_NAME']);
const CHARACTER_CONVERSION_CALLS = new Set(['CHAR', 'NCHAR', 'ASCII']);
const CONVERT_CALLS = new Set(['CONVERT', 'TRY_CONVERT']);

const isWord = (t, value) => t?.kind === 'word' && (value === undefined || t.value === value);
const isOpenParen = (t) => t?.kind === 'punct' && t.value === '(';

function isTypePosition(tokens, k) {
  if (isWord(tokens[k - 1], 'AS')) return true;
  return isOpenParen(tokens[k - 1]) && tokens[k - 2]?.kind === 'word' && CONVERT_CALLS.has(tokens[k - 2].value);
}

/** A word, or a bracketed or quoted name as SQL Server resolves it: case-insensitive, trailing spaces dropped. */
const nameOf = (t) => (t.kind === 'ident' ? t.value.trimEnd().toUpperCase() : t.value);

// Name families that compile text they are given, read a file or a share, or reach outside the
// server, matched as prefixes so a new member of a family is refused too.
const OUTSIDE_PREFIXES = Object.freeze([
  'DM_CRYPTOGRAPHIC_PROVIDER', 'DM_EXEC_DESCRIBE_FIRST_RESULT_SET', 'DM_OS_ENUMERATE_', 'DM_OS_FILE_', 'FN_DUMP_DBLOG',
  'FN_GET_AUDIT_FILE', 'FN_TRACE_', 'FN_XE_', 'SP_DESCRIBE_', 'SP_EXECUTESQL', 'SP_OA',
]);
const OUTSIDE_NAMES = new Set(['DM_OS_LIST_FILES', 'FN_DBLOG']);
const REMOTE_NAMES = new Map(REMOTE_REFUSALS);

/** A refusal any word or delimited name earns by its name alone, wherever it stands. */
function nameRefusal(tokens, k) {
  const t = tokens[k];
  if (t.kind === 'string') return t.value.startsWith('\\\\') ? 'a string holding a UNC path is not allowed' : undefined;
  if (t.kind !== 'word' && t.kind !== 'ident') return undefined;
  const name = nameOf(t);
  if (OUTSIDE_NAMES.has(name) || OUTSIDE_PREFIXES.some((prefix) => name.startsWith(prefix))) {
    return `${name} compiles text or reaches outside the server (a file, a share or another host), which a read may not do`;
  }
  if (name.startsWith('XP_')) return `${name} is an extended stored procedure name, which a read may not reach`;
  if (t.kind === 'ident') {
    if (REMOTE_NAMES.has(name)) return REMOTE_NAMES.get(name);
    if (LOCK_HINTS.includes(name)) return `the ${name} lock hint is not allowed`;
  }
  const following = tokens[k + 1];
  if (name === 'NEXT' && isNamePart(following) && nameOf(following) === 'VALUE') {
    return 'NEXT VALUE FOR advances a sequence, which a rollback does not undo';
  }
  return functionRefusal(tokens, k);
}

const isNamePart = (t) => t?.kind === 'word' || t?.kind === 'ident';
const isDot = (t) => t?.kind === 'punct' && t.value === '.';

/** True when a dotted name has four parts or more (server.database.schema.object), empty parts included. */
function hasFourPartName(tokens) {
  let dots = 0;
  for (let k = 0; k < tokens.length; k += 1) {
    const t = tokens[k];
    if (isDot(t)) {
      dots += 1;
      if (dots >= 3 && !(tokens[k + 1]?.kind === 'punct' && tokens[k + 1].value === '*')) return true;
    } else if (!isNamePart(t) || isNamePart(tokens[k - 1])) {
      dots = 0;
    }
  }
  return false;
}

/** FETCH is legal only as OFFSET <count> ROW|ROWS FETCH NEXT|FIRST, where <count> is one token or one parenthesized expression. */
function isOffsetFetch(tokens, k) {
  if (!isWord(tokens[k - 1], 'ROW') && !isWord(tokens[k - 1], 'ROWS')) return false;
  if (!isWord(tokens[k + 1], 'NEXT') && !isWord(tokens[k + 1], 'FIRST')) return false;
  let j = k - 2;
  for (let depth = 0; j >= 0; j -= 1) {
    const t = tokens[j];
    if (t.kind === 'punct' && t.value === ')') depth += 1;
    else if (t.kind === 'punct' && t.value === '(') depth -= 1;
    if (depth === 0 && isWord(t, 'OFFSET')) return true;
    if (depth === 0 && t.kind === 'word' && !t.value.startsWith('@') && t.value !== 'OFFSET') return false;
  }
  return false;
}

/** A refused call by its word, or by a bracketed or quoted name, which SQL Server calls the same function. */
function functionRefusal(tokens, k) {
  const { kind } = tokens[k];
  const value = nameOf(tokens[k]);
  if (kind === 'word' && value.startsWith('@@') && !READABLE_GLOBALS.has(value)) {
    return `the ${value} global is not allowed: only @@SERVERNAME, @@VERSION and @@SPID may be read`;
  }
  if (!isOpenParen(tokens[k + 1])) return undefined;
  if (SYSTEM_INFORMATION_CALLS.has(value)) return `the ${value}() system-information call is not allowed`;
  if (CHARACTER_CONVERSION_CALLS.has(value) && !isTypePosition(tokens, k)) {
    return `the ${value}(...) character-conversion call is not allowed`;
  }
  return undefined;
}

// Words that may follow a complete term (a name, a value, a closing parenthesis) inside one
// SELECT. Any other word there is an alias, at most one per term; past that, or a reserved
// word, it starts a second statement. Everything not listed is refused, so an omission fails closed.
const OPERAND_KEYWORDS = new Set([
  'ALL', 'AND', 'ANY', 'APPLY', 'AS', 'AT', 'BETWEEN', 'BY', 'CASE', 'COLLATE', 'CROSS', 'DISTINCT', 'ELSE', 'ESCAPE',
  'EXCEPT', 'EXISTS', 'FETCH', 'FIRST', 'FOR', 'FROM', 'FULL', 'GROUP', 'HAVING', 'IN', 'INNER', 'INTERSECT', 'IS',
  'JOIN', 'LEFT', 'LIKE', 'NEXT', 'NOT', 'OFFSET', 'ON', 'OR', 'ORDER', 'OUTER', 'OVER', 'PARTITION', 'PIVOT',
  'RIGHT', 'SELECT', 'SOME', 'TABLESAMPLE', 'THEN', 'TOP', 'UNION', 'UNPIVOT', 'WHEN', 'WHERE', 'WINDOW', 'WITH',
  'WITHIN', 'ZONE', 'PERCENT', 'TIES', 'OF',
]);
const CLOSING_KEYWORDS = new Set(['ASC', 'DESC', 'FOLLOWING', 'ONLY', 'PRECEDING', 'ROW', 'ROWS']);
const NOT_AFTER_TERM = new Set(['ANY', 'CASE', 'DISTINCT', 'EXISTS', 'FIRST', 'NEXT', 'SOME', 'TOP']);
const RESERVED = new Set([
  'CHECK', 'COLUMN', 'CONSTRAINT', 'CURSOR', 'DATABASE', 'DEFAULT', 'FOREIGN', 'FUNCTION', 'IDENTITY', 'INDEX', 'KEY',
  'PRIMARY', 'PROC', 'PROCEDURE', 'REFERENCES', 'SCHEMA', 'TABLE', 'TO', 'TRAN', 'TRANSACTION', 'TRIGGER', 'USER',
  'VALUES', 'VIEW',
]);

// The SQL Server reserved keywords, from
// https://learn.microsoft.com/en-us/sql/t-sql/language-elements/reserved-keywords-transact-sql
const RESERVED_KEYWORDS = Object.freeze([
  'ADD', 'ALL', 'ALTER', 'AND', 'ANY', 'AS', 'ASC', 'AUTHORIZATION', 'BACKUP', 'BEGIN', 'BETWEEN', 'BREAK', 'BROWSE',
  'BULK', 'BY', 'CASCADE', 'CASE', 'CHECK', 'CHECKPOINT', 'CLOSE', 'CLUSTERED', 'COALESCE', 'COLLATE', 'COLUMN',
  'COMMIT', 'COMPUTE', 'CONSTRAINT', 'CONTAINS', 'CONTAINSTABLE', 'CONTINUE', 'CONVERT', 'CREATE', 'CROSS', 'CURRENT',
  'CURRENT_DATE', 'CURRENT_TIME', 'CURRENT_TIMESTAMP', 'CURRENT_USER', 'CURSOR', 'DATABASE', 'DBCC', 'DEALLOCATE',
  'DECLARE', 'DEFAULT', 'DELETE', 'DENY', 'DESC', 'DISK', 'DISTINCT', 'DISTRIBUTED', 'DOUBLE', 'DROP', 'DUMP', 'ELSE',
  'END', 'ERRLVL', 'ESCAPE', 'EXCEPT', 'EXEC', 'EXECUTE', 'EXISTS', 'EXIT', 'EXTERNAL', 'FETCH', 'FILE', 'FILLFACTOR',
  'FOR', 'FOREIGN', 'FREETEXT', 'FREETEXTTABLE', 'FROM', 'FULL', 'FUNCTION', 'GOTO', 'GRANT', 'GROUP', 'HAVING',
  'HOLDLOCK', 'IDENTITY', 'IDENTITY_INSERT', 'IDENTITYCOL', 'IF', 'IN', 'INDEX', 'INNER', 'INSERT', 'INTERSECT', 'INTO',
  'IS', 'JOIN', 'KEY', 'KILL', 'LEFT', 'LIKE', 'LINENO', 'LOAD', 'MERGE', 'NATIONAL', 'NOCHECK', 'NONCLUSTERED', 'NOT',
  'NULL', 'NULLIF', 'OF', 'OFF', 'OFFSETS', 'ON', 'OPEN', 'OPENDATASOURCE', 'OPENQUERY', 'OPENROWSET', 'OPENXML',
  'OPTION', 'OR', 'ORDER', 'OUTER', 'OVER', 'PERCENT', 'PIVOT', 'PLAN', 'PRECISION', 'PRIMARY', 'PRINT', 'PROC',
  'PROCEDURE', 'PUBLIC', 'RAISERROR', 'READ', 'READTEXT', 'RECONFIGURE', 'REFERENCES', 'REPLICATION', 'RESTORE',
  'RESTRICT', 'RETURN', 'REVERT', 'REVOKE', 'RIGHT', 'ROLLBACK', 'ROWCOUNT', 'ROWGUIDCOL', 'RULE', 'SAVE', 'SCHEMA',
  'SECURITYAUDIT', 'SELECT', 'SEMANTICKEYPHRASETABLE', 'SEMANTICSIMILARITYDETAILSTABLE', 'SEMANTICSIMILARITYTABLE',
  'SESSION_USER', 'SET', 'SETUSER', 'SHUTDOWN', 'SOME', 'STATISTICS', 'SYSTEM_USER', 'TABLE', 'TABLESAMPLE', 'TEXTSIZE',
  'THEN', 'TO', 'TOP', 'TRAN', 'TRANSACTION', 'TRIGGER', 'TRUNCATE', 'TRY_CONVERT', 'TSEQUAL', 'UNION', 'UNIQUE',
  'UNPIVOT', 'UPDATE', 'UPDATETEXT', 'USE', 'USER', 'VALUES', 'VARYING', 'VIEW', 'WAITFOR', 'WHEN', 'WHERE', 'WHILE',
  'WITH', 'WITHIN', 'WRITETEXT',
]);

/** The reserved keywords a single SELECT may hold outside parentheses. */
export const SELECT_RESERVED_KEYWORDS = Object.freeze([
  'ALL', 'AND', 'ANY', 'AS', 'ASC', 'BETWEEN', 'BROWSE', 'BY', 'CASE', 'COALESCE', 'COLLATE', 'CONTAINS',
  'CONTAINSTABLE', 'CONVERT', 'CROSS', 'CURRENT', 'CURRENT_DATE', 'CURRENT_TIME', 'CURRENT_TIMESTAMP', 'CURRENT_USER',
  'DESC', 'DISTINCT', 'ELSE', 'END', 'ESCAPE', 'EXCEPT', 'EXISTS', 'FETCH', 'FOR', 'FREETEXT', 'FREETEXTTABLE', 'FROM',
  'FULL', 'GROUP', 'HAVING', 'HOLDLOCK', 'IDENTITYCOL', 'IN', 'INNER', 'INTERSECT', 'INTO', 'IS', 'JOIN', 'LEFT', 'LIKE',
  'NOT', 'NULL', 'NULLIF', 'OF', 'ON', 'OPENDATASOURCE', 'OPENQUERY', 'OPENROWSET', 'OPENXML', 'OPTION', 'OR', 'ORDER',
  'OUTER', 'OVER', 'PERCENT', 'PIVOT', 'RIGHT', 'ROWGUIDCOL', 'SELECT', 'SESSION_USER', 'SOME', 'SYSTEM_USER',
  'TABLESAMPLE', 'THEN', 'TOP', 'TRY_CONVERT', 'UNION', 'UNPIVOT', 'USER', 'WHEN', 'WHERE', 'WITH', 'WITHIN',
]);

const NOT_IN_A_SELECT = new Set(RESERVED_KEYWORDS.filter((word) => !SELECT_RESERVED_KEYWORDS.includes(word)));
const READ_STATEMENT_WORDS = new Set(['CONVERSATION', 'RECEIVE', 'SEND', 'THROW']);

/** A word refused by name at depth 0: a reserved keyword no SELECT uses, or a word that leads or carries another statement. */
function namedWordRefusal(word) {
  if (READ_STATEMENT_WORDS.has(word)) return `${word} is not allowed: only one read statement may run`;
  if (NOT_IN_A_SELECT.has(word)) return `${word} is a reserved keyword no SELECT uses: only one read statement may run`;
  return undefined;
}

const secondStatement = (what) => `${what} starts a second statement after a complete SELECT: only one read statement may run`;

// The directives of a FOR XML or FOR JSON clause; several take a parenthesized argument.
const FOR_OPTIONS = new Set([
  'AUTO', 'BASE64', 'BINARY', 'ELEMENTS', 'EXPLICIT', 'INCLUDE_NULL_VALUES', 'JSON', 'PATH', 'RAW', 'ROOT', 'TYPE',
  'WITHOUT_ARRAY_WRAPPER', 'XML', 'XMLDATA', 'XMLSCHEMA', 'XSINIL', 'ABSENT',
]);

/**
 * True when the parenthesis at k, through any further opening parentheses, starts a query. After a
 * complete term no call, hint list or column list starts that way, so the server would run it as a
 * second statement.
 */
function opensQuery(tokens, k) {
  let j = k + 1;
  while (isOpenParen(tokens[j])) j += 1;
  return isWord(tokens[j], 'SELECT') || isWord(tokens[j], 'WITH');
}

/** True for the TO of FOR SYSTEM_TIME FROM <start> TO <end>, the one place a SELECT uses TO. */
const isTemporalTo = (tokens, k) =>
  isWord(tokens[k], 'TO') && isWord(tokens[k - 2], 'FROM') && isWord(tokens[k - 3], 'SYSTEM_TIME');

/** True when the parenthesis at k opens a list of column names, as after a derived table's alias. */
function opensColumnList(tokens, k) {
  for (let j = k + 1; j < tokens.length; j += 2) {
    const name = tokens[j];
    const isName = name?.kind === 'ident' || (name?.kind === 'word' && !OPERAND_KEYWORDS.has(name.value) && !RESERVED_KEYWORDS.includes(name.value));
    if (!isName) return false;
    const next = tokens[j + 1];
    if (next?.kind !== 'punct') return false;
    if (next.value === ')') return true;
    if (next.value !== ',') return false;
  }
  return false;
}

/** Tracks the depth-0 words of one SELECT and names the token that starts a second statement. */
function createContinuationCheck() {
  let afterTerm = false;
  let aliased = false;
  let callable = false;
  let inFor = false;
  let top;
  let openJoins = 0;
  const term = (alias, name = false) => {
    afterTerm = true;
    aliased = alias;
    callable = name && !alias;
  };
  return (tokens, k) => {
    const t = tokens[k];
    const prev = tokens[k - 1];
    const afterAs = isWord(prev, 'AS');
    if (top !== undefined) {
      // TOP takes one count, a number, a variable or one parenthesized expression; the select list starts after it.
      if (top === 'count' && (t.kind === 'number' || (t.kind === 'word' && t.value.startsWith('@')))) {
        top = undefined;
        return undefined;
      }
      if (top === 'count' && t.kind === 'punct' && t.value === '(') {
        top = 'open';
        return undefined;
      }
      if (top === 'open' && t.kind === 'punct' && t.value === ')') {
        top = undefined;
        afterTerm = false;
        callable = false;
        return undefined;
      }
      if (top === 'count') top = undefined;
    }
    if (t.kind === 'punct') {
      if (t.value === '(' && afterTerm && opensQuery(tokens, k)) return secondStatement('a parenthesized query after a complete term');
      if (t.value === '(' && afterTerm && !callable && !(aliased && opensColumnList(tokens, k))) {
        return secondStatement('a parenthesis after a complete term');
      }
      if (t.value === ')') term(false);
      else {
        afterTerm = false;
        callable = false;
      }
      return undefined;
    }
    if (t.kind === 'number') {
      if (afterTerm) return secondStatement(`the value ${t.value}`);
      term(false);
      return undefined;
    }
    if (t.kind !== 'word') {
      if (t.kind === 'string' && prev?.kind === 'word' && prev.value === 'N' && afterTerm && !aliased) {
        callable = false;
        return undefined;
      }
      if (afterTerm && aliased) return secondStatement(`the ${t.kind === 'string' ? 'string' : 'name'} after an alias`);
      term(afterTerm || afterAs, t.kind === 'ident');
      return undefined;
    }
    const word = t.value;
    if (word === 'FOR') inFor = true;
    if (inFor && FOR_OPTIONS.has(word)) {
      term(false, true);
      return undefined;
    }
    if (word === 'ALL' && isWord(prev, 'SYSTEM_TIME')) {
      term(false);
      return undefined;
    }
    if (isTemporalTo(tokens, k)) {
      afterTerm = false;
      callable = false;
      return undefined;
    }
    if (word === 'SETS' && isWord(prev, 'GROUPING')) {
      afterTerm = false;
      callable = false;
      return undefined;
    }
    if (word === 'JOIN') openJoins += 1;
    if (word === 'ON') {
      if (openJoins === 0) return secondStatement('ON with no JOIN');
      openJoins -= 1;
    }
    if (OPERAND_KEYWORDS.has(word)) {
      if (afterTerm && NOT_AFTER_TERM.has(word)) return secondStatement(word);
      if (word === 'TOP') top = 'count';
      afterTerm = false;
      callable = false;
      return undefined;
    }
    if (CLOSING_KEYWORDS.has(word)) {
      term(true);
      return undefined;
    }
    if (word === 'END') {
      term(false);
      return undefined;
    }
    if (afterTerm && (aliased || RESERVED.has(word))) return secondStatement(word);
    term(afterTerm || afterAs, true);
    return undefined;
  };
}

export function checkStatement(sql) {
  const { tokens, refusal } = tokenizeOrRefuse(sql, { strict: true });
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
  const continuation = createContinuationCheck();
  for (let k = 0; k < tokens.length; k += 1) {
    const t = tokens[k];
    if (t.kind === 'punct') {
      if (t.value === '(') depth += 1;
      if (t.value === ')') depth -= 1;
      if (depth < 0) return refuse('unbalanced parentheses');
      const second = depth === 0 || (depth === 1 && t.value === '(') ? continuation(tokens, k) : undefined;
      if (second) return refuse(second);
      continue;
    }
    const named = nameRefusal(tokens, k);
    if (named) return refuse(named);
    if (t.kind !== 'word') {
      const second = depth === 0 ? continuation(tokens, k) : undefined;
      if (second) return refuse(second);
      continue;
    }
    const prev = tokens[k - 1];
    if (STATEMENT_WORDS.has(t.value)) return refuse(`${t.value} is not allowed: only one read statement may run`);
    if (t.value === 'FETCH' && !isOffsetFetch(tokens, k)) {
      return refuse('FETCH outside OFFSET ... ROWS FETCH NEXT|FIRST is not allowed');
    }
    if (SELECT_REFUSALS.has(t.value)) return refuse(SELECT_REFUSALS.get(t.value));
    if (LOCK_HINTS.includes(t.value)) return refuse(`the ${t.value} lock hint is not allowed`);
    if (depth === 0) {
      const second = (isTemporalTo(tokens, k) ? undefined : namedWordRefusal(t.value)) ?? continuation(tokens, k);
      if (second) return refuse(second);
    }
    if (t.value === 'SELECT' && depth === 0 && k > 0) {
      if (isSetOperator(prev) && (!isWord(prev, 'ALL') || isWord(tokens[k - 2], 'UNION'))) continue;
      if (!mainSeen) {
        mainSeen = true;
        continue;
      }
      return refuse('only one statement is allowed; a second SELECT follows the first');
    }
  }
  if (depth !== 0) return refuse('unbalanced parentheses');
  if (!mainSeen) return refuse('a WITH must lead a SELECT');
  if (hasFourPartName(tokens)) return refuse('a four-part name (linked server) reaches outside the registered server');
  return { ok: true };
}
