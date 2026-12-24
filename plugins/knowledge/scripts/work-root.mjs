#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import os from "node:os";
import path from "node:path";

import { isMainModule } from "../vendor/video-digestion/shared/main-module.js";
import { insideGitEntry } from "./repo-visibility.mjs";

const ENV_REF = /\$\{([A-Za-z_][A-Za-z0-9_]*)\}|%([A-Za-z_][A-Za-z0-9_]*)%/g;
const UNSUBSTITUTED = /^\$\{user_config\.[A-Za-z0-9_]+\}$/;

/**
 * @param {string} value
 * @param {NodeJS.ProcessEnv} env
 * @param {string} homedir
 * @returns {string}
 */
export function expandPathValue(value, env, homedir) {
  let expanded = value;
  let sawForm = false;
  if (expanded === "~" || expanded.startsWith("~/") || expanded.startsWith("~\\")) {
    sawForm = true;
    expanded = homedir + expanded.slice(1);
  }
  expanded = expanded.replace(ENV_REF, (reference, braced, percent) => {
    sawForm = true;
    const name = braced ?? percent;
    const resolved = env[name];
    if (!resolved) {
      throw new Error(
        `\`${reference}\` in work-root value \`${value}\` references an unset or empty environment variable`,
      );
    }
    return resolved;
  });
  if (sawForm && !isAbsolutePath(expanded)) {
    throw new Error(`work-root value \`${value}\` expanded to a non-absolute path: \`${expanded}\``);
  }
  return expanded;
}

function isAbsolutePath(p) {
  return p.startsWith("/") || p.startsWith("\\\\") || /^[A-Za-z]:[\\/]/.test(p);
}

function sessionGitEnv(env) {
  const dropped = /^GIT_(DIR|WORK_TREE|INDEX_FILE|CONFIG_PARAMETERS|CONFIG_COUNT|CONFIG_KEY_\d+|CONFIG_VALUE_\d+)$/;
  return Object.fromEntries(Object.entries(env).filter(([name]) => !dropped.test(name.toUpperCase())));
}

/**
 * @param {string} [cwd]
 * @param {NodeJS.ProcessEnv} [env]
 * @returns {string}
 */
export function sessionRoot(cwd = process.cwd(), env = process.env) {
  const dir = path.resolve(cwd);
  let top = "";
  let failure;
  try {
    top = execFileSync("git", ["rev-parse", "--show-toplevel"], {
      cwd: dir,
      env: sessionGitEnv(env),
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    }).trim();
  } catch (error) {
    failure = error;
  }
  if (top) return path.resolve(top);
  if (!insideGitEntry(dir)) {
    const pluginData = env.CLAUDE_PLUGIN_DATA?.trim() ?? "";
    if (pluginData && !pluginData.includes("${") && !pluginData.includes("<plugin-data>")) {
      return path.resolve(pluginData, "work");
    }
    throw new Error(
      `\`${dir}\` is outside a git repository and CLAUDE_PLUGIN_DATA is unset; run inside a git repository, set CLAUDE_PLUGIN_DATA, or pass an explicit absolute --library-dir / --work-root`,
    );
  }
  const detail = String(failure?.stderr ?? failure?.message ?? "no top-level printed").trim();
  throw new Error(`git could not read the repository holding \`${dir}\`: ${detail}`);
}

/**
 * @param {object} [options]
 * @param {string} [options.libraryDir]
 * @param {string} [options.cwd]
 * @param {NodeJS.ProcessEnv} [options.env]
 * @param {string} [options.homedir]
 * @returns {string}
 */
export function workRoot({ libraryDir, cwd = process.cwd(), env = process.env, homedir = os.homedir() } = {}) {
  const value = libraryDir?.trim() ?? "";
  if (!value || value === "." || UNSUBSTITUTED.test(value)) return sessionRoot(cwd, env);
  if (value.includes("${user_config.")) {
    throw new Error(`work-root value \`${value}\` holds an unsubstituted \`\${user_config.…}\` token`);
  }
  const expanded = expandPathValue(value, env, homedir);
  if (isAbsolutePath(expanded)) return path.resolve(expanded);
  return path.resolve(sessionRoot(cwd, env), expanded);
}

/**
 * @param {string} root
 * @returns {string}
 */
export function progressKey(root) {
  const slug = path
    .basename(root)
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "");
  return `${slug}-${createHash("sha256").update(root).digest("hex").slice(0, 8)}`;
}

function main(argv) {
  const usage = "Usage: node work-root.mjs [--library-dir <value>] | --progress-key\n";
  let libraryDir;
  let wantKey = false;
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === "--progress-key") {
      wantKey = true;
    } else if (argv[i] === "--library-dir" && i + 1 < argv.length) {
      libraryDir = argv[++i];
    } else {
      process.stderr.write(usage);
      return 2;
    }
  }
  if (wantKey && libraryDir !== undefined) {
    process.stderr.write(`--progress-key takes no --library-dir\n${usage}`);
    return 2;
  }
  try {
    process.stdout.write(`${wantKey ? progressKey(sessionRoot()) : workRoot({ libraryDir })}\n`);
    return 0;
  } catch (error) {
    process.stderr.write(`${error instanceof Error ? error.message : String(error)}\n`);
    return 1;
  }
}

if (isMainModule(import.meta.url)) {
  process.exitCode = main(process.argv.slice(2));
}
