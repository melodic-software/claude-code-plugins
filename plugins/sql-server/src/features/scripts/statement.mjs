import { REMOTE_REFUSALS, tokenizeOrRefuse } from '../../kernel/policy/statement.mjs';

const GO_PAGE = 'https://learn.microsoft.com/en-us/sql/t-sql/language-elements/sql-server-utilities-statements-go';
const SQLCMD_COMMANDS_PAGE = 'https://learn.microsoft.com/en-us/sql/tools/sqlcmd/sqlcmd-commands';
const PARITY = 'parity with the static refusals of the script tier this server replaces';

/** Rule ids are kebab-case so a refusal catalog can map each to one code. */
export const SCRIPT_RULES = Object.freeze({
  'script-bom': Object.freeze({
    reason: 'the script starts with a byte order mark; send UTF-8 text without one',
    basis: 'script input is UTF-8 with no byte order mark',
  }),
  'script-not-utf8': Object.freeze({
    reason: 'the script holds text that has no UTF-8 form',
    basis: 'script input is UTF-8; a lone surrogate has no UTF-8 encoding',
  }),
  'script-bidi-control': Object.freeze({
    reason: 'the script holds a Unicode bidirectional control character, which can make the text a reviewer approves read differently from the text that runs',
    basis: 'https://nvd.nist.gov/vuln/detail/CVE-2021-42574; https://www.unicode.org/reports/tr9/ (explicit directional formatting characters)',
  }),
  'script-too-large': Object.freeze({
    reason: 'the script is larger than the size cap configured for scripts',
    basis: 'the cap counts UTF-8 bytes',
  }),
  'script-empty': Object.freeze({ reason: 'the script holds no statement', basis: 'judgment' }),
  'script-unterminated': Object.freeze({
    reason: 'a string literal, delimited identifier or block comment is never closed',
    basis: 'judgment: a split that cannot tell where text ends could send a separator inside it',
  }),
  'go-count': Object.freeze({
    reason: 'GO with a count is not supported; write the batch out each time it should run',
    basis: `${GO_PAGE} (GO [count]); refusing rather than repeating the batch is judgment`,
  }),
  'go-line': Object.freeze({
    reason: 'a GO line may hold only GO and comments',
    basis: `${GO_PAGE} (a statement cannot share the GO line; no semicolon after GO); refusing is judgment`,
  }),
  'sqlcmd-command': Object.freeze({
    reason: 'a line starting with a colon is a sqlcmd command, and this server runs no sqlcmd commands',
    basis: `${SQLCMD_COMMANDS_PAGE}; refusing is judgment`,
  }),
  'sqlcmd-variable': Object.freeze({
    reason: 'a sqlcmd scripting variable $(name) is not substituted by this server',
    basis: `${SQLCMD_COMMANDS_PAGE} (:Setvar); refusing is judgment`,
  }),
  'script-unreadable': Object.freeze({
    reason: 'the batch holds text this server and SQL Server may read differently',
    basis: 'judgment: the strict kernel lexer',
  }),
  'four-part-name': Object.freeze({
    reason: 'a four-part name reaches a linked server',
    basis: 'script tier static refusals: four-part names',
  }),
  'remote-rowset': Object.freeze({
    reason: 'a remote rowset function reaches outside the registered server',
    basis: 'script tier static refusals: the OPENROWSET family',
  }),
  'external-rest': Object.freeze({
    reason: 'sp_invoke_external_rest_endpoint sends data to an outside endpoint',
    basis:
      'script tier static refusals: external REST; https://learn.microsoft.com/en-us/sql/relational-databases/system-stored-procedures/sp-invoke-external-rest-endpoint-transact-sql',
  }),
  'system-procedure': Object.freeze({
    reason: 'EXECUTE of a system or extended procedure, or of a procedure named by a variable, is not allowed',
    basis: `script tier static refusals: EXECUTE of system or extended procedures; ${GO_PAGE} (a call that is the first statement may omit EXECUTE); the SP_, XP_ and SYS matching and the variable refusal are judgment`,
  }),
  'cross-database-call': Object.freeze({
    reason: 'a call to a procedure named with a database part is not allowed; the module check reads the target database only',
    basis: 'judgment: the module check never reads a procedure another database holds, so a three-part call could reach transaction control it did not see; a three-part name of the target database is refused too',
  }),
  'cross-database-write': Object.freeze({
    reason:
      'a write or DDL on an object named with a database part, a sequence value drawn from one, or a synonym, view or inline function over one, is not allowed; the module check reads the target database only',
    basis:
      'judgment: the module check never reads the triggers another database holds, so a write or DDL there could fire transaction control it did not see, and a sequence value survives the rollback (https://learn.microsoft.com/sql/t-sql/functions/next-value-for-transact-sql); ' +
      'targets are what INSERT, UPDATE, DELETE, MERGE, INTO, TRUNCATE TABLE and BULK INSERT name, what CREATE, ALTER or DROP TABLE, EXTERNAL TABLE, SEQUENCE or QUEUE names, ' +
      'the table after ON in an INDEX, STATISTICS or TRIGGER statement, what UPDATE STATISTICS names, what CREATE SYNONYM names after FOR, the sequence after NEXT VALUE FOR, ' +
      'the queue a RECEIVE reads, and the table DBCC CHECKIDENT names, inside a string too; an undelimited reserved word is never a target; ' +
      'a one-part target that is a common table expression over a name with a database part, or over another such expression, counts; ' +
      'an UPDATE or DELETE target also counts when it is the alias of such a name, of such an expression or of a derived table holding either, or the exposed name of such a name written with no alias, in its own query scope, ' +
      'the alias read past a call\'s arguments, an old-style hint, FOR SYSTEM_TIME and WITH hints, and an unreserved word that may start a statement counted as both alias and exposed name; ' +
      'a subquery, derived table or common table expression body is its own scope; after a FOR SYSTEM_TIME clause it cannot read, every UPDATE or DELETE target of that scope counts; ' +
      'a statement ends at a semicolon, before a top-level INSERT, UPDATE, DELETE or MERGE that starts one, and before a top-level SELECT, DECLARE, PRINT, IF, EXEC, RETURN or RAISERROR after an UPDATE or DELETE, and a doubtful boundary joins two statements; ' +
      'names compare upper-cased without trailing spaces; ' +
      'a view, anywhere in the batch and inside CREATE SCHEMA too, or an inline table-valued function whose definition reads a table source with a database part is refused, since a later batch can write through it; ' +
      'any table source of three or more parts counts, so a three-part name of the target database and a method called on a column in a FROM or APPLY entry are refused too',
  }),
  'not-in-transaction': Object.freeze({
    reason: 'a statement that cannot run inside a user transaction is not allowed',
    basis: [
      'https://learn.microsoft.com/sql/t-sql/statements/alter-database-transact-sql#remarks',
      'https://learn.microsoft.com/sql/t-sql/statements/create-database-transact-sql#remarks',
      'https://learn.microsoft.com/sql/t-sql/statements/drop-database-transact-sql#limitations',
      'https://learn.microsoft.com/sql/t-sql/statements/backup-transact-sql#remarks',
      'https://learn.microsoft.com/sql/relational-databases/backup-restore/restore-a-differential-database-backup-sql-server',
      'https://learn.microsoft.com/sql/t-sql/language-elements/reconfigure-transact-sql#remarks',
    ].join(' '),
  }),
  'use-database': Object.freeze({ reason: 'USE is not allowed; a script runs in the database it targets', basis: PARITY }),
  'dynamic-sql': Object.freeze({ reason: 'EXECUTE of a string (dynamic SQL) is not allowed', basis: PARITY }),
  'while-goto': Object.freeze({ reason: 'WHILE and GOTO are not allowed', basis: PARITY }),
  'commit-without-begin': Object.freeze({
    reason: 'COMMIT without BEGIN TRAN',
    basis: `${PARITY}: counted over the whole script, a COMMIT beyond the BEGIN TRAN count would commit the server's own transaction`,
  }),
  'distributed-transaction': Object.freeze({ reason: 'BEGIN DISTRIBUTED TRANSACTION is not allowed', basis: PARITY }),
  'statement-after-transaction-end': Object.freeze({
    reason: 'after COMMIT or ROLLBACK, only RAISERROR, THROW, PRINT, COMMIT and ROLLBACK may follow in that batch',
    basis: `${PARITY}: after the script's own COMMIT or ROLLBACK, later statements could run outside the server transaction (https://learn.microsoft.com/sql/t-sql/language-elements/begin-transaction-transact-sql#remarks); an allow-list, so a statement no list names is refused; BEGIN, END, ELSE and IF are read as structure around allowed statements only; a later batch is not sent when the batch before it left @@TRANCOUNT below the runner's levels`,
  }),
  'module-transaction-control': Object.freeze({
    reason: 'transaction control in a module body',
    basis: `${PARITY}: a module the script creates could later run its own COMMIT or ROLLBACK inside the server transaction`,
  }),
  'implicit-transactions': Object.freeze({
    reason: 'SET IMPLICIT_TRANSACTIONS ON and SET ANSI_DEFAULTS ON are not allowed; both turn implicit transactions on',
    basis: 'https://learn.microsoft.com/sql/t-sql/statements/set-implicit-transactions-transact-sql#remarks',
  }),
  impersonation: Object.freeze({
    reason: 'switching the security context (EXECUTE AS LOGIN or USER, SETUSER) outside a module body is not allowed',
    basis: 'a script runs as the configured write principal and does not change who it runs as',
  }),
  'server-operation': Object.freeze({
    reason: 'a statement that acts on the server or reads outside data is not allowed',
    basis: 'SHUTDOWN, KILL, BULK INSERT and external data sources, tables and file formats reach past the target database',
  }),
  dbcc: Object.freeze({
    reason: 'only allow-listed read and check DBCC commands are allowed, without the CLEAR or REPAIR_ options',
    basis:
      'allow-list: CHECKIDENT, CHECKCONSTRAINTS, SHOW_STATISTICS, CHECKDB, CHECKTABLE, CHECKALLOC, CHECKCATALOG, USEROPTIONS, OPENTRAN, INPUTBUFFER, SQLPERF; ' +
      'SQLPERF CLEAR resets server-wide statistics, which no rollback restores (https://learn.microsoft.com/sql/t-sql/database-console-commands/dbcc-sqlperf-transact-sql); ' +
      'REPAIR_ options need single-user mode and can lose data (https://learn.microsoft.com/sql/t-sql/database-console-commands/dbcc-checkdb-transact-sql), so refusing them is judgment; ' +
      'CHECKIDENT RESEED is rolled back with the dry run (container suite); CHECKIDENT of a variable is refused, since the table it names cannot be read (judgment)',
  }),
});

const BIDI_CONTROL = /\p{Bidi_Control}/u;

/**
 * @typedef {{ text: string, line: number }} Batch
 * @typedef {{ ok: false, rule: string, reason: string, batch?: number, line?: number }} ScriptRefusal
 */

/**
 * @param {string} rule
 * @param {{ batch?: number, line?: number, keyword?: string }} [where]
 * @returns {ScriptRefusal}
 */
function refuseScript(rule, { batch, line, keyword } = {}) {
  const base = SCRIPT_RULES[rule].reason;
  return {
    ok: false,
    rule,
    reason: keyword === undefined ? base : `${base} (${keyword})`,
    ...(batch === undefined ? {} : { batch }),
    ...(line === undefined ? {} : { line }),
  };
}

/**
 * Splits a script on GO lines the way sqlcmd does, keeping each batch's text as written. A GO
 * line is one that starts outside any string literal, delimited identifier or block comment and
 * holds only GO, whitespace and comments.
 * @param {string} text
 * @param {{ maxBytes: number }} options
 * @returns {{ ok: true, batches: Batch[] } | ScriptRefusal}
 */
export function splitScript(text, { maxBytes } = {}) {
  if (!Number.isSafeInteger(maxBytes) || maxBytes <= 0) throw new TypeError('splitScript needs maxBytes as a positive integer');
  if (typeof text !== 'string') throw new TypeError('splitScript needs the script text as a string');
  if (text.startsWith('﻿')) return refuseScript('script-bom', { batch: 0 });
  if (!text.isWellFormed()) return refuseScript('script-not-utf8', { batch: 0 });
  if (BIDI_CONTROL.test(text)) return refuseScript('script-bidi-control', { batch: 0 });
  if (new TextEncoder().encode(text).length > maxBytes) return refuseScript('script-too-large', { batch: 0 });

  /** @type {Batch[]} */
  const batches = [];
  let mode = 'code';
  let depth = 0;
  let openedAt = 0;
  let batchStart = 0;
  let batchLine = 1;
  let batchHasContent = false;
  let lineStart = 0;

  for (let lineNo = 1; lineStart <= text.length; lineNo += 1) {
    const newline = text.indexOf('\n', lineStart);
    const lineEnd = newline === -1 ? text.length : newline;
    const where = { batch: batches.length + 1, line: lineNo };
    const startedInCode = mode === 'code';
    if (startedInCode && text.slice(lineStart, lineEnd).trimStart().startsWith(':')) return refuseScript('sqlcmd-command', where);

    let residue = '';
    let lineHasContent = false;
    for (let i = lineStart; i < lineEnd; i += 1) {
      const c = text[i];
      const next = text[i + 1];
      if (mode === 'block') {
        if (c === '/' && next === '*') {
          depth += 1;
          i += 1;
        } else if (c === '*' && next === '/') {
          depth -= 1;
          i += 1;
          if (depth === 0) mode = 'code';
        }
        continue;
      }
      if (mode === 'code') {
        if (c === '-' && next === '-') break;
        if (c === '/' && next === '*') {
          mode = 'block';
          depth = 1;
          openedAt = lineNo;
          i += 1;
          residue += ' ';
          continue;
        }
        if (c === '$' && next === '(') return refuseScript('sqlcmd-variable', where);
        const close = c === "'" ? "'" : c === '[' ? ']' : c === '"' ? '"' : undefined;
        if (close !== undefined) {
          mode = close;
          openedAt = lineNo;
        }
      } else if (c === mode) {
        if (next === mode) {
          residue += c;
          i += 1;
        } else {
          mode = 'code';
        }
      }
      residue += c;
      if (!/\s/u.test(c)) lineHasContent = true;
    }

    const words = residue.trim();
    let separator = false;
    if (startedInCode && /^go(?![\p{L}\p{N}_@#$])/iu.test(words)) {
      if (/^go\s+[0-9]/iu.test(words)) return refuseScript('go-count', where);
      if (words.length > 2 || mode !== 'code') return refuseScript('go-line', where);
      separator = true;
    }
    if (separator) {
      if (batchHasContent) batches.push({ text: text.slice(batchStart, lineStart), line: batchLine });
      batchStart = lineEnd + 1;
      batchLine = lineNo + 1;
      batchHasContent = false;
    } else if (lineHasContent) {
      batchHasContent = true;
    }
    lineStart = lineEnd + 1;
  }

  if (mode !== 'code') return refuseScript('script-unterminated', { batch: batches.length + 1, line: openedAt });
  if (batchHasContent) batches.push({ text: text.slice(batchStart), line: batchLine });
  if (batches.length === 0) return refuseScript('script-empty', { batch: 0 });
  return { ok: true, batches };
}

/** @typedef {{ kind: string, value: string }} Token */

/** @param {Token | undefined} t */
const isName = (t) => t?.kind === 'ident' || (t?.kind === 'word' && !t.value.startsWith('@'));
/** @param {Token | undefined} t */
const isVariable = (t) => t?.kind === 'word' && t.value.startsWith('@');
/** @param {Token | undefined} t @param {string} value */
const isPunct = (t, value) => t?.kind === 'punct' && t.value === value;
/** @param {Token | undefined} t @param {string[]} values */
const isWord = (t, ...values) => t?.kind === 'word' && values.includes(t.value);

/**
 * A name part as names are compared: upper-cased, without trailing spaces. Judgment: SQL Server
 * compares names the way it compares strings, ignoring trailing spaces
 * (https://learn.microsoft.com/sql/t-sql/language-elements/string-comparison-assignment), so
 * [x ] names x.
 * @param {string} value
 */
const namePart = (value) => value.toUpperCase().replace(/ +$/u, '');

/**
 * Reads a dotted name starting at a name token, and the index after it; an empty part sits only
 * between two dots.
 * @param {Token[]} tokens
 * @param {number} start
 * @returns {{ parts: string[], next: number }}
 */
function readNameAt(tokens, start) {
  if (!isName(tokens[start])) return { parts: [], next: start };
  const parts = [namePart(tokens[start].value)];
  let i = start + 1;
  while (isPunct(tokens[i], '.')) {
    if (isName(tokens[i + 1])) {
      parts.push(namePart(tokens[i + 1].value));
      i += 2;
    } else if (isPunct(tokens[i + 1], '.')) {
      parts.push('');
      i += 1;
    } else {
      break;
    }
  }
  return { parts, next: i };
}

/** @param {Token[]} tokens @param {number} start */
const readName = (tokens, start) => readNameAt(tokens, start).parts;

/** @param {string[]} parts */
function isSystemProcedure(parts) {
  const last = parts.at(-1) ?? '';
  return last.startsWith('SP_') || last.startsWith('XP_') || parts.at(-2) === 'SYS';
}

const REMOTE_WORDS = REMOTE_REFUSALS.map(([word]) => word);
const NOT_IN_TRANSACTION = ['BACKUP', 'RESTORE', 'RECONFIGURE'];
const MODULE_KINDS = ['PROC', 'PROCEDURE', 'FUNCTION', 'TRIGGER'];
const DBCC_ALLOWED = [
  'CHECKIDENT',
  'CHECKCONSTRAINTS',
  'SHOW_STATISTICS',
  'CHECKDB',
  'CHECKTABLE',
  'CHECKALLOC',
  'CHECKCATALOG',
  'USEROPTIONS',
  'OPENTRAN',
  'INPUTBUFFER',
  'SQLPERF',
];
/** A DBCC option that changes server or database state the dry run's rollback does not cover: CLEAR resets statistics, REPAIR_* repairs. */
const isStateOption = (t) => t?.kind === 'word' && (t.value === 'CLEAR' || t.value.startsWith('REPAIR_'));
const TRANSACTION_END = ['COMMIT', 'ROLLBACK'];
const TRAN = ['TRAN', 'TRANSACTION'];
const IMPLICIT_ON = ['IMPLICIT_TRANSACTIONS', 'ANSI_DEFAULTS'];
/** The statements D31 lets follow a COMMIT or ROLLBACK. */
const AFTER_END = ['RAISERROR', 'THROW', 'PRINT', ...TRANSACTION_END];
/**
 * Structure read around allowed statements after a COMMIT or ROLLBACK: END bare or before TRY or
 * CATCH, BEGIN bare or before TRY or CATCH, ELSE, and IF with a condition that holds no statement.
 * Each one is a widening of D31's list that ADR 0086 amendment G names.
 */
export const AFTER_END_WIDENINGS = Object.freeze(['END', 'BEGIN', 'ELSE', 'IF']);
/** Keywords a refusal may name; any other first token is named by its kind, so no name from a script reaches a reason. */
const NAMED_WORDS = [
  ...AFTER_END,
  ...AFTER_END_WIDENINGS,
  ...['ADD', 'ALTER', 'BACKUP', 'BREAK', 'BULK', 'CHECKPOINT', 'CLOSE', 'CONTINUE', 'CONVERSATION', 'CREATE', 'DBCC'],
  ...['DEALLOCATE', 'DECLARE', 'DELETE', 'DENY', 'DIALOG', 'DISABLE', 'DROP', 'ENABLE', 'EXEC', 'EXECUTE', 'FETCH'],
  ...['FROM', 'GET', 'GOTO', 'GRANT', 'INSERT', 'INTO', 'KILL', 'MERGE', 'MOVE', 'NEXT', 'OPEN', 'RECEIVE', 'RECONFIGURE'],
  ...['RESTORE', 'RETURN', 'REVERT', 'REVOKE', 'SAVE', 'SELECT', 'SEND', 'SET', 'SETUSER', 'SHUTDOWN', 'TRAN'],
  ...['TRANSACTION', 'TRUNCATE', 'UPDATE', 'UPDATETEXT', 'USE', 'WAITFOR', 'WHILE', 'WITH', 'WRITETEXT'],
];
/**
 * T-SQL reserved keywords (https://learn.microsoft.com/sql/t-sql/language-elements/reserved-keywords-transact-sql):
 * one names an object only when delimited, so an undelimited one is never an alias or a target.
 */
const RESERVED = new Set(
  `ADD EXTERNAL PROCEDURE ALL FETCH PUBLIC ALTER FILE RAISERROR AND FILLFACTOR READ ANY FOR READTEXT AS FOREIGN RECONFIGURE
  ASC FREETEXT REFERENCES AUTHORIZATION FREETEXTTABLE REPLICATION BACKUP FROM RESTORE BEGIN FULL RESTRICT BETWEEN FUNCTION
  RETURN BREAK GOTO REVERT BROWSE GRANT REVOKE BULK GROUP RIGHT BY HAVING ROLLBACK CASCADE HOLDLOCK ROWCOUNT CASE IDENTITY
  ROWGUIDCOL CHECK IDENTITY_INSERT RULE CHECKPOINT IDENTITYCOL SAVE CLOSE IF SCHEMA CLUSTERED IN SECURITYAUDIT COALESCE INDEX
  SELECT COLLATE INNER SEMANTICKEYPHRASETABLE COLUMN INSERT SEMANTICSIMILARITYDETAILSTABLE COMMIT INTERSECT
  SEMANTICSIMILARITYTABLE COMPUTE INTO SESSION_USER CONSTRAINT IS SET CONTAINS JOIN SETUSER CONTAINSTABLE KEY SHUTDOWN
  CONTINUE KILL SOME CONVERT LEFT STATISTICS CREATE LIKE SYSTEM_USER CROSS LINENO TABLE CURRENT LOAD TABLESAMPLE CURRENT_DATE
  MERGE TEXTSIZE CURRENT_TIME NATIONAL THEN CURRENT_TIMESTAMP NOCHECK TO CURRENT_USER NONCLUSTERED TOP CURSOR NOT TRAN
  DATABASE NULL TRANSACTION DBCC NULLIF TRIGGER DEALLOCATE OF TRUNCATE DECLARE OFF TRY_CONVERT DEFAULT OFFSETS TSEQUAL DELETE
  ON UNION DENY OPEN UNIQUE DESC OPENDATASOURCE UNPIVOT DISK OPENQUERY UPDATE DISTINCT OPENROWSET UPDATETEXT DISTRIBUTED
  OPENXML USE DOUBLE OPTION USER DROP OR VALUES DUMP ORDER VARYING ELSE OUTER VIEW END OVER WAITFOR ERRLVL PERCENT WHEN
  ESCAPE PIVOT WHERE EXCEPT PLAN WHILE EXEC PRECISION WITH EXECUTE PRIMARY EXISTS PRINT WRITETEXT EXIT PROC`.split(/\s+/u),
);
/** Unreserved words that may start the next statement when no semicolon ends one; after a table source each counts as an alias and leaves the exposed name too (judgment). */
const DOUBTFUL_ALIASES = ['THROW', 'SEND', 'RECEIVE', 'GET', 'MOVE', 'ENABLE', 'DISABLE', 'OUTPUT', 'WINDOW'];
const OPERATOR_PUNCT = ['+', '-', '*', '/', '%', '=', '<', '>', '!', '&', '|', '^', '~'];
const OPERATOR_WORDS = ['AND', 'OR', 'LIKE', 'IN', 'BETWEEN', 'ESCAPE', 'NOT'];
const RAISERROR_OPTIONS = ['LOG', 'NOWAIT', 'SETERROR'];

/** @param {Token} t */
const tokenName = (t) => (t.kind === 'word' && NAMED_WORDS.includes(t.value) ? t.value : t.kind === 'word' || t.kind === 'ident' ? 'name' : t.kind);

/**
 * Index after the parenthesized group opening at i, or the token that may not stand in it: a
 * group never holds NEXT, since a sequence value it draws survives the rollback.
 * @param {Token[]} tokens
 * @param {number} i
 * @returns {{ next: number } | { bad: Token }}
 */
function skipGroup(tokens, i) {
  let depth = 0;
  for (let j = i; j < tokens.length; j += 1) {
    if (isPunct(tokens[j], '(')) depth += 1;
    else if (isPunct(tokens[j], ')')) depth -= 1;
    else if (isWord(tokens[j], 'NEXT')) return { bad: tokens[j] };
    if (depth === 0) return { next: j + 1 };
  }
  return { bad: tokens[i] };
}

/**
 * Index after the CASE expression starting at i, through the END that closes it; nested CASE
 * expressions count. Like a group, it never holds NEXT.
 * @param {Token[]} tokens
 * @param {number} i
 * @returns {{ next: number } | { bad: Token }}
 */
function skipCase(tokens, i) {
  let depth = 0;
  for (let j = i; j < tokens.length; j += 1) {
    if (isWord(tokens[j], 'CASE')) depth += 1;
    else if (isWord(tokens[j], 'END')) depth -= 1;
    else if (isWord(tokens[j], 'NEXT')) return { bad: tokens[j] };
    if (depth === 0) return { next: j + 1 };
  }
  return { bad: tokens[i] };
}

/**
 * Index after the expression starting at i: operands (a literal, a variable, a name with an
 * optional call, a group or a CASE expression) joined by operators. The expression ends at the first token that
 * neither continues it nor joins another operand, so a statement after it is read as a statement.
 * @param {Token[]} tokens
 * @param {number} i
 * @returns {{ next: number } | { bad: Token }}
 */
function skipExpression(tokens, i) {
  let operand = true;
  for (;;) {
    const t = tokens[i];
    if (operand) {
      if (t === undefined || isWord(t, 'NEXT')) return { bad: t ?? tokens[i - 1] };
      if (isPunct(t, '(') || isWord(t, 'CASE')) {
        const group = isWord(t, 'CASE') ? skipCase(tokens, i) : skipGroup(tokens, i);
        if ('bad' in group) return group;
        i = group.next;
        operand = false;
      } else if ((t.kind === 'punct' && OPERATOR_PUNCT.includes(t.value)) || isWord(t, 'NOT', 'EXISTS')) {
        i += 1;
      } else if (t.kind === 'punct') {
        return { bad: t };
      } else {
        i += isWord(t, 'N') && tokens[i + 1]?.kind === 'string' ? 2 : 1;
        while (isPunct(tokens[i], '.') && isName(tokens[i + 1])) i += 2;
        if (isPunct(tokens[i], '(') && (t.kind === 'word' || t.kind === 'ident')) {
          const call = skipGroup(tokens, i);
          if ('bad' in call) return call;
          i = call.next;
        }
        operand = false;
      }
    } else if (t !== undefined && ((t.kind === 'punct' && OPERATOR_PUNCT.includes(t.value) && t.value !== '~') || isWord(t, ...OPERATOR_WORDS))) {
      i += 1;
      operand = true;
    } else if (isWord(t, 'IS')) {
      i += isWord(tokens[i + 1], 'NOT') ? 2 : 1;
      if (!isWord(tokens[i], 'NULL')) return { bad: tokens[i] ?? t };
      i += 1;
    } else {
      return { next: i };
    }
  }
}

/**
 * The first token, from `start` on, that D31's allow-list does not let follow a COMMIT or
 * ROLLBACK, or undefined when every statement is allowed.
 * @param {Token[]} tokens
 * @param {number} start
 * @returns {Token | undefined}
 */
function afterEndRefusal(tokens, start) {
  const starts = [...AFTER_END, ...AFTER_END_WIDENINGS];
  const widened = (t, ...words) => isWord(t, ...words.filter((word) => AFTER_END_WIDENINGS.includes(word)));
  let i = start;
  while (i < tokens.length) {
    const t = tokens[i];
    /** @type {{ next: number } | { bad: Token }} */
    let step = { next: i + 1 };
    if (isPunct(t, ';') || widened(t, 'ELSE')) {
      step = { next: i + 1 };
    } else if (isWord(t, ...TRANSACTION_END)) {
      let j = i + 1;
      if (isWord(tokens[j], 'WORK')) j += 1;
      else if (isWord(tokens[j], ...TRAN)) {
        j += 1;
        const name = tokens[j];
        if (name?.kind === 'ident' || (name?.kind === 'word' && !starts.includes(name.value) && !NAMED_WORDS.includes(name.value))) j += 1;
      }
      step = t.value === 'COMMIT' && isWord(tokens[j], 'WITH') && isPunct(tokens[j + 1], '(') ? skipGroup(tokens, j + 1) : { next: j };
    } else if (isWord(t, 'RAISERROR')) {
      step = isPunct(tokens[i + 1], '(') ? skipGroup(tokens, i + 1) : { bad: t };
      if ('next' in step && isWord(tokens[step.next], 'WITH')) {
        let j = step.next + 1;
        while (isWord(tokens[j], ...RAISERROR_OPTIONS) && isPunct(tokens[j + 1], ',')) j += 2;
        step = isWord(tokens[j], ...RAISERROR_OPTIONS) ? { next: j + 1 } : { bad: tokens[j] ?? t };
      }
    } else if (isWord(t, 'THROW')) {
      const argument = (j) => (isWord(tokens[j], 'N') && tokens[j + 1]?.kind === 'string' ? j + 2 : ['number', 'string'].includes(tokens[j]?.kind) || isVariable(tokens[j]) ? j + 1 : -1);
      let j = i + 1;
      const first = argument(j);
      if (first !== -1) {
        const second = isPunct(tokens[first], ',') ? argument(first + 1) : -1;
        const third = second !== -1 && isPunct(tokens[second], ',') ? argument(second + 1) : -1;
        if (third === -1) return t;
        j = third;
      }
      step = { next: j };
    } else if (isWord(t, 'PRINT') || widened(t, 'IF')) {
      step = skipExpression(tokens, i + 1);
    } else if (widened(t, 'BEGIN', 'END')) {
      step = { next: isWord(tokens[i + 1], 'TRY', 'CATCH') ? i + 2 : i + 1 };
    } else {
      return t;
    }
    if ('bad' in step) return step.bad;
    i = step.next;
  }
  return undefined;
}

/** @param {Token[]} tokens */
const firstStatement = (tokens) => {
  let i = 0;
  while (isPunct(tokens[i], ';')) i += 1;
  return i;
};

/**
 * Index of the object kind word in a batch that starts with CREATE, ALTER or CREATE OR ALTER, or
 * the batch length when it starts otherwise.
 * @param {Token[]} tokens
 */
function createdKindAt(tokens) {
  const i = firstStatement(tokens);
  if (isWord(tokens[i], 'CREATE') && isWord(tokens[i + 1], 'OR') && isWord(tokens[i + 2], 'ALTER')) return i + 3;
  return isWord(tokens[i], 'CREATE', 'ALTER') ? i + 1 : tokens.length;
}

/**
 * Whether a batch creates or alters a view or an inline table-valued function, either of which a
 * later batch can write through, whose definition reads a table source with a database part. A
 * view may stand anywhere in the batch, inside CREATE SCHEMA too, so every one is read to the batch
 * end; a permission named CREATE VIEW or ALTER VIEW is not one.
 * @param {Token[]} tokens
 */
function createsRemoteView(tokens) {
  const inline = tokens.some((t, j) => isWord(t, 'RETURNS') && isWord(tokens[j + 1], 'TABLE'));
  const { tableAt } = layout(tokens);
  return tokens.some(
    (t, i) =>
      (isWord(t, 'VIEW') || (inline && isWord(t, 'FUNCTION'))) &&
      isWord(tokens[i - 1], 'CREATE', 'ALTER') &&
      !isWord(tokens[i - 2], 'GRANT', 'DENY', 'REVOKE') &&
      !isPunct(tokens[i - 2], ',') &&
      holdsRemoteSource(tokens, tableAt, i + 1, tokens.length, new Set()),
  );
}

/**
 * Index where a module body starts: a batch that creates or alters a procedure, function or
 * trigger holds that one statement, and everything after its first AS is the body. A batch that
 * creates no module has no body.
 * @param {Token[]} tokens
 */
function bodyStart(tokens) {
  const i = createdKindAt(tokens);
  if (!isWord(tokens[i], ...MODULE_KINDS)) return tokens.length;
  const as = tokens.findIndex((t, j) => j > i && isWord(t, 'AS'));
  return as === -1 ? tokens.length : as + 1;
}

/**
 * Per-batch rules in table order; each returns the matched keyword, true, or undefined.
 * Only the BEGIN TRAN and COMMIT counts carry across batches.
 * @type {[string, (tokens: Token[], count: { begins: number, commits: number }) => string | true | undefined][]}
 */
const BATCH_RULES = [
  ['four-part-name', (tokens) => (tokens.some((t, i) => !isPunct(tokens[i - 1], '.') && readName(tokens, i).length >= 4) ? true : undefined)],
  ['remote-rowset', (tokens) => tokens.find((t) => isWord(t, ...REMOTE_WORDS))?.value],
  [
    'external-rest',
    (tokens) => (tokens.some((t) => isName(t) && t.value.toUpperCase() === 'SP_INVOKE_EXTERNAL_REST_ENDPOINT') ? true : undefined),
  ],
  [
    'system-procedure',
    (tokens) => {
      if (isSystemProcedure(readName(tokens, firstStatement(tokens)))) return true;
      for (let i = 0; i < tokens.length; i += 1) {
        if (isWord(tokens[i], 'CREATE') && isWord(tokens[i + 1], 'SYNONYM')) {
          const target = tokens.findIndex((t, j) => j > i + 1 && isWord(t, 'FOR'));
          if (target === -1 || isSystemProcedure(readName(tokens, target + 1))) return true;
        }
        if (!isWord(tokens[i], 'EXEC', 'EXECUTE')) continue;
        let j = i + 1;
        if (isVariable(tokens[j])) {
          if (!isPunct(tokens[j + 1], '=')) return true;
          j += 2;
          if (isVariable(tokens[j])) return true;
        }
        if (isSystemProcedure(readName(tokens, j))) return true;
      }
      return undefined;
    },
  ],
  ['cross-database-call', (tokens) => (callNames(tokens).some((parts) => parts.length >= 3) ? true : undefined)],
  [
    'cross-database-write',
    (tokens) => {
      if (createsRemoteView(tokens)) return true;
      return statementSpans(tokens).some(([from, to]) => writesRemote(tokens.slice(from, to))) ? true : undefined;
    },
  ],
  [
    'not-in-transaction',
    (tokens) => {
      for (let i = 0; i < tokens.length; i += 1) {
        if (isWord(tokens[i], ...NOT_IN_TRANSACTION)) return tokens[i].value;
        if (isWord(tokens[i], 'ALTER', 'CREATE', 'DROP') && isWord(tokens[i + 1], 'DATABASE')) return `${tokens[i].value} DATABASE`;
      }
      return undefined;
    },
  ],
  ['use-database', (tokens) => (tokens.some((t) => isWord(t, 'USE')) ? true : undefined)],
  ['dynamic-sql', (tokens) => (tokens.some((t, i) => isWord(t, 'EXEC', 'EXECUTE') && isPunct(tokens[i + 1], '(')) ? true : undefined)],
  ['while-goto', (tokens) => tokens.find((t) => isWord(t, 'WHILE', 'GOTO'))?.value],
  [
    'distributed-transaction',
    (tokens) => (tokens.some((t, i) => isWord(t, 'BEGIN') && isWord(tokens[i + 1], 'DISTRIBUTED')) ? true : undefined),
  ],
  [
    'commit-without-begin',
    (tokens, count) => {
      const end = bodyStart(tokens);
      for (let i = 0; i < end; i += 1) {
        if (isWord(tokens[i], 'BEGIN') && isWord(tokens[i + 1], ...TRAN)) count.begins += 1;
        if (isWord(tokens[i], 'COMMIT')) {
          count.commits += 1;
          if (count.commits > count.begins) return true;
        }
      }
      return undefined;
    },
  ],
  [
    'statement-after-transaction-end',
    (tokens) => {
      const end = bodyStart(tokens);
      const from = tokens.findIndex((t, i) => i < end && isWord(t, ...TRANSACTION_END));
      if (from === -1) return undefined;
      const bad = afterEndRefusal(tokens, from);
      return bad === undefined ? undefined : `${tokenName(bad)} after ${tokens[from].value}`;
    },
  ],
  [
    'module-transaction-control',
    (tokens) => {
      for (let i = bodyStart(tokens); i < tokens.length; i += 1) {
        if (isWord(tokens[i], ...TRANSACTION_END)) return true;
        if (isWord(tokens[i], 'BEGIN') && isWord(tokens[i + 1], ...TRAN, 'DISTRIBUTED')) return true;
        if (isWord(tokens[i], 'SAVE') && isWord(tokens[i + 1], ...TRAN)) return true;
      }
      return undefined;
    },
  ],
  [
    'implicit-transactions',
    (tokens) => {
      const end = bodyStart(tokens);
      for (let i = 0; i < end; i += 1) {
        if (!isWord(tokens[i], 'SET')) continue;
        const options = [];
        let j = i + 1;
        while (tokens[j]?.kind === 'word') {
          options.push(tokens[j].value);
          j += 1;
          if (!isPunct(tokens[j], ',')) break;
          j += 1;
        }
        const option = options.find((name) => IMPLICIT_ON.includes(name));
        if (option !== undefined && isWord(tokens[j], 'ON')) return `SET ${option} ON`;
      }
      return undefined;
    },
  ],
  [
    'impersonation',
    (tokens) => {
      if (tokens.some((t) => isWord(t, 'SETUSER'))) return 'SETUSER';
      const end = bodyStart(tokens);
      for (let i = 0; i < end; i += 1) {
        if (isWord(tokens[i], 'EXEC', 'EXECUTE') && isWord(tokens[i + 1], 'AS') && isWord(tokens[i + 2], 'LOGIN', 'USER')) {
          return `EXECUTE AS ${tokens[i + 2].value}`;
        }
      }
      return undefined;
    },
  ],
  [
    'server-operation',
    (tokens) => {
      for (let i = 0; i < tokens.length; i += 1) {
        const [t, next] = [tokens[i], tokens[i + 1]];
        if (isWord(t, 'SHUTDOWN', 'KILL')) return t.value;
        if (isWord(t, 'BULK') && isWord(next, 'INSERT')) return 'BULK INSERT';
        if (isWord(t, 'CREATE', 'ALTER') && isWord(next, 'EXTERNAL') && isWord(tokens[i + 2], 'DATA', 'TABLE', 'FILE')) {
          return `${t.value} EXTERNAL ${tokens[i + 2].value}`;
        }
      }
      return undefined;
    },
  ],
  [
    'dbcc',
    (tokens) => {
      for (let i = 0; i < tokens.length; i += 1) {
        if (!isWord(tokens[i], 'DBCC')) continue;
        if (!isWord(tokens[i + 1], ...DBCC_ALLOWED)) return true;
        if (isWord(tokens[i + 1], 'CHECKIDENT') && isPunct(tokens[i + 2], '(') && isVariable(tokens[i + 3])) return 'CHECKIDENT of a variable';
        let j = i + 2;
        if (isPunct(tokens[j], '(')) {
          const group = skipGroup(tokens, j);
          if ('bad' in group) return true;
          const option = tokens.slice(j, group.next).find(isStateOption);
          if (option !== undefined) return `${tokens[i + 1].value} ${option.value}`;
          j = group.next;
        }
        if (isWord(tokens[j], 'WITH')) {
          for (j += 1; tokens[j]?.kind === 'word' || isPunct(tokens[j], ','); j += 1) if (isStateOption(tokens[j])) return `${tokens[i + 1].value} ${tokens[j].value}`;
        }
      }
      return undefined;
    },
  ],
];

/**
 * Splits a script on GO lines, then checks every batch against the static rules, returning the
 * batches or the first refusal.
 * @param {string} text
 * @param {{ maxBytes: number }} options
 * @returns {{ ok: true, batches: Batch[] } | ScriptRefusal}
 */
export function checkScript(text, options) {
  const split = splitScript(text, options);
  if (!split.ok) return split;
  const count = { begins: 0, commits: 0 };
  for (const [index, { text: batchText, line }] of split.batches.entries()) {
    const where = { batch: index + 1, line };
    const { tokens, refusal } = tokenizeOrRefuse(batchText, { strict: true });
    if (refusal) return { ...refuseScript('script-unreadable', where), reason: `${SCRIPT_RULES['script-unreadable'].reason}: ${refusal.reason}` };
    for (const [rule, match] of BATCH_RULES) {
      const found = match(tokens, count);
      if (found !== undefined) return refuseScript(rule, { ...where, ...(found === true ? {} : { keyword: found }) });
    }
  }
  return split;
}

/**
 * The name parts of every procedure call in a batch or module definition: the name after EXEC or
 * EXECUTE (past a return-code variable), and a name that opens the text.
 * @param {Token[]} tokens
 * @returns {string[][]}
 */
function callNames(tokens) {
  const calls = [];
  if (!isWord(tokens[firstStatement(tokens)], ...NAMED_WORDS)) calls.push(readName(tokens, firstStatement(tokens)));
  for (let i = 0; i < tokens.length; i += 1) {
    if (!isWord(tokens[i], 'EXEC', 'EXECUTE') || isWord(tokens[i + 1], 'AS')) continue;
    calls.push(readName(tokens, isVariable(tokens[i + 1]) && isPunct(tokens[i + 2], '=') ? i + 3 : i + 1));
  }
  return calls.filter((parts) => parts.length > 0 && parts.at(-1) !== '');
}

const DML_WORDS = ['INSERT', 'UPDATE', 'DELETE', 'MERGE'];

/** Index after TOP (n) [PERCENT] at i, or i when no TOP stands there. */
function skipTop(tokens, i) {
  if (!isWord(tokens[i], 'TOP') || !isPunct(tokens[i + 1], '(')) return i;
  const next = groupEnd(tokens, i + 1);
  return isWord(tokens[next], 'PERCENT') ? next + 1 : next;
}

/**
 * Where each of the comma-separated names starting at i starts, and the index after the last.
 * @param {Token[]} tokens
 * @param {number} i
 * @returns {{ starts: number[], next: number }}
 */
function readNameList(tokens, i) {
  const starts = [];
  for (;;) {
    starts.push(i);
    const { next } = readNameAt(tokens, i);
    if (!isPunct(tokens[next], ',')) return { starts, next };
    i = next + 1;
  }
}

/** Object kinds whose CREATE, ALTER, DROP or TRUNCATE names may carry a database part. */
const DDL_KINDS = ['TABLE', 'SEQUENCE', 'QUEUE'];
const DDL_VERBS = ['CREATE', 'ALTER', 'DROP', 'TRUNCATE'];

/**
 * The parts of a DBCC CHECKIDENT table argument written as a string or a delimited name, which
 * holds the whole dotted name (https://learn.microsoft.com/sql/t-sql/database-console-commands/dbcc-checkident-transact-sql#arguments).
 * Every dot splits, so a dot inside a bracketed part only adds parts.
 * @param {Token | undefined} t
 */
const quotedNameParts = (t) => (t?.kind === 'string' || t?.kind === 'ident' ? t.value.split('.').map(namePart) : []);

/**
 * Every object a statement writes, changes by DDL, draws a sequence value from or aliases by
 * synonym, with the index of the word that names it: the name after INSERT, UPDATE, DELETE or
 * MERGE (past TOP and an optional FROM, INTO or STATISTICS; not a MERGE action after THEN), after
 * any INTO, the names after CREATE, ALTER, DROP [IF EXISTS] or TRUNCATE of a TABLE, SEQUENCE or
 * QUEUE (EXTERNAL TABLE too), the table after the ON that follows INDEX, STATISTICS or TRIGGER
 * [IF EXISTS] and their names (or follows INDEX directly, as in FULLTEXT INDEX), each table of a
 * DROP INDEX list, the name after FOR in CREATE SYNONYM, the sequence after NEXT VALUE FOR, the
 * queue after a RECEIVE's FROM, and the table DBCC CHECKIDENT names. BULK INSERT is read as INSERT.
 * A name that is an undelimited reserved word is no target, so a MERGE action, a permission list
 * or a referential action yields none. `binds` marks an UPDATE or DELETE target, which binds to
 * the FROM entry it names by alias or exposed name.
 * @param {Token[]} tokens
 * @returns {{ parts: string[], at: number, binds: boolean }[]}
 */
function writeTargets(tokens) {
  const targets = [];
  const push = (parts, at, binds = false) => {
    if (parts.length > 0) targets.push({ parts, at, binds });
  };
  const add = (start, at, binds = false) => {
    if (!(tokens[start]?.kind === 'word' && RESERVED.has(tokens[start].value))) push(readName(tokens, start), at, binds);
  };
  for (let i = 0; i < tokens.length; i += 1) {
    const t = tokens[i];
    if (isWord(t, 'INTO')) {
      add(i + 1, i);
    } else if (
      isWord(t, ...DDL_KINDS) &&
      (isWord(tokens[i - 1], ...DDL_VERBS) || (isWord(t, 'TABLE') && isWord(tokens[i - 1], 'EXTERNAL') && isWord(tokens[i - 2], ...DDL_VERBS)))
    ) {
      const j = isWord(tokens[i + 1], 'IF') && isWord(tokens[i + 2], 'EXISTS') ? i + 3 : i + 1;
      for (const start of readNameList(tokens, j).starts) add(start, i);
    } else if (isWord(t, 'INDEX', 'STATISTICS', 'TRIGGER')) {
      let j = isWord(tokens[i + 1], 'IF') && isWord(tokens[i + 2], 'EXISTS') ? i + 3 : i + 1;
      for (;;) {
        const on = isWord(tokens[j], 'ON') ? j : readNameList(tokens, j).next;
        if (!isWord(tokens[on], 'ON')) break;
        add(on + 1, i);
        const { next } = readNameAt(tokens, on + 1);
        const after = isWord(tokens[next], 'WITH') && isPunct(tokens[next + 1], '(') ? groupEnd(tokens, next + 1) : next;
        if (!isPunct(tokens[after], ',')) break;
        j = after + 1;
      }
    } else if (isWord(t, ...DML_WORDS) && !isWord(tokens[i - 1], 'THEN')) {
      let j = skipTop(tokens, i + 1);
      if (isWord(tokens[j], 'FROM', 'INTO', 'STATISTICS')) j += 1;
      add(j, i, isWord(t, 'UPDATE', 'DELETE'));
    } else if (isWord(t, 'SYNONYM') && isWord(tokens[i - 1], 'CREATE')) {
      const { next } = readNameAt(tokens, i + 1);
      if (isWord(tokens[next], 'FOR')) add(next + 1, i);
    } else if (isWord(t, 'NEXT') && isWord(tokens[i + 1], 'VALUE') && isWord(tokens[i + 2], 'FOR')) {
      add(i + 3, i);
    } else if (isWord(t, 'RECEIVE')) {
      for (let j = i + 1, depth = 0; j < tokens.length && depth >= 0; j += 1) {
        if (isPunct(tokens[j], '(')) depth += 1;
        else if (isPunct(tokens[j], ')')) depth -= 1;
        else if (depth === 0 && isWord(tokens[j], 'FROM')) {
          add(j + 1, i);
          break;
        }
      }
    } else if (isWord(t, 'DBCC') && isWord(tokens[i + 1], 'CHECKIDENT') && isPunct(tokens[i + 2], '(')) {
      const arg = isWord(tokens[i + 3], 'N') && tokens[i + 4]?.kind === 'string' ? i + 4 : i + 3;
      if (tokens[arg]?.kind === 'string' || tokens[arg]?.kind === 'ident') push(quotedNameParts(tokens[arg]), i);
      else add(arg, i);
    }
  }
  return targets;
}

/**
 * For each token, the query scope it sits in and whether a table source may start there. A scope
 * is the index of the ( that opens the innermost group whose first token is SELECT (a subquery,
 * derived table or common table expression body), or -1; any other group (a parenthesized join,
 * even one that opens with a derived table, or a call) stays in its scope. A table source starts after FROM, JOIN, APPLY or USING, after a comma in a
 * FROM list, and after a ( that stands where one may.
 * @param {Token[]} tokens
 * @returns {{ scope: number[], tableAt: boolean[] }}
 */
function layout(tokens) {
  const scope = [];
  const tableAt = [];
  const stack = [];
  let level = { scope: -1, inFrom: false };
  for (let i = 0; i < tokens.length; i += 1) {
    const [t, prev] = [tokens[i], tokens[i - 1]];
    scope.push(level.scope);
    tableAt.push(isWord(prev, 'FROM', 'JOIN', 'APPLY', 'USING') || (isPunct(prev, ',') && level.inFrom) || (isPunct(prev, '(') && tableAt[i - 1]));
    if (isPunct(t, '(')) {
      stack.push(level);
      level = { scope: isWord(tokens[i + 1], 'SELECT') ? i : level.scope, inFrom: false };
    } else if (isPunct(t, ')')) {
      level = stack.pop() ?? { scope: -1, inFrom: false };
    } else if (isWord(t, 'FROM')) {
      level.inFrom = true;
    } else if (isWord(t, 'CASE')) {
      level.cases = (level.cases ?? 0) + 1;
    } else if (isWord(t, 'END') && level.cases > 0) {
      level.cases -= 1;
    } else if (isPunct(t, ';') || (isWord(t, ...FROM_ENDS) && !(isWord(t, 'WHEN') && level.cases > 0) && !(isWord(t, 'MERGE') && isWord(tokens[i + 1], 'JOIN')))) {
      level.inFrom = false;
    }
  }
  return { scope, tableAt };
}

/** Words that end a FROM list, so a comma after one starts no table source; WHEN inside a CASE and the MERGE of a MERGE JOIN hint do not. */
const FROM_ENDS = ['WHERE', 'GROUP', 'HAVING', 'ORDER', 'OPTION', 'UNION', 'EXCEPT', 'INTERSECT', 'SELECT', 'SET', 'WHEN', 'VALUES', ...DML_WORDS];

/**
 * Whether a table source in tokens [from, to) has a database part, or is a one-part name in `ctes`.
 * @param {Token[]} tokens
 * @param {boolean[]} tableAt
 * @param {number} from
 * @param {number} to
 * @param {Set<string>} ctes
 */
function holdsRemoteSource(tokens, tableAt, from, to, ctes) {
  for (let i = from; i < to; i += 1) {
    if (!tableAt[i] || isPunct(tokens[i - 1], '.')) continue;
    const { parts } = readNameAt(tokens, i);
    if (parts.length >= 3 || (parts.length === 1 && ctes.has(parts[0]))) return true;
  }
  return false;
}

/**
 * Index after the FOR SYSTEM_TIME clause whose subclause starts at j (ALL, AS OF, FROM ... TO,
 * BETWEEN ... AND, CONTAINED IN), or undefined when it cannot be read.
 * @param {Token[]} tokens
 * @param {number} j
 */
function skipSystemTime(tokens, j) {
  const expression = (k) => {
    const end = skipExpression(tokens, k);
    return 'bad' in end ? undefined : end.next;
  };
  if (isWord(tokens[j], 'ALL')) return j + 1;
  if (isWord(tokens[j], 'AS') && isWord(tokens[j + 1], 'OF')) return expression(j + 2);
  if (isWord(tokens[j], 'BETWEEN')) return expression(j + 1);
  if (isWord(tokens[j], 'CONTAINED') && isWord(tokens[j + 1], 'IN') && isPunct(tokens[j + 2], '(')) return groupEnd(tokens, j + 2);
  if (!isWord(tokens[j], 'FROM')) return undefined;
  const to = expression(j + 1);
  return to !== undefined && isWord(tokens[to], 'TO') ? expression(to + 1) : undefined;
}

/** Index after the parenthesized group opening at i, counting depth only, or the token count when it never closes. */
function groupEnd(tokens, i) {
  let depth = 0;
  for (let j = i; j < tokens.length; j += 1) {
    if (isPunct(tokens[j], '(')) depth += 1;
    else if (isPunct(tokens[j], ')')) depth -= 1;
    if (depth === 0) return j + 1;
  }
  return tokens.length;
}

/**
 * What stands for a table with a database part in one statement. `ctes`: each common table
 * expression whose body reads a table source with a database part or another one of `ctes`, to a
 * fixpoint; it counts for every target of the statement. Per query scope (see layout), for a
 * remote source (a name with a database part, a name in `ctes`, or a parenthesized group holding
 * either): `aliases`, the alias written after it (past a call's arguments or an old-style hint, a
 * FOR SYSTEM_TIME clause and a WITH (hints) group, then AS, a delimited name or an unreserved word);
 * `exposed`, for a name with a database part and no alias, its last part and its last two parts
 * dot-joined (`.T` for an empty schema part); `opaque`, a FOR SYSTEM_TIME clause that cannot be
 * read, so every UPDATE or DELETE target of that scope counts. An UPDATE or DELETE target binds
 * only in its own scope.
 * @param {Token[]} tokens
 */
function remoteStandIns(tokens) {
  const { scope, tableAt } = layout(tokens);
  const definitions = cteDefinitions(tokens);
  const ctes = new Set();
  for (let grew = true; grew; ) {
    grew = false;
    for (const { name, from, next } of definitions) {
      if (ctes.has(name) || !holdsRemoteSource(tokens, tableAt, from, next, ctes)) continue;
      ctes.add(name);
      grew = true;
    }
  }
  /** @type {Map<number, { aliases: Set<string>, exposed: Set<string>, opaque: boolean }>} */
  const scopes = new Map();
  const scopeAt = (i) => scopes.get(scope[i]) ?? scopes.set(scope[i], { aliases: new Set(), exposed: new Set(), opaque: false }).get(scope[i]);
  for (let i = 0; i < tokens.length; i += 1) {
    if (!tableAt[i] || isPunct(tokens[i - 1], '.')) continue;
    let parts = [];
    let j;
    if (isPunct(tokens[i], '(')) {
      j = groupEnd(tokens, i);
      if (!holdsRemoteSource(tokens, tableAt, i + 1, j, ctes)) continue;
    } else {
      ({ parts, next: j } = readNameAt(tokens, i));
      if (!(parts.length >= 3 || (parts.length === 1 && ctes.has(parts[0])))) continue;
      if (isPunct(tokens[j], '(')) j = groupEnd(tokens, j);
    }
    const found = scopeAt(i);
    if (isWord(tokens[j], 'FOR') && isWord(tokens[j + 1], 'SYSTEM_TIME')) {
      j = skipSystemTime(tokens, j + 2);
      if (j === undefined) {
        found.opaque = true;
        continue;
      }
    }
    if (isWord(tokens[j], 'WITH') && isPunct(tokens[j + 1], '(')) j = groupEnd(tokens, j + 1);
    const as = isWord(tokens[j], 'AS');
    const alias = tokens[as ? j + 1 : j];
    const aliased = isName(alias) && (as || alias.kind === 'ident' || !RESERVED.has(alias.value));
    if (aliased) found.aliases.add(namePart(alias.value));
    const doubtful = aliased && !as && isWord(alias, ...DOUBTFUL_ALIASES);
    if (parts.length >= 3 && (!aliased || doubtful)) found.exposed.add(parts.at(-1)).add(parts.slice(-2).join('.'));
  }
  return { ctes, scopes, scope };
}

/**
 * Every definition shaped like a common table expression, `name [(columns)] AS (body)`: its
 * one-part name, upper-cased, where its body starts, and the index after the group that closes it.
 * @param {Token[]} tokens
 * @returns {{ name: string, from: number, next: number }[]}
 */
function cteDefinitions(tokens) {
  const found = [];
  for (let i = 0; i < tokens.length; i += 1) {
    if (isPunct(tokens[i - 1], '.') || isPunct(tokens[i + 1], '.') || !isName(tokens[i])) continue;
    const j = isPunct(tokens[i + 1], '(') ? groupEnd(tokens, i + 1) : i + 1;
    if (isWord(tokens[j], 'AS') && isPunct(tokens[j + 1], '(')) found.push({ name: namePart(tokens[i].value), from: j + 2, next: groupEnd(tokens, j + 1) });
  }
  return found;
}

/** Words after which an INSERT, UPDATE, DELETE or MERGE stays in the statement before it: a MERGE action, an event list, BULK INSERT and a permission. */
const DML_CONTINUES = ['THEN', 'FOR', 'OF', 'AFTER', 'BEFORE', 'BULK', 'GRANT', 'DENY', 'REVOKE'];
/** Words that cannot stand at the top level of an UPDATE or DELETE, so one after it starts the next statement. */
const AFTER_WRITE_STARTS = ['SELECT', 'DECLARE', 'PRINT', 'IF', 'EXEC', 'EXECUTE', 'RETURN', 'RAISERROR'];

/**
 * The [from, to) token ranges of a batch's statements, the scope an alias, exposed name or common
 * table expression binds in. A statement ends at a semicolon outside parentheses; before an
 * INSERT, UPDATE, DELETE or MERGE outside parentheses that starts one: not one after a common
 * table expression, a comma or a word in DML_CONTINUES, nor a referential action (ON DELETE or ON
 * UPDATE before CASCADE, SET or NO), nor one that opens a call such as UPDATE(), nor a MERGE join
 * hint (MERGE JOIN); and, once an UPDATE or DELETE has started, before a word in
 * AFTER_WRITE_STARTS outside parentheses. Two statements read as one only widen what counts, so
 * any doubt leaves them joined.
 * @param {Token[]} tokens
 * @returns {[number, number][]}
 */
function statementSpans(tokens) {
  const afterCte = new Set(cteDefinitions(tokens).map(({ next }) => next));
  const starts = [0];
  let depth = 0;
  let writing = false;
  for (let i = 0; i < tokens.length; i += 1) {
    const t = tokens[i];
    if (isPunct(t, '(')) depth += 1;
    else if (isPunct(t, ')')) depth -= 1;
    else if (depth !== 0) continue;
    else if (isPunct(t, ';')) {
      starts.push(i + 1);
      writing = false;
    } else if (writing && i > starts.at(-1) && isWord(t, ...AFTER_WRITE_STARTS)) {
      starts.push(i);
      writing = false;
    } else if (
      isWord(t, ...DML_WORDS) &&
      !isWord(tokens[i - 1], ...DML_CONTINUES) &&
      !(isWord(tokens[i - 1], 'ON') && isWord(tokens[i + 1], 'CASCADE', 'SET', 'NO')) &&
      !isPunct(tokens[i - 1], ',') &&
      !isPunct(tokens[i + 1], '(') &&
      !isWord(tokens[i + 1], 'JOIN')
    ) {
      if (i > starts.at(-1) && !afterCte.has(i)) starts.push(i);
      writing = isWord(t, 'UPDATE', 'DELETE');
    }
  }
  return starts.map((from, k) => [from, starts[k + 1] ?? tokens.length]);
}

/**
 * Whether one statement writes a target with a database part, or a one- or two-part target that
 * stands for one in that statement: a common table expression in `ctes` for any target, and for an
 * UPDATE or DELETE target an alias or exposed name of its own scope.
 * @param {Token[]} tokens
 */
function writesRemote(tokens) {
  const { ctes, scopes, scope } = remoteStandIns(tokens);
  const bound = (parts, at) => {
    const found = scopes.get(scope[at]);
    if (found === undefined) return false;
    const name = parts.join('.');
    return found.opaque || (parts.length === 1 && found.aliases.has(name)) || found.exposed.has(name) || (parts.length === 2 && found.exposed.has(`.${parts[1]}`));
  };
  const remote = ({ parts, at, binds }) => parts.length >= 3 || (parts.length === 1 && ctes.has(parts[0])) || (binds && bound(parts, at));
  return writeTargets(tokens).some(remote);
}

/**
 * The last part of each procedure name the batches call, upper-cased, for the runner's module
 * check. The schema part is dropped, so the check reads every procedure of that name in the
 * database, never fewer; a name with a database part never gets here (cross-database-call, and
 * moduleTransactionControl for a module definition).
 * @param {{ text: string }[]} batches Batches checkScript accepted, or module definitions with strict false.
 * @param {{ strict?: boolean }} [options]
 * @returns {string[]}
 */
export function calledProcedures(batches, { strict = true } = {}) {
  const names = new Set();
  for (const { text } of batches) {
    for (const parts of callNames(tokenizeOrRefuse(text, { strict }).tokens ?? [])) names.add(parts.at(-1));
  }
  return [...names].sort();
}

/**
 * The last part of each procedure name a CREATE or ALTER PROCEDURE in the batches defines,
 * upper-cased: a call to one of these needs no row in the database before the script runs.
 * @param {{ text: string }[]} batches Batches checkScript accepted.
 * @returns {string[]}
 */
export function createdProcedures(batches) {
  const names = new Set();
  for (const { text } of batches) {
    const { tokens } = tokenizeOrRefuse(text, { strict: true });
    for (let i = 0; i < tokens.length; i += 1) {
      if (isWord(tokens[i], 'CREATE', 'ALTER') && isWord(tokens[i + 1], 'PROC', 'PROCEDURE')) names.add(readName(tokens, i + 2).at(-1));
    }
  }
  names.delete(undefined);
  return [...names].sort();
}

/**
 * How many COMMIT words the batches hold: the most the script can lower @@TRANCOUNT by COMMIT,
 * whichever BEGIN TRAN an IF, an error or a RETURN skips at run time.
 * @param {{ text: string }[]} batches Batches checkScript accepted.
 */
export function commitCount(batches) {
  let commits = 0;
  for (const { text } of batches) commits += tokenizeOrRefuse(text, { strict: true }).tokens.filter((t) => isWord(t, 'COMMIT')).length;
  return commits;
}

/**
 * The transaction control a module definition holds (COMMIT, ROLLBACK, BEGIN TRAN, BEGIN
 * DISTRIBUTED, SAVE TRAN, or dynamic SQL that could run any of them), or undefined. A definition
 * that is missing (NULL for an encrypted or CLR module, or one the login may not see), that the
 * lexer cannot read, or that calls a procedure named with a database part, which the module
 * check cannot read, counts as holding it.
 * @param {string} definition
 * @returns {string | undefined}
 */
export function moduleTransactionControl(definition) {
  if (typeof definition !== 'string' || definition.trim() === '') return 'a definition this login cannot read';
  const { tokens, refusal } = tokenizeOrRefuse(definition);
  if (refusal) return 'an unreadable definition';
  for (let i = 0; i < tokens.length; i += 1) {
    if (isWord(tokens[i], ...TRANSACTION_END)) return tokens[i].value;
    if (isWord(tokens[i], 'BEGIN') && isWord(tokens[i + 1], ...TRAN, 'DISTRIBUTED')) return `BEGIN ${tokens[i + 1].value}`;
    if (isWord(tokens[i], 'SAVE') && isWord(tokens[i + 1], ...TRAN)) return `SAVE ${tokens[i + 1].value}`;
    if (isWord(tokens[i], 'EXEC', 'EXECUTE') && (isPunct(tokens[i + 1], '(') || (isVariable(tokens[i + 1]) && !isPunct(tokens[i + 2], '=')))) return 'dynamic SQL';
  }
  if (callNames(tokens).some((parts) => parts.length >= 3)) return 'a cross-database call';
  return undefined;
}
