import { execFileSync } from "node:child_process";
import {
  chmodSync,
  copyFileSync,
  cpSync,
  existsSync,
  lstatSync,
  mkdirSync,
  readdirSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath, pathToFileURL } from "node:url";

export const STAGED_PLUGINS = ["harness-ops"] as const;
const BUNDLE_CLI_REL = path.join("scripts", "plugin-bundles", "cli.ts");

interface StagedBundleEntry {
  readonly canonical: string;
  readonly destination: string;
  readonly pluginRelPath: string;
}

export function findFirstSymlink(rootDir: string): string | null {
  const stack = [rootDir];
  while (stack.length > 0) {
    const current = stack.pop();
    if (!current) continue;
    const stats = lstatSync(current);
    if (stats.isSymbolicLink()) return current;
    if (stats.isDirectory()) {
      for (const entry of readdirSync(current)) {
        stack.push(path.join(current, entry));
      }
    }
  }
  return null;
}

function locateBundleCli(baseDir: string): string {
  const inBase = path.resolve(baseDir, BUNDLE_CLI_REL);
  if (existsSync(inBase)) return inBase;
  let current = path.dirname(fileURLToPath(import.meta.url));
  for (;;) {
    const candidate = path.join(current, BUNDLE_CLI_REL);
    if (existsSync(candidate)) return candidate;
    const parent = path.dirname(current);
    if (parent === current) {
      throw new Error(`unable to locate ${BUNDLE_CLI_REL}`);
    }
    current = parent;
  }
}

function hasSymlinkSegment(rootDir: string, relPosixPath: string): boolean {
  let current = path.resolve(rootDir);
  for (const segment of relPosixPath.split("/").filter(Boolean)) {
    current = path.join(current, segment);
    if (!existsSync(current)) return false;
    if (lstatSync(current).isSymbolicLink()) return true;
  }
  return false;
}

function loadPluginBundleEntries(baseDir: string, plugin: string): readonly StagedBundleEntry[] {
  const cliPath = locateBundleCli(baseDir);
  const output = execFileSync(
    process.execPath,
    [cliPath, "--print-manifest", "--root", path.resolve(baseDir)],
    { encoding: "utf8" },
  );
  const pluginPrefix = `plugins/${plugin}/`;
  const entries: StagedBundleEntry[] = [];
  let currentCanonical = "";
  for (const rawLine of output.split(/\r?\n/u)) {
    if (!rawLine) continue;
    const tab = rawLine.indexOf("\t");
    if (tab === -1) continue;
    const kind = rawLine.slice(0, tab);
    const value = rawLine.slice(tab + 1);
    if (kind === "src") {
      currentCanonical = value;
    } else if (kind === "copy" && currentCanonical && value.startsWith(pluginPrefix)) {
      entries.push({
        canonical: currentCanonical,
        destination: value,
        pluginRelPath: value.slice(pluginPrefix.length),
      });
    }
  }
  return entries;
}

function overlayPluginBundles(baseDir: string, plugin: string, dest: string): void {
  const resolvedBase = path.resolve(baseDir);
  const resolvedDest = path.resolve(dest);
  for (const entry of loadPluginBundleEntries(resolvedBase, plugin)) {
    const sourcePath = path.resolve(resolvedBase, entry.canonical);
    const sourceRel = path.relative(resolvedBase, sourcePath);
    if (sourceRel.startsWith("..") || path.isAbsolute(sourceRel)) {
      throw new Error(`canonical source escapes base directory: ${entry.canonical}`);
    }
    let stat: ReturnType<typeof lstatSync> | null = null;
    try {
      stat = lstatSync(sourcePath);
    } catch {
      stat = null;
    }
    if (
      stat === null ||
      stat.isSymbolicLink() ||
      !stat.isFile() ||
      hasSymlinkSegment(resolvedBase, entry.canonical)
    ) {
      throw new Error(
        `cannot stage "${entry.destination}": canonical "${entry.canonical}" is missing or not a regular file`,
      );
    }
    const targetPath = path.resolve(resolvedDest, entry.pluginRelPath);
    const targetRel = path.relative(resolvedDest, targetPath);
    if (targetRel.startsWith("..") || path.isAbsolute(targetRel)) {
      throw new Error(`bundled file escapes staged plugin directory: ${entry.destination}`);
    }
    mkdirSync(path.dirname(targetPath), { recursive: true });
    copyFileSync(sourcePath, targetPath);
    chmodSync(targetPath, stat.mode & 0o777);
  }
}

export function stagePlugins(options: {
  readonly baseDir: string;
  readonly stageDir: string;
}): void {
  const { baseDir, stageDir } = options;
  const pluginsOut = path.join(stageDir, "plugins");
  mkdirSync(pluginsOut, { recursive: true });

  for (const plugin of STAGED_PLUGINS) {
    const source = path.join(baseDir, "plugins", plugin);
    const dest = path.join(pluginsOut, plugin);
    cpSync(source, dest, { recursive: true, verbatimSymlinks: true });
    overlayPluginBundles(baseDir, plugin, dest);
    writeFileSync(path.join(dest, ".mcp.json"), '{"mcpServers":{}}\n', "utf8");
  }

  const symlink = findFirstSymlink(stageDir);
  if (symlink !== null) {
    throw new Error("a staged plugin holds a symbolic link");
  }
}

export function main(env: Readonly<Record<string, string | undefined>> = process.env): number {
  const stageDir = env.STAGE;
  if (!stageDir) {
    process.stdout.write("::error::STAGE is required\n");
    return 1;
  }
  const baseDir = env.BASE_DIR || ".base";
  try {
    stagePlugins({ baseDir, stageDir });
    return 0;
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    process.stdout.write(`::error::${message}\n`);
    return 1;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = main();
}
