#!/usr/bin/env node
import path from "node:path";

import { pluginUrl } from "./plugin-root.mjs";

const { directoryVisibility } = await import(pluginUrl("scripts/repo-visibility.mjs").href);
const { dataDirEnv, launch } = await import(pluginUrl("vendor/node-launcher/run.mjs").href);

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
