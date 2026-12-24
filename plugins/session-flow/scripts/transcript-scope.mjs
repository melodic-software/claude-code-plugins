#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import { existsSync, lstatSync, readFileSync, realpathSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

import { isNoRepositoryLayer } from "../lib/hook-enabled.mjs";
import { parse } from "../lib/yaml-subset.mjs";

const FILE = "docs/conventions/session-flow.yaml";
const KEY = "transcript_scope";
const NARROWEST_FIRST = ["worktree", "repo", "all"];
const [DEFAULT] = NARROWEST_FIRST;

function repositoryRoot() {
  try {
    return execFileSync("git", ["rev-parse", "--show-toplevel"], {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "ignore"],
    }).trim();
  } catch {
    return "";
  }
}

function problem(value, source) {
  const shown = String(value)
    .replace(/[\p{Cc}]+/gu, " ")
    .slice(0, 60);
  return `dropped: ${KEY}=${shown} from ${source} is not ${NARROWEST_FIRST.join(", ")}`;
}

function userLayer(value) {
  if (value === "" || value.startsWith("${user_config.")) return {};
  return NARROWEST_FIRST.includes(value)
    ? { value }
    : { dropped: problem(value, "the user option") };
}

function readSettings(root) {
  const path = join(root, FILE);
  const isOwnFile =
    realpathSync(path) === join(realpathSync(root), FILE) && lstatSync(path).isFile();
  if (!isOwnFile)
    return { dropped: `dropped: ${FILE} is reached through a symlink or is not a regular file` };
  try {
    return { settings: parse(readFileSync(path, "utf8")) ?? {} };
  } catch (error) {
    return {
      dropped: `dropped: ${FILE} does not parse${error.line ? ` at line ${error.line}` : ""}`,
    };
  }
}

function repositoryLayer() {
  const root = repositoryRoot();
  if (!root) return { note: "no git repository" };
  if (isNoRepositoryLayer(root, homedir()))
    return { note: "repository file skipped: the git root is or holds the home directory" };
  if (!existsSync(join(root, FILE))) return {};
  const { settings, dropped } = readSettings(root);
  if (dropped) return { dropped };
  if (!Object.hasOwn(settings, KEY)) return {};
  const value = settings[KEY];
  return NARROWEST_FIRST.includes(value)
    ? { value }
    : { dropped: problem(value ?? "(empty)", FILE) };
}

function resolve(mine, repo) {
  if (repo.dropped) return [DEFAULT, `default; ${FILE} is invalid`];
  if (repo.value === undefined)
    return mine.value ? [mine.value, "user option"] : [DEFAULT, "default"];
  const own = mine.value ?? DEFAULT;
  return NARROWEST_FIRST.indexOf(own) <= NARROWEST_FIRST.indexOf(repo.value)
    ? [own, `user option${mine.value ? "" : " unset"}; ${FILE} says ${repo.value}`]
    : [repo.value, `${FILE}; user option says ${own}`];
}

if (process.argv.length > 3) {
  process.stderr.write("usage: transcript-scope.mjs '<rendered transcript_scope user option>'\n");
  process.exit(2);
}
const mine = userLayer(process.argv[2] ?? "");
const repo = repositoryLayer();
const [value, layer] = resolve(mine, repo);
const lines = [
  `${KEY}: ${value} (${[layer, repo.note].filter(Boolean).join("; ")})`,
  mine.dropped,
  repo.dropped,
];
process.stdout.write(`${lines.filter(Boolean).join("\n")}\n`);
