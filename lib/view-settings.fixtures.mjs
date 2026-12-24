import { execFile, execFileSync, spawnSync } from "node:child_process";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, posix } from "node:path";
import { fileURLToPath } from "node:url";

import { listAllBundleManifestFiles } from "../scripts/plugin-bundles/manifest-files.ts";
import { tempDir } from "./test-tmp.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const CLI = join(HERE, "view-settings.mjs");
const BATCH = 4;

export const TEAM = "docs/conventions/rendered-views.yaml";
export const PERSONAL = "docs/conventions/rendered-views.local.yaml";
export const skipWin32Symlinks = {
  skip: process.platform === "win32" && "symlinks need a privilege on Windows",
};

function writeInto(dir, path, text) {
  mkdirSync(dirname(join(dir, path)), { recursive: true });
  writeFileSync(join(dir, path), text);
}

export function repo(files = {}, ignore = []) {
  const dir = tempDir("view-settings-repo-");
  const git = (...args) =>
    execFileSync("git", ["-C", dir, ...args], {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "ignore"],
    });
  git("init", "-q", "-b", "main");
  if (ignore.length) writeFileSync(join(dir, ".gitignore"), `${ignore.join("\n")}\n`);
  for (const [path, [text, tracked]] of Object.entries(files)) {
    writeInto(dir, path, text);
    if (tracked) git("add", "-f", "--", path);
  }
  const commit = () =>
    git(
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@t",
      "-c",
      "commit.gpgsign=false",
      "commit",
      "-q",
      "--allow-empty",
      "-m",
      "x",
    );
  return { dir, git, commit };
}

export function userHome(files = {}) {
  const dir = tempDir("view-settings-home-");
  for (const [path, text] of Object.entries(files)) writeInto(dir, path, text);
  return dir;
}

export const EMPTY_HOME = userHome();

const cliOptions = (env) => ({
  encoding: "utf8",
  env: {
    ...process.env,
    HOME: EMPTY_HOME,
    USERPROFILE: EMPTY_HOME,
    CI: "",
    CLAUDE_PLUGIN_DATA: "",
    ...env,
  },
});

export const runCli = (args, env = {}) =>
  spawnSync(process.execPath, [CLI, ...args], cliOptions(env));

function launch({ cli = CLI, args }) {
  return new Promise((resolve) => {
    execFile(
      process.execPath,
      [cli, ...args],
      cliOptions({ CLAUDE_PROJECT_DIR: EMPTY_HOME }),
      (error, stdout, stderr) => {
        resolve({ status: error ? error.code : 0, stdout, stderr });
      },
    );
  });
}

export async function runCliBatch(launches) {
  const results = [];
  for (let i = 0; i < launches.length; i += BATCH) {
    results.push(...(await Promise.all(launches.slice(i, i + BATCH).map(launch))));
  }
  return results;
}

function collectLocalImportClosure(root, entryRel) {
  const seen = new Set();
  const queue = [entryRel];
  while (queue.length > 0) {
    const rel = queue.shift();
    if (seen.has(rel)) continue;
    seen.add(rel);
    const text = readFileSync(join(root, ...rel.split("/")), "utf8");
    const baseDir = posix.dirname(rel);
    for (const match of text.matchAll(/from\s+["'](\.[^"']+)["']/gu)) {
      const target = posix.normalize(posix.join(baseDir, match[1]));
      if (!seen.has(target)) queue.push(target);
    }
  }
  return seen;
}

export function settingsCopies() {
  const root = join(HERE, "..");
  const rows = listAllBundleManifestFiles(root).flatMap((rel) =>
    readFileSync(join(root, ...rel.split("/")), "utf8")
      .split(/\r?\n/)
      .map((line) => line.replace(/#.*/, "").trim().split(/\s+/))
      .filter((parts) => parts.length >= 2),
  );
  const needed = collectLocalImportClosure(root, "lib/view-settings.mjs");
  const entries = rows.filter(([src]) => src === "lib/view-settings.mjs").map(([, dest]) => dest);
  const carrierDirs = new Set(entries.map((copy) => dirname(copy)));
  const stageRoot = tempDir("view-settings-bundles-");
  for (const [src, dest] of rows) {
    if (!carrierDirs.has(dirname(dest)) || !needed.has(src)) continue;
    const outFile = join(stageRoot, dest);
    mkdirSync(dirname(outFile), { recursive: true });
    writeFileSync(outFile, readFileSync(join(root, src)));
  }
  return entries.map((copy) => ({ copy, cli: join(stageRoot, copy) }));
}
