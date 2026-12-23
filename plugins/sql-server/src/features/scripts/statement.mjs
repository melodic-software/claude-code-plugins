import { REMOTE_REFUSALS, tokenizeOrRefuse } from '../../kernel/policy/statement.mjs';
import { writesAcrossDatabases } from '../../kernel/policy/cross-database.mjs';
import { isName, isPunct, isVariable, isWord, namePart, readName, skipExpression, skipGroup } from '../../kernel/policy/tokens.mjs';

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
  if (text.startsWith('\ufeff')) return refuseScript('script-bom', { batch: 0 });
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
        if (c === "'" || c === '[' || c === '"') {
          mode = c === '[' ? ']' : c;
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
      if (!lineHasContent && !/\s/u.test(c)) lineHasContent = true;
    }

    const words = residue.trim();
    if (startedInCode && /^go(?![\p{L}\p{N}_@#$])/iu.test(words)) {
      if (/^go\s+[0-9]/iu.test(words)) return refuseScript('go-count', where);
      if (words.length > 2 || mode !== 'code') return refuseScript('go-line', where);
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

/** @typedef {import('../../kernel/policy/tokens.mjs').Token} Token */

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
const RAISERROR_OPTIONS = ['LOG', 'NOWAIT', 'SETERROR'];

/** @param {Token} t */
const tokenName = (t) => (t.kind === 'word' && NAMED_WORDS.includes(t.value) ? t.value : t.kind === 'word' || t.kind === 'ident' ? 'name' : t.kind);

/**
 * The first token, from `start` on, that D31's allow-list does not let follow a COMMIT or
 * ROLLBACK, or undefined when every statement is allowed.
 * @param {Token[]} tokens
 * @param {number} start
 * @returns {Token | undefined}
 */
function afterEndRefusal(tokens, start) {
  const widened = (t, ...words) => isWord(t, ...words.filter((word) => AFTER_END_WIDENINGS.includes(word)));
  let i = start;
  while (i < tokens.length) {
    const t = tokens[i];
    /** @type {{ next: number } | { bad: Token }} */
    let step;
    if (isPunct(t, ';') || widened(t, 'ELSE')) {
      step = { next: i + 1 };
    } else if (isWord(t, ...TRANSACTION_END)) {
      let j = i + 1;
      if (isWord(tokens[j], 'WORK')) j += 1;
      else if (isWord(tokens[j], ...TRAN)) {
        j += 1;
        const name = tokens[j];
        if (name?.kind === 'ident' || (name?.kind === 'word' && !NAMED_WORDS.includes(name.value))) j += 1;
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

/** The COMMIT, ROLLBACK, BEGIN TRAN, BEGIN DISTRIBUTED or SAVE TRAN that starts at i, or undefined. */
function transactionControlAt(tokens, i) {
  const [t, next] = [tokens[i], tokens[i + 1]];
  if (isWord(t, ...TRANSACTION_END)) return t.value;
  if (isWord(t, 'BEGIN') && isWord(next, ...TRAN, 'DISTRIBUTED')) return `BEGIN ${next.value}`;
  if (isWord(t, 'SAVE') && isWord(next, ...TRAN)) return `SAVE ${next.value}`;
  return undefined;
}

/** Index of what the EXEC or EXECUTE at i calls, past a return-code variable. */
const callTargetAt = (tokens, i) => (isVariable(tokens[i + 1]) && isPunct(tokens[i + 2], '=') ? i + 3 : i + 1);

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
  ['cross-database-write', (tokens) => (writesAcrossDatabases(tokens) ? true : undefined)],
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
      const start = bodyStart(tokens);
      return tokens.some((_, i) => i >= start && transactionControlAt(tokens, i) !== undefined) ? true : undefined;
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
      if (found !== undefined) return refuseScript(rule, { ...where, ...(Object.is(found, true) ? {} : { keyword: found }) });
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
    calls.push(readName(tokens, callTargetAt(tokens, i)));
  }
  return calls.filter((parts) => parts.length > 0 && parts.at(-1) !== '');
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
export const moduleTransactionControl = (definition) => inspectModule(definition).control;

/**
 * What the module check reads from one definition: the transaction control
 * moduleTransactionControl reports and, when there is none, the last part of each procedure name
 * it calls, upper-cased.
 * @param {string} definition
 * @returns {{ control: string | undefined, calls: string[] }}
 */
export function inspectModule(definition) {
  const holding = (control) => ({ control, calls: [] });
  if (typeof definition !== 'string' || definition.trim() === '') return holding('a definition this login cannot read');
  const { tokens, refusal } = tokenizeOrRefuse(definition);
  if (refusal) return holding('an unreadable definition');
  for (let i = 0; i < tokens.length; i += 1) {
    const control = transactionControlAt(tokens, i);
    if (control !== undefined) return holding(control);
    if (isWord(tokens[i], 'EXEC', 'EXECUTE')) {
      const target = callTargetAt(tokens, i);
      if (isPunct(tokens[target], '(') || isVariable(tokens[target])) return holding('dynamic SQL');
    }
  }
  const names = callNames(tokens);
  if (names.some((parts) => parts.length >= 3)) return holding('a cross-database call');
  return { control: undefined, calls: names.map((parts) => parts.at(-1)) };
}

/**
 * Closed set of atomic server-level DDL trigger events modeled for triggers whose SQL definition
 * cannot be read (encrypted or CLR). Any event outside this set, any event group, or an empty
 * event list fails closed.
 */
export const SERVER_TRIGGER_EVENTS = Object.freeze([
  'CREATE_DATABASE',
  'ALTER_DATABASE',
  'DROP_DATABASE',
  'CREATE_LOGIN',
  'ALTER_LOGIN',
  'DROP_LOGIN',
  'CREATE_SERVER_ROLE',
  'ALTER_SERVER_ROLE',
  'DROP_SERVER_ROLE',
  'ADD_SERVER_ROLE_MEMBER',
  'DROP_SERVER_ROLE_MEMBER',
  'CREATE_CREDENTIAL',
  'CREATE_SERVER_AUDIT',
  'ALTER_SERVER_AUDIT',
  'DROP_SERVER_AUDIT',
  'CREATE_SERVER_AUDIT_SPECIFICATION',
  'ALTER_SERVER_AUDIT_SPECIFICATION',
  'DROP_SERVER_AUDIT_SPECIFICATION',
  'CREATE_DATABASE_AUDIT_SPECIFICATION',
  'ALTER_DATABASE_AUDIT_SPECIFICATION',
  'DROP_DATABASE_AUDIT_SPECIFICATION',
  'CREATE_EVENT_SESSION',
  'ALTER_EVENT_SESSION',
  'DROP_EVENT_SESSION',
  'GRANT_SERVER',
  'REVOKE_SERVER',
  'DENY_SERVER',
  'GRANT_DATABASE',
  'REVOKE_DATABASE',
  'ADD_ROLE_MEMBER',
]);

const SERVER_TRIGGER_EVENT_SET = new Set(SERVER_TRIGGER_EVENTS);

const PERMISSION_TRIGGER_EVENTS = new Map([
  ['GRANT', ['GRANT_SERVER', 'GRANT_DATABASE']],
  ['REVOKE', ['REVOKE_SERVER', 'REVOKE_DATABASE']],
  ['DENY', ['DENY_SERVER', 'GRANT_DATABASE']],
]);

const PROC_TRIGGER_EVENTS = new Map([
  ['SP_ADDROLEMEMBER', ['ADD_ROLE_MEMBER']],
  ['SP_ADDSRVROLEMEMBER', ['ADD_SERVER_ROLE_MEMBER']],
  ['SP_DROPSRVROLEMEMBER', ['DROP_SERVER_ROLE_MEMBER']],
  ['SP_ADDLOGIN', ['CREATE_LOGIN']],
  ['SP_GRANTLOGIN', ['CREATE_LOGIN']],
  ['XP_GRANTLOGIN', ['CREATE_LOGIN']],
  ['SP_DENYLOGIN', ['CREATE_LOGIN']],
  ['SP_DEFAULTDB', ['ALTER_LOGIN']],
  ['SP_DEFAULTLANGUAGE', ['ALTER_LOGIN']],
  ['SP_PASSWORD', ['ALTER_LOGIN']],
  ['SP_CHANGE_USERS_LOGIN', ['ALTER_LOGIN']],
  ['SP_DROPLOGIN', ['DROP_LOGIN']],
  ['SP_REVOKELOGIN', ['DROP_LOGIN']],
  ['SP_RENAMEDB', ['ALTER_DATABASE']],
]);

function readDdlVerbs(tokens, i) {
  if (isWord(tokens[i], 'CREATE')) {
    if (isWord(tokens[i + 1], 'OR') && isWord(tokens[i + 2], 'ALTER')) return { verbs: ['CREATE', 'ALTER'], next: i + 3 };
    return { verbs: ['CREATE'], next: i + 1 };
  }
  if (isWord(tokens[i], 'ALTER')) return { verbs: ['ALTER'], next: i + 1 };
  if (isWord(tokens[i], 'DROP')) return { verbs: ['DROP'], next: i + 1 };
  return undefined;
}

function addVerbEvents(events, verbs, suffix) {
  for (const verb of verbs) {
    const event = `${verb}_${suffix}`;
    if (SERVER_TRIGGER_EVENT_SET.has(event)) events.add(event);
  }
}

function matchDdlAt(events, tokens, i) {
  const ddl = readDdlVerbs(tokens, i);
  if (ddl === undefined) return;
  const { verbs, next: j } = ddl;
  const t0 = tokens[j];
  const t1 = tokens[j + 1];
  const t2 = tokens[j + 2];
  if (isWord(t0, 'DATABASE') && isWord(t1, 'AUDIT') && isWord(t2, 'SPECIFICATION')) {
    addVerbEvents(events, verbs, 'DATABASE_AUDIT_SPECIFICATION');
    return;
  }
  if (isWord(t0, 'DATABASE') && isWord(t1, 'SCOPED') && isWord(t2, 'CREDENTIAL')) {
    addVerbEvents(events, verbs, 'CREDENTIAL');
    return;
  }
  if (isWord(t0, 'DATABASE', 'LOGIN', 'CREDENTIAL')) {
    addVerbEvents(events, verbs, t0.value);
    return;
  }
  if (isWord(t0, 'SERVER') && isWord(t1, 'ROLE')) {
    addVerbEvents(events, verbs, 'SERVER_ROLE');
    if (verbs.includes('ALTER')) {
      events.add('ADD_SERVER_ROLE_MEMBER');
      events.add('DROP_SERVER_ROLE_MEMBER');
    }
    return;
  }
  if (isWord(t0, 'SERVER') && isWord(t1, 'AUDIT')) {
    addVerbEvents(events, verbs, isWord(t2, 'SPECIFICATION') ? 'SERVER_AUDIT_SPECIFICATION' : 'SERVER_AUDIT');
    return;
  }
  if (isWord(t0, 'EVENT') && isWord(t1, 'SESSION')) {
    addVerbEvents(events, verbs, 'EVENT_SESSION');
    return;
  }
  if (verbs.includes('ALTER') && isWord(t0, 'ROLE')) {
    const nonAddRoleChange =
      isName(t1) &&
      ((isWord(t2, 'DROP') && isWord(tokens[j + 3], 'MEMBER')) ||
        (isWord(t2, 'WITH') && isWord(tokens[j + 3], 'NAME')));
    if (!nonAddRoleChange) events.add('ADD_ROLE_MEMBER');
  }
}

/**
 * Validates the sys.server_trigger_events rows collected for an unreadable server trigger.
 * @param {{ typeDesc?: string | null, eventGroupType?: unknown }[]} events
 * @returns {{ ok: true, events: string[] } | { ok: false, reason: string }}
 */
export function validateServerTriggerEvents(events) {
  if (!Array.isArray(events) || events.length === 0) return { ok: false, reason: 'no event rows' };
  const modeled = new Set();
  for (const entry of events) {
    if (entry === null || typeof entry !== 'object') return { ok: false, reason: 'invalid event row' };
    const { typeDesc, eventGroupType } = entry;
    if (eventGroupType !== null && eventGroupType !== undefined) {
      return { ok: false, reason: `event group ${eventGroupType}` };
    }
    if (typeof typeDesc !== 'string' || typeDesc.trim() === '') return { ok: false, reason: 'missing event type' };
    const name = typeDesc.trim().toUpperCase();
    if (!SERVER_TRIGGER_EVENT_SET.has(name)) return { ok: false, reason: `unmodeled event ${name}` };
    modeled.add(name);
  }
  return { ok: true, events: [...modeled].sort() };
}

/**
 * Returns the closed-set server trigger events that `text` could potentially fire, tokenized
 * non-strictly (ignoring comments and literals), or `{ unreadable: true }` if tokenization
 * fails so callers fail closed.
 * @param {string} text
 * @returns {{ unreadable: true } | { unreadable: false, events: Set<string> }}
 */
export function potentialServerTriggerEvents(text) {
  if (typeof text !== 'string') return { unreadable: true };
  const { tokens, refusal } = tokenizeOrRefuse(text, { strict: false });
  if (refusal || !Array.isArray(tokens)) return { unreadable: true };
  const events = new Set();
  for (let i = 0; i < tokens.length; i += 1) {
    const t = tokens[i];
    if (t.kind === 'word') {
      const perm = PERMISSION_TRIGGER_EVENTS.get(t.value);
      if (perm !== undefined) for (const event of perm) events.add(event);
    }
    if (isName(t)) {
      const proc = PROC_TRIGGER_EVENTS.get(namePart(t.value));
      if (proc !== undefined) for (const event of proc) events.add(event);
    }
    matchDdlAt(events, tokens, i);
  }
  return { unreadable: false, events };
}
