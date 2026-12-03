#!/usr/bin/env node
import { realpathSync } from "node:fs";
import { extname, join } from "node:path";
import { fileURLToPath } from "node:url";
import {
  basenameLower,
  buildEnvelope,
  checkGitGenerated,
  CliError,
  cmp,
  formatEnvelopeText,
  isGeneratedFile,
  isTestFilePath,
  lineNumberAt,
  makeCandidate,
  makeGap,
  parseCommonArgs,
  readRecordedEcosystems,
  readTextSafe,
  resolveGitRemoteInfo,
  resolveReadRoot,
  resolveRepoIdentity,
  walkRepoFiles,
} from "./stage1-lib.mjs";

import {
  extractConfigKeysOnly,
  extractFlagsFromFile,
  IMPLICIT_ENV_KEYS,
  isConfigManifestFile,
  isConfigSchemaFile,
  isExampleEnvFile,
  isFlagConfigFile,
  isNonCodeEnvReaderFile,
  isReferencedInNonCodeText,
  isSecretEnvFile,
} from "./disconnected-config.mjs";

export { extractConfigKeysOnly, extractFlagsFromFile };

const SCRIPT_REL = "skills/find/scripts/disconnected.mjs";
const DIMENSION = "disconnected";
const DEFAULT_MAX_FILES = 2000;

const EXT_TO_LANG = new Map([
  [".js", "javascript"],
  [".mjs", "javascript"],
  [".cjs", "javascript"],
  [".jsx", "javascript"],
  [".ts", "typescript"],
  [".mts", "typescript"],
  [".cts", "typescript"],
  [".tsx", "typescript"],
  [".py", "python"],
  [".go", "go"],
  [".rs", "rust"],
  [".sh", "shell"],
  [".bash", "shell"],
  [".rb", "ruby"],
  [".java", "java"],
  [".cs", "csharp"],
  [".php", "php"],
  [".sql", "sql"],
]);

const KNOWN_NON_CODE_EXTS = new Set([
  ".json",
  ".yaml",
  ".yml",
  ".toml",
  ".md",
  ".txt",
  ".lock",
  ".sum",
  ".env",
  ".example",
  ".sample",
  ".template",
  ".ini",
  ".cfg",
  ".conf",
  ".xml",
  ".html",
  ".htm",
  ".css",
  ".scss",
  ".less",
  ".svg",
  ".png",
  ".jpg",
  ".jpeg",
  ".gif",
  ".ico",
  ".woff",
  ".woff2",
  ".ttf",
  ".pdf",
  ".csv",
  ".tsv",
  ".gitignore",
  ".gitattributes",
  ".editorconfig",
  ".npmrc",
  ".nvmrc",
  ".dockerignore",
  ".jsonl",
  ".prisma",
  ".tf",
  ".tfvars",
]);

const ENTRY_POINT_BASENAMES = new Set([
  "index.js",
  "index.mjs",
  "index.cjs",
  "index.ts",
  "index.tsx",
  "main.js",
  "main.mjs",
  "main.ts",
  "main.py",
  "main.go",
  "main.rs",
  "lib.rs",
  "mod.rs",
  "__init__.py",
  "cli.js",
  "cli.mjs",
  "cli.ts",
]);

const IDENT_RE = /\b[A-Za-z_][A-Za-z0-9_]{2,}\b/g;

function usage() {
  return [
    "Usage: node disconnected.mjs [options]",
    "",
    "Read-only Stage 1 built-but-unwired capability scanner emitting candidate-handoff/v1.",
    "",
    "Options:",
    "  --repo <path>          Target repository path (default: .)",
    "  --json                 Emit candidate-handoff/v1 JSON on stdout",
    "  --unattended           Run strictly non-interactively (missing prerequisites become gaps)",
    `  --max-files <n>        Maximum files to scan (default: ${DEFAULT_MAX_FILES})`,
    "  --help, -h             Print this help",
  ].join("\n");
}

export function parseArgs(argv) {
  return parseCommonArgs(argv, { maxFiles: DEFAULT_MAX_FILES }, (flag, nextValue, opts) => {
    if (flag === "--max-files") {
      const raw = nextValue();
      const num = Number(raw);
      if (!/^[1-9]\d*$/.test(raw) || num > 50000) {
        throw new CliError(`--max-files ${JSON.stringify(raw)} must be an integer between 1 and 50000`);
      }
      opts.maxFiles = num;
      return true;
    }
    return false;
  });
}

function stripJsComments(src) {
  let out = "";
  let i = 0;
  let quote = null;
  while (i < src.length) {
    const ch = src[i];
    const next = src[i + 1];
    if (quote !== null) {
      out += ch;
      if (ch === "\\" && i + 1 < src.length) {
        out += next;
        i += 2;
        continue;
      }
      if (ch === quote) quote = null;
      i += 1;
      continue;
    }
    if (ch === "'" || ch === '"' || ch === "`") {
      quote = ch;
      out += ch;
      i += 1;
      continue;
    }
    if (ch === "/" && next === "/") {
      while (i < src.length && src[i] !== "\n") {
        out += " ";
        i += 1;
      }
      continue;
    }
    if (ch === "/" && next === "*") {
      out += "  ";
      i += 2;
      while (i < src.length) {
        if (src[i] === "*" && src[i + 1] === "/") {
          out += "  ";
          i += 2;
          break;
        }
        out += src[i] === "\n" ? "\n" : " ";
        i += 1;
      }
      continue;
    }
    out += ch;
    i += 1;
  }
  return out;
}

function stripPyComments(src) {
  let out = "";
  let i = 0;
  let quote = null;
  while (i < src.length) {
    const ch = src[i];
    if (quote !== null) {
      if (quote.length === 3) {
        if (src.slice(i, i + 3) === quote) {
          out += quote;
          i += 3;
          quote = null;
          continue;
        }
      } else {
        if (ch === "\\" && i + 1 < src.length) {
          out += ch + src[i + 1];
          i += 2;
          continue;
        }
        if (ch === quote) {
          out += ch;
          i += 1;
          quote = null;
          continue;
        }
      }
      out += ch;
      i += 1;
      continue;
    }
    if (ch === "'" || ch === '"') {
      if (src.slice(i, i + 3) === ch.repeat(3)) {
        quote = ch.repeat(3);
        out += quote;
        i += 3;
      } else {
        quote = ch;
        out += ch;
        i += 1;
      }
      continue;
    }
    if (ch === "#") {
      while (i < src.length && src[i] !== "\n") {
        out += " ";
        i += 1;
      }
      continue;
    }
    out += ch;
    i += 1;
  }
  return out;
}

function readPackageEntryPoints(root) {
  const entries = new Set();
  const raw = readTextSafe(join(root, "package.json"));
  if (!raw) return entries;
  let pkg;
  try {
    pkg = JSON.parse(raw);
  } catch {
    return entries;
  }
  const add = (val) => {
    if (typeof val === "string") {
      entries.add(val.replace(/^\.\//, ""));
    } else if (val && typeof val === "object") {
      for (const v of Object.values(val)) add(v);
    }
  };
  add(pkg.main);
  add(pkg.module);
  add(pkg.exports);
  add(pkg.bin);
  return entries;
}

export function extractJsSymbols(relPath, content) {
  const clean = stripJsComments(content);
  const exportsList = [];
  const unusedImports = [];

  const declRe = /\bexport\s+(?:default\s+)?(?:async\s+)?(?:function\*?|class|const|let|var|type|interface|enum)\s+([A-Za-z_$][A-Za-z0-9_$]*)/g;
  for (const m of clean.matchAll(declRe)) {
    const name = m[1];
    if (name.length >= 3) {
      exportsList.push({ name, line: lineNumberAt(clean, m.index) });
    }
  }

  const importRe = /^\s*import\s+([^;\n]+?)\s+from\s+["'][^"']+["']/gm;
  for (const m of clean.matchAll(importRe)) {
    const clause = m[1].trim().replace(/^type(?:of)?\s+/, "");
    const importLine = lineNumberAt(clean, m.index);
    const importEnd = m.index + m[0].length;
    const before = clean.slice(0, m.index);
    const after = clean.slice(importEnd);
    const restOfFile = `${before}\n${after}`;

    const names = [];
    const braceMatch = /\{([^}]+)\}/.exec(clause);
    if (braceMatch) {
      for (const spec of braceMatch[1].split(",")) {
        const cleaned = spec.replace(/\btype\s+/, "").trim();
        if (!cleaned) continue;
        const asParts = cleaned.split(/\s+as\s+/);
        const local = (asParts[1] ?? asParts[0]).trim();
        if (local && local !== "*" && (local.length >= 2 || local === "$")) names.push(local);
      }
    }
    const defaultPart = clause.replace(/\{[^}]*\}/, "").replace(/,/g, "").trim();
    if (defaultPart && !defaultPart.startsWith("*") && /^[A-Za-z_$][A-Za-z0-9_$]*$/.test(defaultPart)) {
      names.push(defaultPart);
    }

    for (const local of names) {
      const esc = local.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
      const usageRe = new RegExp(`(?<![A-Za-z0-9_$])${esc}(?![A-Za-z0-9_$])`);
      if (!usageRe.test(restOfFile)) {
        unusedImports.push({ name: local, line: importLine });
      }
    }
  }

  return { exportsList, unusedImports };
}

export function extractPySymbols(relPath, content) {
  const clean = stripPyComments(content);
  const exportsList = [];
  const unusedImports = [];
  const lines = clean.split(/\r?\n/);

  for (let i = 0; i < lines.length; i += 1) {
    const line = lines[i];
    const prev = i > 0 ? lines[i - 1].trim() : "";
    const fnMatch = /^(?:async\s+)?(?:def|class)\s+([A-Za-z][A-Za-z0-9_]{2,})\b/.exec(line);
    if (fnMatch) {
      const name = fnMatch[1];
      if (!name.startsWith("_") && name !== "main" && !prev.startsWith("@")) {
        exportsList.push({ name, line: i + 1 });
      }
    }
    if (!relPath.endsWith("__init__.py")) {
      const fromImport = /^from\s+[A-Za-z0-9_.]+\s+import\s+(.+)$/.exec(line);
      if (fromImport && !fromImport[1].includes("*")) {
        const rest = [...lines.slice(0, i), ...lines.slice(i + 1)].join("\n");
        for (const item of fromImport[1].replace(/[()]/g, "").split(",")) {
          const parts = item.trim().split(/\s+as\s+/);
          const local = (parts[1] ?? parts[0]).trim();
          if (!local || !/^[A-Za-z_][A-Za-z0-9_]*$/.test(local) || local.startsWith("_")) continue;
          if (!new RegExp(`\\b${local}\\b`).test(rest)) {
            unusedImports.push({ name: local, line: i + 1 });
          }
        }
      }
    }
  }

  return { exportsList, unusedImports };
}

export function extractGoSymbols(relPath, content) {
  const clean = stripJsComments(content);
  const exportsList = [];
  if (/^\s*package\s+main\b/m.test(clean)) return { exportsList, unusedImports: [] };
  const re = /^(?:func|type)\s+([A-Z][A-Za-z0-9_]{2,})\b/gm;
  for (const m of clean.matchAll(re)) {
    exportsList.push({ name: m[1], line: lineNumberAt(clean, m.index) });
  }
  return { exportsList, unusedImports: [] };
}

export function extractRustSymbols(relPath, content) {
  const clean = stripJsComments(content);
  const exportsList = [];
  const re = /^\s*pub\s+(?:async\s+)?(?:fn|struct|enum|trait)\s+([A-Za-z_][A-Za-z0-9_]{2,})\b/gm;
  for (const m of clean.matchAll(re)) {
    if (m[1] !== "main") {
      exportsList.push({ name: m[1], line: lineNumberAt(clean, m.index) });
    }
  }
  return { exportsList, unusedImports: [] };
}

export function extractStoreActivity(relPath, content) {
  const tableWrites = [];
  const tableReads = new Set();
  const keyWrites = [];
  const keyReads = new Set();

  for (const m of content.matchAll(/\bINSERT\s+(?:OR\s+\w+\s+)?INTO\s+[`"\[]?([A-Za-z_][A-Za-z0-9_.]*)[`"\]]?/gi)) {
    const tbl = m[1].toLowerCase();
    tableWrites.push({ name: tbl, line: lineNumberAt(content, m.index) });
  }
  for (const m of content.matchAll(/\bUPDATE\s+[`"\[]?([A-Za-z_][A-Za-z0-9_.]*)[`"\]]?\s+SET\b/gi)) {
    const tbl = m[1].toLowerCase();
    tableWrites.push({ name: tbl, line: lineNumberAt(content, m.index) });
  }

  for (const m of content.matchAll(/\b(?:FROM|JOIN)\s+[`"\[]?([A-Za-z_][A-Za-z0-9_.]*)[`"\]]?/gi)) {
    tableReads.add(m[1].toLowerCase());
  }

  for (const m of content.matchAll(/\.(?:setItem|hset|publish)\(\s*["']([A-Za-z0-9_.:/-]{3,})["']/g)) {
    keyWrites.push({ name: m[1], line: lineNumberAt(content, m.index) });
  }
  for (const m of content.matchAll(/\.(?:getItem|hget|subscribe|consume)\(\s*["']([A-Za-z0-9_.:/-]{3,})["']/g)) {
    keyReads.add(m[1]);
  }
  for (const m of content.matchAll(/\b(?:cache|store|kv|redis)\.(?:set|put)\(\s*["']([A-Za-z0-9_.:/-]{3,})["']/gi)) {
    keyWrites.push({ name: m[1], line: lineNumberAt(content, m.index) });
  }
  for (const m of content.matchAll(/\b(?:cache|store|kv|redis)\.get\(\s*["']([A-Za-z0-9_.:/-]{3,})["']/gi)) {
    keyReads.add(m[1]);
  }

  return { tableWrites, tableReads, keyWrites, keyReads };
}

export function runDisconnected(opts) {
  const startedMs = Date.now();
  const root = resolveReadRoot(opts.repo);
  const remoteInfo = resolveGitRemoteInfo(root);
  const repoId = resolveRepoIdentity(root, remoteInfo);

  const candidates = [];
  const gaps = [];

  const { files, truncated } = walkRepoFiles(root, { maxFiles: opts.maxFiles });
  if (truncated) {
    gaps.push(
      makeGap(
        "file-limit-reached",
        "source tree",
        `stopped after ${opts.maxFiles} files; pass --max-files to widen coverage`,
      ),
    );
  }

  const recordedEcosystems = readRecordedEcosystems(root);
  const gitExcluded = remoteInfo.isGitRepo ? checkGitGenerated(root, files.map((f) => f.rel)) : new Set();
  const pkgEntryPoints = readPackageEntryPoints(root);

  const codeFiles = [];
  const unknownCodeFiles = [];
  const flagFiles = [];
  const configFiles = [];
  const nonCodeReaderTexts = [];

  const allFilesAreTestPaths =
    files.length > 0 && files.every((f) => isTestFilePath(f.rel) || !EXT_TO_LANG.has(extname(f.name).toLowerCase()));

  for (const f of files) {
    if (gitExcluded.has(f.rel)) continue;
    const base = basenameLower(f.rel);
    const ext = extname(base);

    if (isSecretEnvFile(f.rel)) {
      configFiles.push(f);
      continue;
    }

    if (isExampleEnvFile(f.rel)) {
      flagFiles.push(f);
      configFiles.push(f);
      continue;
    }

    if (isFlagConfigFile(f.rel)) flagFiles.push(f);
    if (isConfigSchemaFile(f.rel) || isConfigManifestFile(f.rel)) configFiles.push(f);
    if (isNonCodeEnvReaderFile(f.rel)) {
      const readerText = readTextSafe(f.full);
      if (readerText !== null) nonCodeReaderTexts.push({ rel: f.rel, text: readerText });
    }

    const lang = EXT_TO_LANG.get(ext);
    if (lang) {
      const text = readTextSafe(f.full);
      if (text === null || isGeneratedFile(text, f.rel)) continue;
      codeFiles.push({
        ...f,
        lang,
        text,
        isTest: allFilesAreTestPaths ? false : isTestFilePath(f.rel),
      });
    } else if (ext && !KNOWN_NON_CODE_EXTS.has(ext) && !isFlagConfigFile(f.rel) && !isConfigManifestFile(f.rel)) {
      unknownCodeFiles.push(f.rel);
    }
  }

  if (codeFiles.length === 0 && flagFiles.length === 0 && configFiles.length === 0) {
    gaps.push(
      makeGap(
        "language-unresolved",
        "source tree",
        unknownCodeFiles.length > 0
          ? `no recognized source, flag, or config files found (unrecognized: ${unknownCodeFiles.slice(0, 5).join(", ")})`
          : "no source, flag, or config files found in target repository",
      ),
    );
    return buildEnvelope({
      script: SCRIPT_REL,
      repo: repoId,
      startedMs,
      candidates: [],
      gaps,
      ranAnyCheck: false,
    });
  }

  if (unknownCodeFiles.length > 0) {
    gaps.push(
      makeGap(
        "language-unresolved",
        "source tree",
        `skipped defined-but-unreferenced probe for ${unknownCodeFiles.length} file(s) with unrecognized extensions (${unknownCodeFiles.slice(0, 5).join(", ")})`,
      ),
    );
  }

  const prodTokenFiles = new Map();
  const testTokenFiles = new Map();
  const allCodeTexts = [];

  for (const cf of codeFiles) {
    allCodeTexts.push(cf);
    const targetMap = cf.isTest ? testTokenFiles : prodTokenFiles;
    const seenInFile = new Set();
    for (const m of cf.text.matchAll(IDENT_RE)) {
      const tok = m[0];
      if (seenInFile.has(tok)) continue;
      seenInFile.add(tok);
      let set = targetMap.get(tok);
      if (!set) {
        set = new Set();
        targetMap.set(tok, set);
      }
      set.add(cf.rel);
    }
  }

  const languagesDetected = [...new Set(codeFiles.map((f) => f.lang))].sort(cmp);
  for (const cf of codeFiles) {
    if (cf.isTest) continue;
    let extracted = { exportsList: [], unusedImports: [] };
    if (cf.lang === "javascript" || cf.lang === "typescript") {
      extracted = extractJsSymbols(cf.rel, cf.text);
    } else if (cf.lang === "python") {
      extracted = extractPySymbols(cf.rel, cf.text);
    } else if (cf.lang === "go") {
      extracted = extractGoSymbols(cf.rel, cf.text);
    } else if (cf.lang === "rust") {
      extracted = extractRustSymbols(cf.rel, cf.text);
    }

    for (const imp of extracted.unusedImports) {
      candidates.push(
        makeCandidate({
          id: `${DIMENSION}:unused-import:${cf.rel}:${imp.name}`,
          dimension: DIMENSION,
          summary: `${imp.name} is imported in ${cf.rel} but never referenced`,
          locations: [{ path: cf.rel, line: imp.line }],
          evidence: `\`${imp.name}\` (${cf.rel}:${imp.line}): imported, never called or referenced in ${cf.rel} - rung 3`,
          rung: 3,
          confidence: "medium-low",
          metrics: {
            kind: "unused-import",
            symbol: imp.name,
            language: cf.lang,
          },
          size_hint: "S",
          human_gated: false,
        }),
      );
    }

    const isEntryPoint = ENTRY_POINT_BASENAMES.has(basenameLower(cf.rel)) || pkgEntryPoints.has(cf.rel);
    if (isEntryPoint) continue;

    for (const exp of extracted.exportsList) {
      const prodRefs = new Set(prodTokenFiles.get(exp.name) ?? []);
      prodRefs.delete(cf.rel);
      const testRefs = testTokenFiles.get(exp.name) ?? new Set();
      if (prodRefs.size === 0) {
        const onlyTests = testRefs.size > 0;
        candidates.push(
          makeCandidate({
            id: `${DIMENSION}:unreferenced-export:${cf.rel}:${exp.name}`,
            dimension: DIMENSION,
            summary: onlyTests
              ? `${exp.name} exported from ${cf.rel} is only referenced by tests`
              : `${exp.name} exported from ${cf.rel} has no external references`,
            locations: [{ path: cf.rel, line: exp.line }],
            evidence: onlyTests
              ? `\`${exp.name}\` (${cf.rel}:${exp.line}): exported, 0 non-test callers across ${codeFiles.length} scanned files (${testRefs.size} test file(s) reference it) - rung 3`
              : `\`${exp.name}\` (${cf.rel}:${exp.line}): exported, never imported or referenced outside ${cf.rel} across ${codeFiles.length} scanned files - rung 3`,
            rung: 3,
            confidence: "medium-low",
            metrics: {
              kind: "unreferenced-export",
              symbol: exp.name,
              language: cf.lang,
              non_test_refs: 0,
              test_refs: testRefs.size,
              languages_detected: languagesDetected,
              recorded_ecosystems: recordedEcosystems.map((e) => e.ecosystem),
            },
            size_hint: "S",
            human_gated: false,
          }),
        );
      }
    }
  }

  const tableWritesByName = new Map();
  const allTableReads = new Set();
  const keyWritesByName = new Map();
  const allKeyReads = new Set();

  for (const cf of codeFiles) {
    const act = extractStoreActivity(cf.rel, cf.text);
    for (const r of act.tableReads) allTableReads.add(r);
    for (const r of act.keyReads) allKeyReads.add(r);
    if (cf.isTest) continue;
    for (const w of act.tableWrites) {
      if (!tableWritesByName.has(w.name)) tableWritesByName.set(w.name, []);
      tableWritesByName.get(w.name).push({ path: cf.rel, line: w.line });
    }
    for (const w of act.keyWrites) {
      if (!keyWritesByName.has(w.name)) keyWritesByName.set(w.name, []);
      keyWritesByName.get(w.name).push({ path: cf.rel, line: w.line });
    }
  }

  for (const [table, locs] of [...tableWritesByName.entries()].sort((a, b) => cmp(a[0], b[0]))) {
    if (allTableReads.has(table)) continue;
    const first = locs[0];
    candidates.push(
      makeCandidate({
        id: `${DIMENSION}:unread-table:${table}`,
        dimension: DIMENSION,
        summary: `table ${table} is written in ${first.path} but never queried`,
        locations: locs.slice(0, 5),
        evidence: `\`${table}\` table written at ${first.path}:${first.line} (${locs.length} write site(s)), 0 SELECT/FROM/JOIN reads across ${codeFiles.length} scanned files - rung 3`,
        rung: 3,
        confidence: "medium-low",
        metrics: { kind: "written-unread-table", store: table, write_sites: locs.length, read_sites: 0 },
        size_hint: "M",
        human_gated: false,
      }),
    );
  }

  for (const [storeKey, locs] of [...keyWritesByName.entries()].sort((a, b) => cmp(a[0], b[0]))) {
    if (allKeyReads.has(storeKey)) continue;
    const first = locs[0];
    candidates.push(
      makeCandidate({
        id: `${DIMENSION}:unread-store-key:${storeKey}`,
        dimension: DIMENSION,
        summary: `store key ${storeKey} is written in ${first.path} but never read`,
        locations: locs.slice(0, 5),
        evidence: `\`${storeKey}\` store key written at ${first.path}:${first.line}, 0 matching reads/consumers across ${codeFiles.length} scanned files - rung 3`,
        rung: 3,
        confidence: "medium-low",
        metrics: { kind: "written-unread-key", store: storeKey, write_sites: locs.length, read_sites: 0 },
        size_hint: "S",
        human_gated: false,
      }),
    );
  }

  const reportedFlagNames = new Set();
  for (const ff of flagFiles) {
    const content = readTextSafe(ff.full);
    if (content === null) continue;
    const flags = extractFlagsFromFile(ff.rel, content);
    for (const fl of flags) {
      if (reportedFlagNames.has(fl.name)) continue;

      const codeRefs = [];
      const refRe = new RegExp(`\\b${fl.name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}\\b`);
      for (const cf of allCodeTexts) {
        if (cf.isTest || cf.rel === fl.path) continue;
        const m = refRe.exec(cf.text);
        if (m) codeRefs.push({ path: cf.rel, line: lineNumberAt(cf.text, m.index) });
      }

      if (fl.state === "off") {
        reportedFlagNames.add(fl.name);
        const locs = [{ path: fl.path, line: fl.line }, ...codeRefs.slice(0, 3)];
        candidates.push(
          makeCandidate({
            id: `${DIMENSION}:dark-flag:${fl.name}`,
            dimension: DIMENSION,
            summary:
              codeRefs.length > 0
                ? `dark feature flag ${fl.name} is off (${fl.detailState}) and gates code in ${codeRefs[0].path}`
                : `dark feature flag ${fl.name} is off (${fl.detailState}) in ${fl.path}`,
            locations: locs,
            evidence: `\`${fl.name}\` flag (${fl.path}:${fl.line}): ${fl.detailState}, ${codeRefs.length} non-test code reference(s) - rung 3`,
            rung: 3,
            confidence: "medium-low",
            metrics: {
              kind: "dark-flag",
              flag: fl.name,
              state: fl.detailState,
              code_refs: codeRefs.length,
            },
            size_hint: "S",
            human_gated: false,
          }),
        );
      } else if (fl.state === "on" && !fl.isKillSwitch) {
        reportedFlagNames.add(fl.name);
        const locs = [{ path: fl.path, line: fl.line }, ...codeRefs.slice(0, 3)];
        candidates.push(
          makeCandidate({
            id: `${DIMENSION}:stale-on-flag:${fl.name}`,
            dimension: DIMENSION,
            summary: `stale feature flag ${fl.name} is permanently on (${fl.detailState}) and can be retired`,
            locations: locs,
            evidence: `\`${fl.name}\` flag (${fl.path}:${fl.line}): permanently on (${fl.detailState}), not marked as an ops kill-switch, ${codeRefs.length} non-test code reference(s) - rung 3`,
            rung: 3,
            confidence: "medium-low",
            metrics: {
              kind: "stale-on-flag",
              flag: fl.name,
              state: fl.detailState,
              code_refs: codeRefs.length,
              ops_kill_switch: false,
            },
            size_hint: "S",
            human_gated: false,
          }),
        );
      }
    }
  }

  const seenConfigKeys = new Set();
  for (const cf of configFiles) {
    const content = readTextSafe(cf.full);
    if (content === null) continue;
    const keys = extractConfigKeysOnly(cf.rel, content);
    for (const entry of keys) {
      if (IMPLICIT_ENV_KEYS.has(entry.key)) continue;
      if (reportedFlagNames.has(entry.key)) continue;
      if (seenConfigKeys.has(entry.key)) continue;
      seenConfigKeys.add(entry.key);

      const prodRefs = prodTokenFiles.get(entry.key);
      if (prodRefs && prodRefs.size > 0) continue;

      let foundInProd = false;
      const keyRe = new RegExp(`\\b${entry.key.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}\\b`);
      for (const src of allCodeTexts) {
        if (src.isTest) continue;
        if (keyRe.test(src.text)) {
          foundInProd = true;
          break;
        }
      }
      if (!foundInProd) {
        for (const reader of nonCodeReaderTexts) {
          if (reader.rel === entry.path) continue;
          if (isReferencedInNonCodeText(entry.key, reader.text)) {
            foundInProd = true;
            break;
          }
        }
      }
      if (foundInProd) continue;

      const testRefCount = (testTokenFiles.get(entry.key) ?? new Set()).size;
      candidates.push(
        makeCandidate({
          id: `${DIMENSION}:dead-config-key:${entry.key}`,
          dimension: DIMENSION,
          summary: `config/env key ${entry.key} declared in ${entry.path} has zero code reads`,
          locations: [{ path: entry.path, line: entry.line }],
          evidence: `key \`${entry.key}\` declared in ${entry.path}:${entry.line} (${entry.sourceKind}) has 0 non-test reads across ${codeFiles.length} scanned files (values omitted) - rung 3`,
          rung: 3,
          confidence: "medium-low",
          metrics: {
            kind: "dead-config-key",
            key: entry.key,
            source_kind: entry.sourceKind,
            code_reads: 0,
            test_reads: testRefCount,
          },
          size_hint: "S",
          human_gated: false,
        }),
      );
    }
  }

  return buildEnvelope({
    script: SCRIPT_REL,
    repo: repoId,
    startedMs,
    candidates,
    gaps,
    ranAnyCheck: true,
  });
}

function main(argv) {
  let opts;
  try {
    opts = parseArgs(argv);
    if (opts.help) {
      process.stdout.write(`${usage()}\n`);
      return 0;
    }
    const envelope = runDisconnected(opts);
    process.stdout.write(opts.json ? `${JSON.stringify(envelope, null, 2)}\n` : formatEnvelopeText(envelope));
    return 0;
  } catch (err) {
    if (err instanceof CliError) {
      process.stderr.write(`error: ${err.message}\n`);
      return 2;
    }
    throw err;
  }
}

const isEntry = (() => {
  if (!process.argv[1]) return false;
  try {
    return realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url));
  } catch {
    return false;
  }
})();

if (isEntry) {
  process.exitCode = main(process.argv.slice(2));
}
