import { type SpawnSyncOptionsWithStringEncoding, spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  cpSync,
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  renameSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import { basename, dirname, join, relative } from "node:path";
import { pathToFileURL } from "node:url";

const SRC_DIR = import.meta.dirname;
const SERVER_DIR = dirname(SRC_DIR);
const MANIFESTS = ["package.json", "package-lock.json"] as const;
const NPM_CI_ARGS = ["ci", "--omit=dev", "--ignore-scripts", "--no-audit", "--no-fund"];
const NPM_TIMEOUT_MS = 600_000;
const STALE_PARTIAL_MS = 2 * NPM_TIMEOUT_MS;
const UNUSED_MS = 7 * 24 * 3600 * 1000;
const USED_MARK = ".last-used";
const MARK_REFRESH_MS = 24 * 3600 * 1000;
const INSTALL_NAME = /^[0-9a-f]{12}$/;
const APP_NAME = /^app-[0-9a-f]{12}$/;
const PARTIAL_NAME = /^(?:app-)?[0-9a-f]{12}\.partial-\d+$/;
const LINE_BREAK = /\r?\n/;

export class LaunchBroken extends Error {
  readonly command: string | undefined;

  constructor(reason: string, command?: string) {
    super(command ? `${reason}\nRepair with: ${command}` : reason);
    this.command = command;
  }
}

const digest = (parts: readonly (string | Buffer)[]): string => {
  const hash = createHash("sha256");
  for (const part of parts) hash.update(part);
  return hash.digest("hex").slice(0, 12);
};

const isRuntimeSource = (path: string): boolean =>
  !path.endsWith(".test.ts") && !relative(SRC_DIR, path).startsWith("test-support");

function runtimeSources(dir = SRC_DIR): string[] {
  return readdirSync(dir, { withFileTypes: true })
    .flatMap((entry) => {
      const path = join(dir, entry.name);
      if (entry.isDirectory()) return runtimeSources(path);
      return entry.name.endsWith(".ts") && isRuntimeSource(path) ? [path] : [];
    })
    .sort();
}

export function installDir(dataDir: string): string {
  return join(dataDir, "mcp-server", digest([readFileSync(join(SERVER_DIR, "package-lock.json"))]));
}

const currentManifest = (): Buffer => readFileSync(join(SERVER_DIR, "package.json"));

export function appDir(target: string, manifest = currentManifest()): string {
  const parts = runtimeSources().flatMap((path) => [relative(SRC_DIR, path), readFileSync(path)]);
  return join(target, `app-${digest(["package.json", manifest, ...parts])}`);
}

export function npmEnv(source: NodeJS.ProcessEnv): NodeJS.ProcessEnv {
  return Object.fromEntries(
    Object.entries(source).filter(
      ([name]) => name !== "MIRO_API_TOKEN" && !name.startsWith("CLAUDE_PLUGIN_OPTION_"),
    ),
  );
}

export function installCommand(target: string, platform = process.platform): string {
  const sources = MANIFESTS.map((name) => join(SERVER_DIR, name));
  const [ci, ...flags] = NPM_CI_ARGS;
  if (platform === "win32") {
    // Windows PowerShell 5.1 has no `&&` (PowerShell 7 added it), so statements chain with `;`:
    // https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_pipeline_chain_operators
    const q = (path: string) => `'${path.replace(/['‘’‚‛]/g, "$&$&")}'`;
    return (
      `& { $ErrorActionPreference = 'Stop'; ` +
      `Remove-Item -LiteralPath ${q(target)} -Recurse -Force -ErrorAction SilentlyContinue; ` +
      `New-Item -ItemType Directory -Force -Path ${q(target)} | Out-Null; ` +
      `Copy-Item -LiteralPath ${sources.map(q).join(", ")} -Destination ${q(target)}; ` +
      `npm.cmd ${ci} --prefix ${q(target)} ${flags.join(" ")} }`
    );
  }
  const q = (path: string) => `'${path.replaceAll("'", `'\\''`)}'`;
  return (
    `rm -rf ${q(target)} && mkdir -p ${q(target)} && cp ${sources.map(q).join(" ")} ${q(target)}/ ` +
    `&& npm ${ci} --prefix ${q(target)} ${flags.join(" ")}`
  );
}

function installed(dir: string): boolean {
  const manifest = JSON.parse(currentManifest().toString("utf8")) as {
    dependencies?: Record<string, string>;
  };
  return Object.keys(manifest.dependencies ?? {}).every((name) =>
    existsSync(join(dir, "node_modules", name, "package.json")),
  );
}

function removeStalePartials(target: string): void {
  const parent = dirname(target);
  if (!existsSync(parent)) return;
  const cutoff = Date.now() - STALE_PARTIAL_MS;
  for (const name of readdirSync(parent)) {
    if (!PARTIAL_NAME.test(name)) continue;
    const path = join(parent, name);
    try {
      if (statSync(path).mtimeMs < cutoff) rmSync(path, { recursive: true, force: true });
    } catch {}
  }
}

function markUsed(dir: string): void {
  try {
    writeFileSync(join(dir, USED_MARK), "");
  } catch {}
}

function lastUsed(dir: string): number {
  const mark = join(dir, USED_MARK);
  if (!existsSync(mark)) {
    writeFileSync(mark, "");
    return Date.now();
  }
  return statSync(mark).mtimeMs;
}

/**
 * Removes the siblings of `keep` that `name` matches and no launch has marked used within
 * UNUSED_MS. Each is renamed aside before deletion, so a copy another process holds open (a locked
 * file on Windows) stays whole and is retried by a later launch.
 */
function removeUnusedSiblings(keep: string, name: RegExp): void {
  const parent = dirname(keep);
  const cutoff = Date.now() - UNUSED_MS;
  let entries: string[];
  try {
    entries = readdirSync(parent);
  } catch {
    return;
  }
  for (const entry of entries) {
    const path = join(parent, entry);
    if (entry === basename(keep) || !name.test(entry)) continue;
    const retired = `${path}.partial-${process.pid}`;
    try {
      if (lastUsed(path) >= cutoff) continue;
      renameSync(path, retired);
    } catch {
      continue;
    }
    try {
      rmSync(retired, { recursive: true, force: true });
    } catch {}
  }
  removeStalePartials(keep);
}

/**
 * Marks this launch's install and source copy used, then removes lockfile installs and source copies
 * no launch has used within UNUSED_MS. A copy stays while any session on an older plugin version
 * still launches from it.
 */
export function pruneUnused(target: string, app: string): void {
  markUsed(target);
  markUsed(app);
  removeUnusedSiblings(target, INSTALL_NAME);
  removeUnusedSiblings(app, APP_NAME);
}

/**
 * Re-marks this launch's install and source copy every `everyMs` while the server runs, so a
 * server running longer than UNUSED_MS keeps them from a newer launch's prune.
 */
export function keepMarked(target: string, app: string, everyMs = MARK_REFRESH_MS): NodeJS.Timeout {
  const timer = setInterval(() => {
    markUsed(target);
    markUsed(app);
  }, everyMs);
  timer.unref();
  return timer;
}

export function buildAtomically(
  target: string,
  ready: (dir: string) => boolean,
  build: (partial: string) => void,
  command?: string,
): void {
  const partial = `${target}.partial-${process.pid}`;
  const discard = () => {
    try {
      rmSync(partial, { recursive: true, force: true });
    } catch {}
  };
  try {
    removeStalePartials(target);
    discard();
    mkdirSync(partial, { recursive: true });
    build(partial);
    renameSync(partial, target);
  } catch (error) {
    discard();
    if (ready(target)) return;
    if (error instanceof LaunchBroken) throw error;
    throw new LaunchBroken(`cannot create ${target}: ${error}`, command);
  }
}

export function ensureDependencies(target: string): boolean {
  if (installed(target)) return false;
  const command = installCommand(target);
  buildAtomically(
    target,
    installed,
    (partial) => {
      for (const name of MANIFESTS) cpSync(join(SERVER_DIR, name), join(partial, name));
      const options: SpawnSyncOptionsWithStringEncoding = {
        cwd: partial,
        env: npmEnv(process.env),
        encoding: "utf8",
        stdio: ["ignore", "pipe", "pipe"],
        timeout: NPM_TIMEOUT_MS,
        windowsHide: true,
      };
      const run =
        process.platform === "win32"
          ? spawnSync(`npm ${NPM_CI_ARGS.join(" ")}`, { ...options, shell: true })
          : spawnSync("npm", NPM_CI_ARGS, options);
      if (run.error) {
        const missing = (run.error as NodeJS.ErrnoException).code === "ENOENT";
        throw new LaunchBroken(
          missing
            ? "npm is not on PATH, so the server's dependencies cannot be installed (install Node.js, which ships npm)"
            : `npm ci could not run: ${run.error.message}`,
          command,
        );
      }
      if (run.status !== 0 || !installed(partial)) {
        const tail = `${run.stderr}\n${run.stdout}`
          .split(LINE_BREAK)
          .filter((line) => line.trim() && !line.includes("npm notice"))
          .slice(-3);
        throw new LaunchBroken(`npm ci failed (exit ${run.status}): ${tail.join(" | ")}`, command);
      }
    },
    command,
  );
  return true;
}

export function ensureSource(target: string, manifest = currentManifest()): string {
  const app = appDir(target, manifest);
  const ready = (dir: string) =>
    existsSync(join(dir, "index.ts")) && existsSync(join(dir, "package.json"));
  if (!ready(app)) {
    buildAtomically(app, ready, (partial) => {
      cpSync(SRC_DIR, partial, { recursive: true, filter: isRuntimeSource });
      writeFileSync(join(partial, "package.json"), manifest);
    });
  }
  return app;
}

export async function launch(dataDir = process.env["CLAUDE_PLUGIN_DATA"]): Promise<void> {
  if (!dataDir) {
    throw new LaunchBroken(
      "CLAUDE_PLUGIN_DATA is not set. Claude Code exports it to plugin MCP servers; when running " +
        "the server by hand, set it to a directory the dependencies can be installed into.",
    );
  }
  const target = installDir(dataDir);
  ensureDependencies(target);
  const app = ensureSource(target);
  pruneUnused(target, app);
  keepMarked(target, app);
  try {
    await import(pathToFileURL(join(app, "index.ts")).href);
  } catch (error) {
    throw new LaunchBroken(`the installed server failed to load: ${error}`, installCommand(target));
  }
}
