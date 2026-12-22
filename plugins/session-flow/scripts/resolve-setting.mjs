#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { isNoRepositoryLayer } from "../lib/hook-enabled.mjs";
import { parse } from "../lib/yaml-subset.mjs";

const PLUGIN = fileURLToPath(new URL("..", import.meta.url));
const FILE = "docs/conventions/session-flow.yaml";
const RENAMED = { "implementation_route=factory": "automation" };
const NARROWEST_WINS = new Set(["transcript_scope"]);

const { properties } = JSON.parse(readFileSync(join(PLUGIN, "schemas", "session-flow.schema.json"), "utf8"));
const [key, user = ""] = process.argv.slice(2);
const spec = Object.hasOwn(properties, key ?? "") ? properties[key] : undefined;
const allowed = spec?.enum ?? (spec?.type === "boolean" ? ["true", "false"] : null);
if (!allowed || process.argv.length > 4) {
  process.stderr.write("usage: resolve-setting.mjs <key with a fixed set of values> '<rendered user option>'\nprints `<key>: <value> (<layer>)`, then one `dropped:` line per invalid layer\n");
  process.exit(2);
}
const fallback = String(spec.default);

function repositoryRoot() {
  try {
    return execFileSync("git", ["rev-parse", "--show-toplevel"], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim();
  } catch {
    return "";
  }
}

const describe = (value) => `${key}=${String(value).replace(/[\p{Cc}]+/gu, " ").slice(0, 60)}`;
const problem = (value, source) => {
  const renamed = RENAMED[`${key}=${value}`];
  return `dropped: ${describe(value)} from ${source} is not ${allowed.join(", ")}${renamed ? `; renamed to ${renamed}` : ""}`;
};

function userLayer() {
  if (user === "" || user.startsWith("${user_config.")) return {};
  return allowed.includes(user) ? { value: user } : { dropped: problem(user, "the user option") };
}

function repositoryLayer() {
  const root = repositoryRoot();
  if (!root) return { note: "no git repository" };
  if (isNoRepositoryLayer(root, homedir())) return { note: "repository file skipped: the git root is or holds the home directory" };
  const path = join(root, FILE);
  if (!existsSync(path)) return {};
  let settings;
  try {
    settings = parse(readFileSync(path, "utf8")) ?? {};
  } catch (error) {
    return { dropped: `dropped: ${FILE} does not parse: ${error.message}` };
  }
  if (!Object.hasOwn(settings, key)) return {};
  const value = settings[key];
  const typed = spec.type === "boolean" ? typeof value === "boolean" : ["string", "number"].includes(typeof value);
  return typed && allowed.includes(String(value)) ? { value: String(value) } : { dropped: problem(value ?? "(empty)", FILE) };
}

function resolve(mine, repo) {
  if (repo.dropped) return [fallback, `default; ${FILE} is invalid`];
  if (NARROWEST_WINS.has(key) && repo.value !== undefined) {
    const own = mine.value ?? fallback;
    return allowed.indexOf(own) <= allowed.indexOf(repo.value)
      ? [own, `user option${mine.value ? "" : " unset"}; ${FILE} says ${repo.value}`]
      : [repo.value, `${FILE}; user option says ${own}`];
  }
  if (repo.value !== undefined) return [repo.value, FILE];
  return mine.value === undefined ? [fallback, "default"] : [mine.value, "user option"];
}

const mine = userLayer();
const repo = repositoryLayer();
const [value, layer] = resolve(mine, repo);
const lines = [`${key}: ${value} (${[layer, repo.note].filter(Boolean).join("; ")})`, mine.dropped, repo.dropped];
process.stdout.write(`${lines.filter(Boolean).join("\n")}\n`);
