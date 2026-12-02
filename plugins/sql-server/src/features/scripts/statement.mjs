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
  'write-after-transaction-end': Object.freeze({
    reason: 'a statement that can change data or the session follows COMMIT or ROLLBACK in the same batch',
    basis: `${PARITY}: after the script's own COMMIT or ROLLBACK, later statements could run outside the server transaction (https://learn.microsoft.com/sql/t-sql/language-elements/begin-transaction-transact-sql#remarks)`,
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
    reason: 'only allow-listed read and check DBCC commands are allowed',
    basis: 'allow-list: CHECKIDENT, CHECKCONSTRAINTS, SHOW_STATISTICS, CHECKDB, CHECKTABLE, CHECKALLOC, CHECKCATALOG, USEROPTIONS, OPENTRAN, INPUTBUFFER, SQLPERF',
  }),
});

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
 * Reads a dotted name starting at a name token; an empty part sits only between two dots.
 * @param {Token[]} tokens
 * @param {number} start
 * @returns {string[]}
 */
function readName(tokens, start) {
  if (!isName(tokens[start])) return [];
  const parts = [tokens[start].value.toUpperCase()];
  let i = start + 1;
  while (isPunct(tokens[i], '.')) {
    if (isName(tokens[i + 1])) {
      parts.push(tokens[i + 1].value.toUpperCase());
      i += 2;
    } else if (isPunct(tokens[i + 1], '.')) {
      parts.push('');
      i += 1;
    } else {
      break;
    }
  }
  return parts;
}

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
const TRANSACTION_END = ['COMMIT', 'ROLLBACK'];
const TRAN = ['TRAN', 'TRANSACTION'];
const IMPLICIT_ON = ['IMPLICIT_TRANSACTIONS', 'ANSI_DEFAULTS'];
/** Words that can change data or the session; none may follow COMMIT or ROLLBACK in a batch. */
const WRITE_WORDS = [
  'ADD',
  'ALTER',
  'BACKUP',
  'BULK',
  'CHECKPOINT',
  'CLOSE',
  'CREATE',
  'DBCC',
  'DEALLOCATE',
  'DECLARE',
  'DELETE',
  'DENY',
  'DISABLE',
  'DROP',
  'ENABLE',
  'EXEC',
  'EXECUTE',
  'FROM',
  'GRANT',
  'INSERT',
  'INTO',
  'KILL',
  'MERGE',
  'OPEN',
  'RECONFIGURE',
  'RESTORE',
  'REVERT',
  'REVOKE',
  'SAVE',
  'SET',
  'SETUSER',
  'SHUTDOWN',
  'TRUNCATE',
  'UPDATE',
  'UPDATETEXT',
  'USE',
  'WRITETEXT',
];

/** @param {Token[]} tokens */
const firstStatement = (tokens) => {
  let i = 0;
  while (isPunct(tokens[i], ';')) i += 1;
  return i;
};

/**
 * Index where a module body starts: a batch that creates or alters a procedure, function or
 * trigger holds that one statement, and everything after its first AS is the body. A batch that
 * creates no module has no body.
 * @param {Token[]} tokens
 */
function bodyStart(tokens) {
  let i = firstStatement(tokens);
  if (isWord(tokens[i], 'CREATE') && isWord(tokens[i + 1], 'OR') && isWord(tokens[i + 2], 'ALTER')) i += 3;
  else if (isWord(tokens[i], 'CREATE', 'ALTER')) i += 1;
  else return tokens.length;
  if (!isWord(tokens[i], ...MODULE_KINDS)) return tokens.length;
  const as = tokens.findIndex((t, j) => j > i && isWord(t, 'AS'));
  return as === -1 ? tokens.length : as + 1;
}

/**
 * Per-batch rules in table order; each returns the matched keyword, true, or undefined.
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
    'write-after-transaction-end',
    (tokens) => {
      const end = bodyStart(tokens);
      let ended;
      for (let i = 0; i < end; i += 1) {
        if (isWord(tokens[i], ...TRANSACTION_END)) ended ??= tokens[i].value;
        else if (ended !== undefined && isWord(tokens[i], ...WRITE_WORDS)) return `${tokens[i].value} after ${ended}`;
      }
      return undefined;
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
  ['dbcc', (tokens) => (tokens.some((t, i) => isWord(t, 'DBCC') && !isWord(tokens[i + 1], ...DBCC_ALLOWED)) ? true : undefined)],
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
