#!/usr/bin/env node
import os from "node:os";

import { pluginUrl } from "./plugin-root.mjs";

const { launch } = await import(pluginUrl("vendor/node-launcher/run.mjs").href);

import { buildChildEnv, expandPathValue, parseRunArgs } from "./lib/run-args.js";

const usage =
  "Usage: node run.mjs [--data-dir <dir>] [--work-root <dir>] [--js-runtimes <v>] [--cookies-file <path>] " +
  "[--cookies-from-browser <name>] [--max-concurrent-acquires <n>] " +
  "[--acquire-phase-gap <sec>] [--asr-python <path>] <relative-script.js> [args…]\n";

process.exit(
  launch({
    packageDir: import.meta.dirname,
    argv: process.argv.slice(2),
    usage,
    parse: parseRunArgs,
    childEnv: (inherited, parsed, env) =>
      buildChildEnv(
        inherited,
        parsed.workRoot
          ? { ...parsed, workRoot: expandPathValue(parsed.workRoot, env, os.homedir()) }
          : parsed,
      ),
  }),
);
