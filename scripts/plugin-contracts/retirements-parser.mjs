import { escapeRegExp } from "./context.mjs";

export const RETIREMENTS_FILE = "retirements.yaml";
export const RETIREMENTS_HELPER = "check-retirements.sh";

export const RETIREMENT_KEYS = Object.freeze([
  "id",
  "retired",
  "plugin_version",
  "scope",
  "kind",
  "path",
  "match",
  "heading",
  "content_match",
  "action",
  "successor",
  "note",
  "status",
]);

export const RETIREMENT_REQUIRED_KEYS = Object.freeze([
  "id",
  "retired",
  "plugin_version",
  "kind",
  "path",
  "action",
  "note",
]);

export const RETIREMENT_ENUMS = Object.freeze({
  scope: ["repo", "plugin-data", "machine-ledger"],
  kind: ["file", "dir", "line", "block"],
  action: ["delete", "remove-line", "migrate"],
  status: ["active", "report-only"],
});

export const RETIREMENT_PLUGIN_DATA_ALLOWLIST = Object.freeze([
  "verdicts",
  "attempts",
  "runs",
  "marks",
  "hook-failure-audit",
  "hook-telemetry-sink.sh",
]);

export const RETIREMENT_MACHINE_LEDGER_ALLOWLIST = Object.freeze([
  "~/.work/running-retros",
  "~/claude-fleet/.work/running-retros",
  "D:\\.work",
]);

export const RETIREMENT_MUTABLE_KEYS = Object.freeze(["status", "note", "successor"]);

const SEMVER =
  /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-((?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*)(?:\.(?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*))*))?(?:\+([0-9a-zA-Z-]+(?:\.[0-9a-zA-Z-]+)*))?$/;

function unquoteRetirementValue(value, key, lineNo) {
  for (const [quote, name] of [
    ['"', "double"],
    ["'", "single"],
  ]) {
    if (!value.startsWith(quote)) continue;
    if (value.length < 2 || !value.endsWith(quote)) {
      return {
        error: `line ${lineNo}: unterminated or malformed ${name}-quoted value for "${key}"`,
      };
    }
    return { value: value.slice(1, -1) };
  }
  return { value };
}

function parseRetirementKeyValue(raw, lineNo) {
  if (/^\s/.test(raw)) {
    return {
      error: `line ${lineNo}: indented lines are not allowed (flat key: value records only)`,
    };
  }
  if (/^-\s/.test(raw) || raw === "-") {
    return { error: `line ${lineNo}: lists are not allowed (flat key: value records only)` };
  }
  const match = raw.match(/^([A-Za-z_][A-Za-z0-9_]*):(?:\s+(.*))?$/);
  if (!match) return { error: `line ${lineNo}: not a "key: value" line` };
  const key = match[1];
  const trimmed = (match[2] ?? "").trim();
  if (trimmed === "") return { error: `line ${lineNo}: empty value for "${key}"` };
  const parsed = unquoteRetirementValue(trimmed, key, lineNo);
  return parsed.error ? parsed : { key, value: parsed.value };
}

export function parseRetirementsManifest(text) {
  const records = [];
  const errors = [];
  let current = null;
  const flush = () => {
    if (current && Object.keys(current.fields).length > 0) records.push(current);
    current = null;
  };
  text.split(/\r?\n/).forEach((raw, index) => {
    const lineNo = index + 1;
    if (raw === "---") {
      flush();
      return;
    }
    if (/^\s*$/.test(raw) || /^\s*#/.test(raw)) return;
    current ??= { line: lineNo, fields: {} };
    const parsed = parseRetirementKeyValue(raw, lineNo);
    if (parsed.error) {
      errors.push(parsed.error);
      return;
    }
    if (Object.hasOwn(current.fields, parsed.key)) {
      errors.push(
        `line ${lineNo}: duplicate key "${parsed.key}" in the record starting at line ${current.line}`,
      );
      return;
    }
    current.fields[parsed.key] = parsed.value;
  });
  flush();
  return { records, errors };
}

function scanEreBracket(pattern, open) {
  let j = open + 1;
  if (pattern[j] === "^") j += 1;
  if (pattern[j] === "]") j += 1;
  while (j < pattern.length && pattern[j] !== "]") {
    if (pattern[j] === "[" && /[:.=]/.test(pattern[j + 1] ?? "")) {
      const close = pattern.indexOf(`${pattern[j + 1]}]`, j + 2);
      if (close === -1) return -1;
      j = close + 2;
      continue;
    }
    j += 1;
  }
  return j >= pattern.length ? -1 : j;
}

export function ereProblem(pattern) {
  if (pattern.length === 0) return "empty pattern";
  let depth = 0;
  for (let i = 0; i < pattern.length; i += 1) {
    const ch = pattern[i];
    if (ch === "\\") {
      i += 1;
      continue;
    }
    if (ch === "[") {
      const close = scanEreBracket(pattern, i);
      if (close === -1) return "unterminated bracket expression";
      i = close;
      continue;
    }
    if (ch === "(") depth += 1;
    else if (ch === ")" && --depth < 0) return "unbalanced parentheses";
  }
  return depth === 0 ? null : "unbalanced parentheses";
}

export function isRealDate(value) {
  const match = value.match(/^(\d{4})-(\d{2})-(\d{2})$/);
  if (!match) return false;
  const [, y, m, d] = match.map(Number);
  const date = new Date(Date.UTC(y, m - 1, d));
  return date.getUTCFullYear() === y && date.getUTCMonth() === m - 1 && date.getUTCDate() === d;
}

export function badRepoRelativePath(value) {
  return (
    value.length === 0 ||
    value.startsWith("/") ||
    /^[A-Za-z]:/.test(value) ||
    value.startsWith("~") ||
    value.includes("\\") ||
    value.includes("\t") ||
    value.split("/").includes("..") ||
    value === "." ||
    value === "./" ||
    value === "./." ||
    value.endsWith("/.") ||
    value.endsWith("/./") ||
    value.includes("//")
  );
}

function validateRetirementKeysAndEnums(fields, recordFail) {
  for (const key of Object.keys(fields)) {
    if (!RETIREMENT_KEYS.includes(key)) recordFail(`unknown key "${key}"`);
  }
  for (const key of RETIREMENT_REQUIRED_KEYS) {
    if (!Object.hasOwn(fields, key)) recordFail(`missing required key "${key}"`);
  }
  for (const [key, allowed] of Object.entries(RETIREMENT_ENUMS)) {
    if (Object.hasOwn(fields, key) && !allowed.includes(fields[key])) {
      recordFail(`"${key}" must be one of ${allowed.join(", ")} (got "${fields[key]}")`);
    }
  }
}

function validateRetirementIdentity({ fields, plugin, idPattern, seen, ids, recordFail }) {
  if (fields.id !== undefined) {
    if (!idPattern.test(fields.id)) recordFail(`"id" must match ^${plugin}-r\\d{3,}$`);
    else if (seen.has(fields.id)) recordFail(`duplicate id "${fields.id}"`);
    else {
      seen.add(fields.id);
      ids.push(fields.id);
    }
  }
  if (fields.retired !== undefined && !isRealDate(fields.retired)) {
    recordFail(`"retired" must be a real YYYY-MM-DD date (got "${fields.retired}")`);
  }
  if (fields.plugin_version !== undefined && !SEMVER.test(fields.plugin_version)) {
    recordFail(`"plugin_version" must be semver (got "${fields.plugin_version}")`);
  }
}

function validatePluginDataScopePath(fields, recordFail) {
  if (fields.kind !== undefined && fields.kind !== "file" && fields.kind !== "dir") {
    recordFail(`"kind" must be file or dir for scope plugin-data (got "${fields.kind}")`);
  }
  if (badRepoRelativePath(fields.path) || !RETIREMENT_PLUGIN_DATA_ALLOWLIST.includes(fields.path)) {
    recordFail(
      `"path" for scope plugin-data must be in the declared allowlist (${RETIREMENT_PLUGIN_DATA_ALLOWLIST.join(", ")}) (got "${fields.path}")`,
    );
  }
}

function validateMachineLedgerScopePath(fields, recordFail) {
  if (fields.kind !== undefined && fields.kind !== "dir") {
    recordFail(`"kind" must be dir for scope machine-ledger (got "${fields.kind}")`);
  }
  if (!RETIREMENT_MACHINE_LEDGER_ALLOWLIST.includes(fields.path)) {
    recordFail(
      `"path" for scope machine-ledger must be in the declared allowlist (${RETIREMENT_MACHINE_LEDGER_ALLOWLIST.join(", ")}) (got "${fields.path}")`,
    );
  }
}

function validateRetirementScopePath(fields, recordFail) {
  if (fields.path === undefined) return;
  const scope = fields.scope ?? "repo";
  if (scope === "repo" && badRepoRelativePath(fields.path)) {
    recordFail(
      `"path" must be repo-relative: no absolute paths, ".." segments, leading "~", backslashes, tabs, ".", "//", or a trailing "/." (got "${fields.path}")`,
    );
  } else if (scope === "plugin-data") {
    validatePluginDataScopePath(fields, recordFail);
  } else if (scope === "machine-ledger") {
    validateMachineLedgerScopePath(fields, recordFail);
  }
}

function validateRetirementHeadingAndEre(fields, recordFail) {
  if (fields.heading !== undefined) {
    if (fields.kind !== undefined && fields.kind !== "line") {
      recordFail(`"heading" is only allowed when kind is line`);
    }
    if (!/^#{1,6}[ \t]+\S/.test(fields.heading)) {
      recordFail(
        `"heading" must be an ATX heading (1-6 hashes, whitespace, title) (got "${fields.heading}")`,
      );
    }
  }
  for (const key of ["match", "content_match"]) {
    if (fields[key] === undefined) continue;
    const problem = ereProblem(fields[key]);
    if (problem) recordFail(`"${key}" is not a usable ERE: ${problem}`);
  }
}

function validateRetirementMatchFields(fields, recordFail) {
  const kind = fields.kind;
  const takesMatch = kind === "line" || kind === "block";
  if (takesMatch && fields.match === undefined) {
    recordFail(`"match" is required when kind is ${kind}`);
  }
  if (kind !== undefined && !takesMatch && fields.match !== undefined) {
    recordFail(`"match" is only allowed when kind is line or block`);
  }
  if (kind !== undefined && kind !== "file" && fields.content_match !== undefined) {
    recordFail(`"content_match" is only allowed when kind is file`);
  }
  validateRetirementHeadingAndEre(fields, recordFail);
}

function validateRetirementAction(fields, recordFail) {
  const { kind, action } = fields;
  const takesMatch = kind === "line" || kind === "block";
  if (action === "remove-line" && kind !== undefined && kind !== "line") {
    recordFail(`action remove-line requires kind line`);
  }
  if (action === "delete" && takesMatch) recordFail(`action delete requires kind file or dir`);
  if (kind === "block" && action !== undefined && action !== "migrate") {
    recordFail(`kind block takes only action migrate`);
  }
  if (action === "migrate" && fields.successor === undefined) {
    recordFail(`action migrate requires "successor"`);
  }
}

export function validateRetirementRecords({ manifestPath, plugin, records, fail }) {
  const ids = [];
  const seen = new Set();
  const idPattern = new RegExp(`^${escapeRegExp(plugin)}-r\\d{3,}$`);
  records.forEach((record, index) => {
    const { fields } = record;
    const label = `record ${fields.id ? `"${fields.id}"` : `#${index + 1} (line ${record.line})`}`;
    const recordFail = (message) => fail(manifestPath, `${label}: ${message}`);
    validateRetirementKeysAndEnums(fields, recordFail);
    validateRetirementIdentity({ fields, plugin, idPattern, seen, ids, recordFail });
    validateRetirementScopePath(fields, recordFail);
    validateRetirementMatchFields(fields, recordFail);
    validateRetirementAction(fields, recordFail);
  });
  return ids;
}
