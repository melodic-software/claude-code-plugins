import {
  cpSync,
  lstatSync,
  mkdirSync,
  readdirSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

export const STAGED_PLUGINS = [
  "harness-ops",
  "planning",
  "implementation",
  "verification",
] as const;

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
    writeFileSync(path.join(dest, ".mcp.json"), '{"mcpServers":{}}\n', "utf8");
  }

  const symlink = findFirstSymlink(stageDir);
  if (symlink !== null) {
    throw new Error("a staged plugin holds a symbolic link");
  }
}

export function main(
  env: Readonly<Record<string, string | undefined>> = process.env,
): number {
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
