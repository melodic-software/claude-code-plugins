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

export function checkManifestDefaultsAndCatalog(ctx) {
  const result = emptyResult();
  const fail = (filePath, message) => result.failures.push(ctx.formatPath(filePath, message));

  for (const filePath of ctx.pluginManifests) {
    checkManifestDefaultPaths(filePath, JSON.parse(ctx.read(filePath)), fail);
  }
  checkCatalogArchivePins(ctx, fail);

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
