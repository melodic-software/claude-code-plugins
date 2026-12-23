import { emptyResult } from "./context.mjs";

const DEFAULT_COMPONENT_PATHS = Object.freeze({
  agents: ["agents", "agents/"],
  commands: ["commands", "commands/"],
  hooks: ["hooks/hooks.json"],
  lspServers: [".lsp.json"],
  mcpServers: [".mcp.json"],
  skills: ["skills", "skills/"],
});

export const PLUGIN_DESCRIPTION_MAX = 500;

const DEPTH_DELTA = { "{": 1, "[": 1, "}": -1, "]": -1 };

function scanJsonStringEnd(text, start) {
  let i = start + 1;
  while (i < text.length && text[i] !== '"') {
    i += text[i] === "\\" ? 2 : 1;
  }
  return i;
}

function recordTopLevelKey(text, start, end, line, lines) {
  const colon = /\s*:/y;
  colon.lastIndex = end + 1;
  if (!colon.test(text)) return;
  const key = JSON.parse(text.slice(start, end + 1));
  if (!lines.has(key)) lines.set(key, line);
}

export function topLevelKeyLines(text) {
  const lines = new Map();
  let depth = 0;
  let line = 1;
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (ch === "\n") line++;
    else if (ch in DEPTH_DELTA) depth += DEPTH_DELTA[ch];
    else if (ch === '"') {
      const end = scanJsonStringEnd(text, i);
      if (depth === 1) recordTopLevelKey(text, i, end, line, lines);
      i = end;
    }
  }
  return lines;
}

function checkManifestDefaultPaths(filePath, manifest, fail) {
  for (const [field, defaults] of Object.entries(DEFAULT_COMPONENT_PATHS)) {
    for (const value of [manifest[field] ?? []].flat()) {
      if (typeof value !== "string") continue;
      const normalized = value.replace(/\\/g, "/").replace(/^\.\//, "");
      if (defaults.includes(normalized)) {
        fail(filePath, `${field} must not name its auto-discovered default path (${value})`);
      }
    }
  }
}

const CANONICAL_GIT_SUBDIR_URL = "https://github.com/melodic-software/claude-code-plugins.git";
const ALLOWED_OBJECT_SOURCES = new Set(["git-subdir", "archive"]);
const LOWERCASE_40_HEX_RE = /^[0-9a-f]{40}$/;
const SEMVER_RE = /^\d+\.\d+\.\d+$/;

function checkCatalogArchivePins(ctx, fail) {
  for (const entry of ctx.catalogEntries ?? []) {
    if (!entry || typeof entry !== "object") continue;
    const source = entry.source;
    if (typeof source !== "object" || source === null || source.source !== "archive") continue;
    if (!/^[0-9a-fA-F]{64}$/.test(String(source.sha256 ?? ""))) {
      fail(
        ctx.marketplacePath,
        `archive entry "${entry.name ?? "(unnamed)"}" must pin its download with a 64-hex sha256`,
      );
    }
  }
}

function validateGitSubdirPin(entry, marketplacePath, fail) {
  const source = entry.source;
  const hasName = typeof entry.name === "string" && entry.name.length > 0;
  const label = hasName ? entry.name : "(unnamed)";
  const expectedPath = `plugins/${label}`;

  if (source.url !== CANONICAL_GIT_SUBDIR_URL) {
    fail(
      marketplacePath,
      `git-subdir entry "${label}" must set url to "${CANONICAL_GIT_SUBDIR_URL}"`,
    );
  }
  if (source.ref !== "dist") {
    fail(marketplacePath, `git-subdir entry "${label}" must pin ref to "dist"`);
  }
  if (!LOWERCASE_40_HEX_RE.test(String(source.sha ?? ""))) {
    fail(marketplacePath, `git-subdir entry "${label}" must pin a 40-hex lowercase sha`);
  }
  if (!hasName || source.path !== expectedPath) {
    fail(marketplacePath, `git-subdir entry "${label}" must set path to "${expectedPath}"`);
  }
  if (typeof entry.description !== "string" || entry.description.trim().length === 0) {
    fail(marketplacePath, `git-subdir entry "${label}" must project a non-empty description`);
  }
  if (typeof entry.version !== "string" || !SEMVER_RE.test(entry.version)) {
    fail(marketplacePath, `git-subdir entry "${label}" must project a valid semver version`);
  }
}

function validateCatalogObjectSource(entry, marketplacePath, fail) {
  const source = entry.source;
  const sourceKind = typeof source.source === "string" ? source.source : "";
  if (!ALLOWED_OBJECT_SOURCES.has(sourceKind)) {
    const label = typeof entry.name === "string" && entry.name.length > 0 ? entry.name : "(unnamed)";
    fail(
      marketplacePath,
      `catalog entry "${label}" uses unsupported object source "${sourceKind || "(missing)"}" (allowed: git-subdir, archive)`,
    );
    return;
  }
  if (sourceKind === "git-subdir") {
    validateGitSubdirPin(entry, marketplacePath, fail);
  }
}

export function checkCatalogGitSubdirPins(ctx, fail) {
  for (const entry of ctx.catalogEntries ?? []) {
    if (!entry || typeof entry !== "object") continue;
    if (typeof entry.source !== "object" || entry.source === null) continue;
    validateCatalogObjectSource(entry, ctx.marketplacePath, fail);
  }
}

export function checkManifestDefaultsAndCatalog(ctx) {
  const result = emptyResult();
  const fail = (filePath, message) => result.failures.push(ctx.formatPath(filePath, message));

  for (const filePath of ctx.pluginManifests) {
    checkManifestDefaultPaths(filePath, JSON.parse(ctx.read(filePath)), fail);
  }
  checkCatalogArchivePins(ctx, fail);
  checkCatalogGitSubdirPins(ctx, fail);

  return result;
}

export function checkManifestPlatformRules(ctx) {
  const result = emptyResult();
  const fail = (filePath, message) => result.failures.push(ctx.formatPath(filePath, message));

  for (const filePath of ctx.pluginManifests) {
    const text = ctx.read(filePath);
    const manifest = JSON.parse(text);
    for (const key of ["$schema", "defaultEnabled"]) {
      if (key in manifest) fail(filePath, `must not set ${key} (claude.ai marketplace sync strips it)`);
    }
    const length = [...(manifest.description ?? "")].length;
    if (length > PLUGIN_DESCRIPTION_MAX) {
      fail(filePath, `description is ${length} characters, over claude.ai's ${PLUGIN_DESCRIPTION_MAX}`);
    }
    if (ctx.pluginPathParts(filePath).length !== 3) continue;
    const keyLines = topLevelKeyLines(text);
    const versionLine = keyLines.get("version");
    const descriptionLine = keyLines.get("description");
    if (
      versionLine !== undefined &&
      descriptionLine !== undefined &&
      Math.abs(versionLine - descriptionLine) < 2
    ) {
      fail(
        filePath,
        `"version" (line ${versionLine}) and "description" (line ${descriptionLine}) touch; keep at least one other line between them, so a version bump and a description edit merge without a conflict`,
      );
    }
  }

  return result;
}
