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

function briefData(brief) {
  const data = { title: "Morning brief", notes: [], sections: [] };
  let section = null;
  let titled = false;
  for (const raw of brief.split(/\r\n?|\n/)) {
    const line = raw.trimEnd();
    if (!line) continue;
    const heading = /^== (.+?) ==$/.exec(line);
    if (heading) {
      section = { name: heading[1], lines: [] };
      data.sections.push(section);
    } else if (section) {
      section.lines.push(line);
    } else if (!titled && line.startsWith("Morning brief")) {
      data.title = line;
      titled = true;
    } else {
      data.notes.push(line.trim());
    }
  }
  return data;
}

function writeBriefOutput(out, page) {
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
    typeof out === "string" &&
    out !== "" &&
    Object.entries(args).every(
      ([key, value]) => ["--out", "--branding-option"].includes(key) && typeof value === "string" && (value !== "" || key === "--branding-option"),
    );
  if (!ok) {
    console.error("usage: build-brief-view.mjs --out <file> [--branding-option <value>]   (the morning brief on stdin)");
    return 2;
  }
  try {
    const template = applyPluginBranding(readFileSync(new URL("../templates/brief.html", import.meta.url), "utf8"), {
      brandingOption: args["--branding-option"] ?? null,
    });
    const page = buildView({ profile: "interactive", template, data: briefData(readFileSync(0, "utf8")) });
    writeBriefOutput(out, page);
    console.log(out);
    return 0;
  } catch (err) {
    console.error(err.message);
    return err instanceof ViewBuildError ? 1 : 2;
  }
}

process.exitCode = main(process.argv.slice(2));
