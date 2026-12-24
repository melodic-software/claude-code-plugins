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

import path from "node:path";

const { directoryVisibility } = await import(_pluginUrl("scripts/repo-visibility.mjs").href);
const { dataDirEnv, launch } = await import(_pluginUrl("vendor/node-launcher/run.mjs").href);

const PRIVATE = new Set(["private", "internal", "local"]);
const COURSE_DIR_FLAGS = ["--course-dir", "--output-dir"];

/**
 * @param {string[]} argv
 * @returns {string[]}
 */
function courseDirs(argv) {
  const dirs = [];
  argv.forEach((arg, i) => {
    for (const flag of COURSE_DIR_FLAGS) {
      if (arg === flag && i + 1 < argv.length) dirs.push(argv[i + 1]);
      else if (arg.startsWith(`${flag}=`)) dirs.push(arg.slice(flag.length + 1));
    }
  });
  return dirs;
}

const argv = process.argv.slice(2);
for (const dir of courseDirs(argv)) {
  const target = path.resolve(dir);
  const { visibility, reason } = directoryVisibility(target);
  if (!PRIVATE.has(visibility)) {
    process.stderr.write(
      `Refusing to write course material to ${target}: it reads ${visibility} (${reason}). ` +
        "Course material is paid content kept for personal use, so it lands only where the visibility " +
        "check reads private, internal or local. Set the knowledge plugin's library_dir to a private " +
        "corpus checkout, or run from a private repository.\n",
    );
    process.exit(1);
  }
}

process.exit(
  launch({
    packageDir: import.meta.dirname,
    argv,
    usage: "Usage: node run.mjs [--data-dir <dir>] <relative-script.js> [args…]\n",
    childEnv: (inherited, parsed) =>
      parsed.dataDir
        ? {
            ...dataDirEnv(inherited, parsed),
            PLAYWRIGHT_BROWSERS_PATH:
              inherited.PLAYWRIGHT_BROWSERS_PATH || path.join(parsed.dataDir, "ms-playwright"),
          }
        : inherited,
  }),
);
