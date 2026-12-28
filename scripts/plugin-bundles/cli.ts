import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import { createNodeFsPort, createNodeGitPort } from "./adapters.ts";
import { assemblePlugins, checkBundles, DEFAULT_OUT_DIR, loadBundleManifest } from "./assembler.ts";
import { renderPrintManifest } from "./bundle-manifest.ts";
import { sharedSources } from "./shared-sources.ts";

export interface CliIo {
  readonly stdout: (text: string) => void;
  readonly stderr: (text: string) => void;
}

const USAGE = [
  "usage: assemble-plugins.sh (--all | --plugin <name>... | --check [--strict-no-committed-copies] | --print-manifest) [options]",
  "",
  "Options:",
  "  --all                         Assemble every plugin under plugins/ into <out-dir>/plugins/<name>/",
  "  --plugin <name>               Assemble a specific plugin (repeatable)",
  "  --check                       Validate manifest entries and canonical sources",
  "  --strict-no-committed-copies  With --check, fail if any bundle destination exists under plugins/",
  "  --print-manifest              Emit alias, src, part-of and copy TSV rows for scripts/affected-tests.sh",
  "  --manifest <path>             Override manifest file or dir (default: scripts/plugin-bundles.d/*.txt + scripts/plugin-bundles.txt, else scripts/shared-copies.txt)",
  "  --parts <path>                Override companion parts path (default: scripts/plugin-bundle-parts.txt, else scripts/shared-copy-parts.txt)",
  `  --out-dir <dir>               Override output directory (default: ${DEFAULT_OUT_DIR})`,
  "  --root <dir>                  Override repository root directory",
  "  -h, --help                    Show this help message",
].join("\n");

type Mode = "all" | "plugin" | "check" | "print-manifest" | "help";

interface ParsedArgs {
  readonly mode: Mode;
  readonly plugins: readonly string[];
  readonly strictNoCommittedCopies: boolean;
  readonly manifestPath?: string;
  readonly partsPath?: string;
  readonly outDir?: string;
  readonly rootDir?: string;
}

interface ParseState {
  mode: Mode | null;
  readonly plugins: string[];
  strictNoCommittedCopies: boolean;
  manifestPath?: string;
  partsPath?: string;
  outDir?: string;
  rootDir?: string;
}

function requireFlagValue(argv: readonly string[], index: number, flag: string): string {
  const value = argv[index + 1];
  if (!value || value.startsWith("-")) {
    throw new Error(`${flag} requires a value`);
  }
  return value;
}

function assignMode(state: ParseState, next: Mode): void {
  if (state.mode !== null && state.mode !== next) {
    throw new Error(`conflicting mode flags: --${state.mode} and --${next}`);
  }
  state.mode = next;
}

function consumeFlag(argv: readonly string[], index: number, state: ParseState): number {
  const arg = argv[index] ?? "";
  switch (arg) {
    case "--all":
      assignMode(state, "all");
      return 1;
    case "--plugin":
      assignMode(state, "plugin");
      state.plugins.push(requireFlagValue(argv, index, "--plugin"));
      return 2;
    case "--check":
      assignMode(state, "check");
      return 1;
    case "--strict-no-committed-copies":
      state.strictNoCommittedCopies = true;
      return 1;
    case "--print-manifest":
      assignMode(state, "print-manifest");
      return 1;
    case "--manifest":
      state.manifestPath = requireFlagValue(argv, index, "--manifest");
      return 2;
    case "--parts":
      state.partsPath = requireFlagValue(argv, index, "--parts");
      return 2;
    case "--out-dir":
      state.outDir = requireFlagValue(argv, index, "--out-dir");
      return 2;
    case "--root":
      state.rootDir = requireFlagValue(argv, index, "--root");
      return 2;
    default:
      throw new Error(`unknown argument: ${arg}`);
  }
}

function parseCliArgs(argv: readonly string[]): ParsedArgs {
  if (argv.includes("-h") || argv.includes("--help")) {
    return { mode: "help", plugins: [], strictNoCommittedCopies: false };
  }
  const state: ParseState = { mode: null, plugins: [], strictNoCommittedCopies: false };
  for (let i = 0; i < argv.length; ) {
    i += consumeFlag(argv, i, state);
  }
  if (state.mode === null) {
    throw new Error("one of --all, --plugin <name>, --check, or --print-manifest is required");
  }
  if (state.strictNoCommittedCopies && state.mode !== "check") {
    throw new Error("--strict-no-committed-copies can only be used with --check");
  }
  return {
    mode: state.mode,
    plugins: state.plugins,
    strictNoCommittedCopies: state.strictNoCommittedCopies,
    ...(state.manifestPath === undefined ? {} : { manifestPath: state.manifestPath }),
    ...(state.partsPath === undefined ? {} : { partsPath: state.partsPath }),
    ...(state.outDir === undefined ? {} : { outDir: state.outDir }),
    ...(state.rootDir === undefined ? {} : { rootDir: state.rootDir }),
  };
}

function runCheckMode(
  fsPort: ReturnType<typeof createNodeFsPort>,
  parsed: ParsedArgs,
  io: CliIo,
): number {
  const result = checkBundles(fsPort, {
    ...(parsed.manifestPath === undefined ? {} : { manifestPath: parsed.manifestPath }),
    ...(parsed.partsPath === undefined ? {} : { partsPath: parsed.partsPath }),
    strictNoCommittedCopies: parsed.strictNoCommittedCopies,
  });
  if (!result.ok) {
    for (const err of result.errors) {
      io.stderr(`error: ${err}\n`);
    }
    return 1;
  }
  io.stdout(
    `Bundle manifest valid (${result.manifestPath}): ${result.entryCount} entries verified.\n`,
  );
  return 0;
}

function runAssembleMode(
  mode: "all" | "plugin",
  rootDir: string,
  fsPort: ReturnType<typeof createNodeFsPort>,
  parsed: ParsedArgs,
  io: CliIo,
): number {
  const gitPort = createNodeGitPort(rootDir);
  const result = assemblePlugins(fsPort, {
    ...(mode === "plugin" ? { plugins: parsed.plugins } : {}),
    ...(parsed.manifestPath === undefined ? {} : { manifestPath: parsed.manifestPath }),
    ...(parsed.partsPath === undefined ? {} : { partsPath: parsed.partsPath }),
    ...(parsed.outDir === undefined ? {} : { outDir: parsed.outDir }),
    git: gitPort,
  });
  io.stdout(
    `Assembled ${result.plugins.length} plugin(s) into ${result.outDir}/plugins/ from ${result.manifestPath}.\n`,
  );
  return 0;
}

function executeAction(mode: Exclude<Mode, "help">, parsed: ParsedArgs, io: CliIo): number {
  const rootDir = parsed.rootDir ?? process.cwd();
  const fsPort = createNodeFsPort(rootDir);
  switch (mode) {
    case "print-manifest": {
      const { manifest } = loadBundleManifest(fsPort, parsed.manifestPath, parsed.partsPath);
      for (const alias of sharedSources(fsPort).keys()) io.stdout(`alias\t${alias}\n`);
      io.stdout(renderPrintManifest(manifest));
      return 0;
    }
    case "check":
      return runCheckMode(fsPort, parsed, io);
    case "all":
    case "plugin":
      return runAssembleMode(mode, rootDir, fsPort, parsed, io);
  }
}

export function runCli(
  argv: readonly string[],
  io: CliIo = {
    stdout: (text) => process.stdout.write(text),
    stderr: (text) => process.stderr.write(text),
  },
): number {
  let parsed: ParsedArgs;
  try {
    parsed = parseCliArgs(argv);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    io.stderr(`error: ${message}\n${USAGE}\n`);
    return 2;
  }

  if (parsed.mode === "help") {
    io.stdout(`${USAGE}\n`);
    return 0;
  }

  try {
    return executeAction(parsed.mode, parsed, io);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    io.stderr(`error: ${message}\n`);
    return 2;
  }
}

const selfPath = fs.realpathSync(fileURLToPath(import.meta.url));
if (
  process.argv[1] &&
  fs.existsSync(process.argv[1]) &&
  fs.realpathSync(path.resolve(process.argv[1])) === selfPath
) {
  process.exitCode = runCli(process.argv.slice(2));
}
