import {
  chmodSync,
  copyFileSync,
  cpSync,
  lstatSync,
  mkdirSync,
  readdirSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { createNodeFsPort, loadBundleManifest } from "../../scripts/plugin-bundles.ts";

export const STAGED_PLUGINS = ["harness-ops"] as const;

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

function overlayPluginBundles(baseDir: string, plugin: string, dest: string): void {
  const fsPort = createNodeFsPort(baseDir);
  const { manifest } = loadBundleManifest(fsPort);
  const entries = manifest.byPlugin.get(plugin) ?? [];
  const resolvedBase = path.resolve(baseDir);
  const resolvedDest = path.resolve(dest);
  for (const entry of entries) {
    const stat = fsPort.lstat(entry.canonical);
    if (stat === null || stat.isSymbolicLink || !stat.isFile) {
      throw new Error(
        `cannot stage "${entry.destination}": canonical "${entry.canonical}" is missing or not a regular file`,
      );
    }
    const sourcePath = path.resolve(resolvedBase, entry.canonical);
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
