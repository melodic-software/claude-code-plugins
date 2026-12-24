#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { resolvePluginData, takeDataDirFlag } from "./run.mjs";

const vendorRoot = path.resolve(import.meta.dirname, "..");
const pluginRoot = fs.realpathSync(path.resolve(vendorRoot, ".."));
const entryUsage = "Usage: node setup-deps.mjs --data-dir <dir>\n";
const cliUsage = "Usage: node setup-deps.mjs --data-dir <dir> --package <extraction-package-dir>\n";

export function computeStamp(packageDir, vendorDir = vendorRoot) {
  const hash = createHash("sha256");
  const files = ["package.json"];
  if (fs.existsSync(vendorDir)) {
    const walk = (dir) => {
      for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
        const abs = path.join(dir, entry.name);
        if (entry.isDirectory()) walk(abs);
        else files.push(path.relative(packageDir, abs).split(path.sep).join("/"));
      }
    };
    walk(vendorDir);
  }
  for (const rel of files.sort()) {
    hash.update(rel);
    hash.update("\0");
    hash.update(fs.readFileSync(path.join(packageDir, rel)));
    hash.update("\0");
  }
  return hash.digest("hex");
}

export function readSetupConfig(packageDir) {
  const manifest = JSON.parse(fs.readFileSync(path.join(packageDir, "package.json"), "utf8"));
  const config = manifest.setupDeps;
  if (!config || typeof config.stamp !== "string" || typeof config.label !== "string") {
    throw new Error(`${packageDir}/package.json has no setupDeps { stamp, label }`);
  }
  const { sentinel } = config;
  if (
    sentinel !== undefined &&
    (typeof sentinel !== "string" ||
      sentinel === "" ||
      path.isAbsolute(sentinel) ||
      sentinel.split(/[\\/]/).includes(".."))
  ) {
    throw new Error(
      `${packageDir}/package.json setupDeps.sentinel must be a module path under node_modules`,
    );
  }
  return config;
}

// https://docs.npmjs.com/cli/v11/configuring-npm/package-json#files
const PACK_IGNORED = new Set([
  "node_modules",
  ".git",
  ".svn",
  ".hg",
  "CVS",
  ".DS_Store",
  ".gitignore",
  ".npmignore",
  ".npmrc",
  "npm-debug.log",
  "package-lock.json",
]);
const packIgnored = (name) =>
  PACK_IGNORED.has(name) ||
  name.startsWith("._") ||
  name.endsWith(".orig") ||
  /^\..*\.swp$/.test(name);

export function fileDependencies(packageDir) {
  const manifest = JSON.parse(fs.readFileSync(path.join(packageDir, "package.json"), "utf8"));
  return Object.entries(manifest.dependencies ?? {})
    .filter(([, spec]) => typeof spec === "string" && spec.startsWith("file:"))
    .map(([name, spec]) => ({
      name,
      source: path.resolve(packageDir, spec.slice("file:".length)),
    }));
}

function packedFiles(dir) {
  const files = [];
  const walk = (current) => {
    for (const entry of fs.readdirSync(current, { withFileTypes: true })) {
      if (packIgnored(entry.name)) continue;
      const abs = path.join(current, entry.name);
      if (entry.isDirectory()) walk(abs);
      else files.push(path.relative(dir, abs).split(path.sep).join("/"));
    }
  };
  walk(dir);
  return files.sort();
}

export function staleFileDependencies(packageDir, data) {
  return fileDependencies(packageDir)
    .filter(({ name, source }) => {
      const installed = path.join(data, "node_modules", ...name.split("/"));
      if (!fs.existsSync(installed) || !fs.existsSync(source)) return true;
      const want = packedFiles(source);
      const have = packedFiles(installed);
      return (
        want.length !== have.length ||
        want.some(
          (rel, i) =>
            rel !== have[i] ||
            !fs
              .readFileSync(path.join(source, rel))
              .equals(fs.readFileSync(path.join(installed, rel))),
        )
      );
    })
    .map(({ name }) => name);
}

function forgetInstalled(data, names) {
  for (const name of names) {
    fs.rmSync(path.join(data, "node_modules", ...name.split("/")), {
      recursive: true,
      force: true,
    });
  }
  for (const lockPath of [
    path.join(data, "package-lock.json"),
    path.join(data, "node_modules", ".package-lock.json"),
  ]) {
    if (!fs.existsSync(lockPath)) continue;
    const lock = JSON.parse(fs.readFileSync(lockPath, "utf8"));
    if (!lock.packages) continue;
    for (const name of names) delete lock.packages[`node_modules/${name}`];
    fs.writeFileSync(lockPath, `${JSON.stringify(lock, null, 2)}\n`);
  }
}

export function installPackageDeps({
  packageDir,
  dataDir,
  env = process.env,
  stdout = process.stdout,
  stderr = process.stderr,
  spawn = spawnSync,
  vendorDir = vendorRoot,
}) {
  const config = readSetupConfig(packageDir);
  const data = resolvePluginData(dataDir, env);
  if (!data) {
    stderr.write(
      'The knowledge plugin data directory is unknown. Pass --data-dir "${CLAUDE_PLUGIN_DATA}" from the skill; ' +
        "an inherited CLAUDE_PLUGIN_DATA that names another plugin is ignored.\n",
    );
    return 1;
  }

  fs.mkdirSync(data, { recursive: true });

  const browsersPath = env.PLAYWRIGHT_BROWSERS_PATH || path.join(data, "ms-playwright");
  const chromiumReady = () =>
    !config.chromium ||
    (fs.existsSync(browsersPath) &&
      fs
        .readdirSync(browsersPath)
        .some(
          (name) => name.startsWith("chromium-") || name.startsWith("chromium_headless_shell-"),
        ));

  const stamp = computeStamp(packageDir, vendorDir);
  const stampPath = path.join(data, config.stamp);
  const depsCurrent =
    fs.existsSync(path.join(data, "node_modules", ...(config.sentinel ?? "").split("/"))) &&
    fs.existsSync(stampPath) &&
    fs.readFileSync(stampPath, "utf8") === stamp &&
    staleFileDependencies(packageDir, data).length === 0;

  if (depsCurrent && chromiumReady()) {
    stdout.write(
      `${config.label} deps${config.chromium ? " and Chromium" : ""} already current.\n`,
    );
    return 0;
  }

  if (!depsCurrent) {
    forgetInstalled(data, staleFileDependencies(packageDir, data));
    const npmCommand = process.platform === "win32" ? "npm.cmd" : "npm";
    const result = spawn(
      `${npmCommand} install --omit=dev --install-links ${JSON.stringify(packageDir)}`,
      {
        cwd: data,
        stdio: "inherit",
        shell: true,
      },
    );
    if (result.status !== 0) {
      stderr.write("npm install failed; see output above.\n");
      return result.status ?? 1;
    }
    const stale = staleFileDependencies(packageDir, data);
    if (stale.length > 0) {
      stderr.write(
        `npm install left stale copies of ${stale.join(", ")} in ${path.join(data, "node_modules")}.\n`,
      );
      return 1;
    }
    fs.writeFileSync(stampPath, stamp);
    stdout.write(`${config.label} deps installed to ${path.join(data, "node_modules")}.\n`);
  }

  if (!chromiumReady()) {
    const npxCommand = process.platform === "win32" ? "npx.cmd" : "npx";
    const browser = spawn(`${npxCommand} playwright install chromium`, {
      cwd: data,
      stdio: "inherit",
      shell: true,
      env: { ...env, PLAYWRIGHT_BROWSERS_PATH: browsersPath },
    });
    if (browser.status !== 0) {
      stderr.write("playwright install chromium failed; see output above.\n");
      return browser.status ?? 1;
    }
    stdout.write(`Chromium provisioned into ${browsersPath}.\n`);
  }
  return 0;
}

export function runPackageSetup({ packageDir, argv, stderr = process.stderr }) {
  let dataDir;
  try {
    const taken = takeDataDirFlag(argv);
    if (taken.rest.length > 0) {
      throw new Error("setup-deps.mjs takes only `--data-dir <dir>`");
    }
    dataDir = taken.dataDir;
    resolvePluginData(dataDir, process.env);
  } catch (error) {
    stderr.write(`${error instanceof Error ? error.message : String(error)}\n${entryUsage}`);
    return 2;
  }
  return installPackageDeps({ packageDir, dataDir, stderr });
}

export function runCli(argv, stderr = process.stderr) {
  const flags = {};
  const args = [...argv];
  let packageDir;
  try {
    while (args.length > 0) {
      const flag = args.shift();
      if (flag !== "--data-dir" && flag !== "--package") {
        throw new Error(`unknown argument \`${flag}\``);
      }
      const value = args.shift();
      if (value === undefined) throw new Error(`\`${flag}\` requires a directory value`);
      flags[flag] = value;
    }
    if (!flags["--package"]) throw new Error("`--package` is required");
    packageDir = fs.realpathSync(path.resolve(flags["--package"]));
    const rel = path.relative(pluginRoot, packageDir);
    if (rel === "" || rel.startsWith("..") || path.isAbsolute(rel)) {
      throw new Error(
        `\`--package\` must name a directory inside the knowledge plugin: ${flags["--package"]}`,
      );
    }
    readSetupConfig(packageDir);
    resolvePluginData(flags["--data-dir"], process.env);
  } catch (error) {
    stderr.write(`${error instanceof Error ? error.message : String(error)}\n${cliUsage}`);
    return 2;
  }
  return installPackageDeps({ packageDir, dataDir: flags["--data-dir"], stderr });
}

function isMain() {
  try {
    return (
      Boolean(process.argv[1]) &&
      fs.realpathSync(process.argv[1]) === fs.realpathSync(fileURLToPath(import.meta.url))
    );
  } catch {
    return false;
  }
}

if (isMain()) {
  process.exit(runCli(process.argv.slice(2)));
}
