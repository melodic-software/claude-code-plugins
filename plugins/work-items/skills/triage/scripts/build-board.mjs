#!/usr/bin/env node
import { existsSync as _existsSync } from "node:fs";
import { dirname as _dirname, join as _join } from "node:path";
import { fileURLToPath as _fileURLToPath, pathToFileURL as _pathToFileURL } from "node:url";

function _findPluginRoot(fromUrl) {
  let dir = _dirname(_fileURLToPath(fromUrl));
  while (!_existsSync(_join(dir, ".claude-plugin", "plugin.json"))) {
    const parent = _dirname(dir);
    if (parent === dir) throw new Error(`Could not locate plugin root from ${fromUrl}`);
    dir = parent;
  }
  return dir;
}
const _PLUGIN_ROOT = _findPluginRoot(import.meta.url);
const _pluginPath = (rel) => _join(_PLUGIN_ROOT, rel);
const _pluginUrl = (rel) => _pathToFileURL(_pluginPath(rel));
import { chmodSync, lstatSync, mkdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from "node:fs";
import { dirname } from "node:path";
const { applyPluginBranding } = await import(_pluginUrl("lib/apply-branding.mjs").href);
const { buildView, pruneViews, resolveViewDir, ViewBuildError } = await import(_pluginUrl("lib/view-builder.mjs").href);

const text = (value) => (["string", "number"].includes(typeof value) ? String(value) : "");
const number = (value) => (Number.isSafeInteger(value) && value > 0 ? String(value) : "?");

function boardData(input) {
  const items = Array.isArray(input?.items) ? input.items : [];
  const rows = items.map((item) => {
    const blockers = Array.isArray(item?.blockedBy) ? item.blockedBy.map((n) => `#${number(n)}`) : null;
    const blockerNames = blockers === null ? ["blockers not read"] : blockers.length ? blockers : ["unblocked"];
    const labels = (Array.isArray(item?.labels) ? item.labels : []).map(text).filter(Boolean);
    return {
      ref: `#${number(item?.number)}`,
      kind: text(item?.kind) || "issue",
      title: text(item?.title),
      state: text(item?.state) || "untriaged",
      blocker: blockers?.length ? `blocked by ${blockers.join(" ")}` : blockerNames[0],
      labels: labels.join(", "),
      blockers: blockerNames,
      labelList: labels.length ? labels : ["no label"],
    };
  });
  const view = ({ ref, kind, title, state, blocker, labels }) => ({ ref, kind, title, state, blocker, labels });
  const group = (names, rowsKey) => {
    const byName = new Map();
    for (const row of rows) {
      for (const name of names(row)) {
        if (!byName.has(name)) byName.set(name, []);
        byName.get(name).push(view(row));
      }
    }
    return [...byName]
      .sort((a, b) => b[1].length - a[1].length || a[0].localeCompare(b[0]))
      .map(([name, members]) => ({ name, count: members.length, [rowsKey]: members }));
  };
  return {
    title: text(input?.title) || "Triage board",
    repo: text(input?.repo),
    generated: text(input?.generated),
    total: rows.length,
    bystate: group((row) => [row.state], "srows"),
    byblocker: group((row) => row.blockers, "brows"),
    bylabel: group((row) => row.labelList, "lrows"),
    items: rows.map(({ ref, title }) => ({ ref, title })),
  };
}

function writeBoardOutput(out, page) {
  const outDir = dirname(out);
  mkdirSync(outDir, { recursive: true, mode: 0o700 });
  if (!lstatSync(outDir).isDirectory()) {
    throw new Error(`refused: ${outDir} is not a plain directory`);
  }
  let existing = null;
  try {
    existing = lstatSync(out);
  } catch (err) {
    if (err?.code !== "ENOENT") throw err;
  }
  if (existing && (existing.isSymbolicLink() || existing.isDirectory())) {
    throw new Error(`refused: ${out} is a symlink or directory`);
  }
  if (existing) {
    rmSync(out, { force: true });
  }
  writeFileSync(out, page, { flag: "wx", mode: 0o600 });
  const pluginData = typeof process.env.CLAUDE_PLUGIN_DATA === "string" ? process.env.CLAUDE_PLUGIN_DATA.trim() : "";
  if (pluginData) {
    const managedDir = resolveViewDir("work-items-views");
    let managedStat = null;
    try {
      managedStat = lstatSync(managedDir);
    } catch {
      managedStat = null;
    }
    if (managedStat?.isDirectory() && realpathSync(outDir) === realpathSync(managedDir)) {
      chmodSync(outDir, 0o700);
      pruneViews(outDir, { keepPaths: [out] });
    }
  }
}

function main(argv) {
  const args = {};
  for (let i = 0; i < argv.length; i += 2) {
    args[argv[i]] = argv[i + 1];
  }
  const out = args["--out"];
  const ok =
    argv.length % 2 === 0 &&
    Object.entries(args).every(
      ([key, value]) => ["--out", "--connect", "--branding-option"].includes(key) && typeof value === "string" && (value !== "" || key === "--branding-option"),
    );
  if (!out || !ok) {
    console.error("usage: build-board.mjs --out <file> [--connect <session-bridge origin>] [--branding-option <value>]   (JSON on stdin)");
    return 2;
  }
  try {
    const template = applyPluginBranding(readFileSync(new URL("../templates/board.html", import.meta.url), "utf8"), {
      brandingOption: args["--branding-option"] ?? null,
    });
    const data = boardData(JSON.parse(readFileSync(0, "utf8")));
    const page = buildView({ profile: "interactive", template, data, connect: args["--connect"] ?? null });
    writeBoardOutput(out, page);
    console.log(out);
    return 0;
  } catch (err) {
    console.error(err.message);
    return err instanceof ViewBuildError || err instanceof SyntaxError ? 1 : 2;
  }
}

process.exitCode = main(process.argv.slice(2));
