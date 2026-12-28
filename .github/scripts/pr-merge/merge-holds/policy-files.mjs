import { execFileSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

export function readJsonFile(path, fallback = undefined) {
  if (!path) return fallback;
  try {
    return JSON.parse(readFileSync(path, "utf8"));
  } catch {
    return fallback;
  }
}

export const readLines = (file) =>
  readFileSync(file, "utf8")
    .split("\n")
    .filter((line) => line.trim());

export function runYqJson(text, query) {
  return execFileSync("yq", ["-o=json", "-I=0", query, "-"], {
    input: text,
    encoding: "utf8",
    timeout: 30_000,
    maxBuffer: 1 << 20,
  });
}

function resolveCarryRefusesFile(env) {
  if (env.CARRY_REFUSES_FILE) return env.CARRY_REFUSES_FILE;
  const baseDir =
    env.BASE_CONFIG || join(dirname(fileURLToPath(import.meta.url)), "..", "..", "..", "..");
  return ["config/pr-pipeline.yaml", "docs/conventions/pr-pipeline.yaml"]
    .map((rel) => join(baseDir, rel))
    .find((candidate) => existsSync(candidate));
}

function extractCarryRefuses(doc) {
  let cur = doc;
  if (!Array.isArray(cur)) {
    for (const key of ["merge", "diff-check", "carry-refuses"]) {
      if (!cur || typeof cur !== "object" || Array.isArray(cur)) return null;
      if (!Object.hasOwn(cur, key)) return [];
      cur = cur[key];
    }
  }
  return Array.isArray(cur) && cur.every((glob) => typeof glob === "string" && glob !== "")
    ? cur
    : null;
}

export function readCarryRefuses(env = process.env) {
  const file = resolveCarryRefusesFile(env);
  if (!file) return env.BASE_CONFIG ? null : [];
  try {
    const raw = readFileSync(file, "utf8");
    const doc = JSON.parse(/\.(?:ya?ml)$/i.test(String(file)) ? runYqJson(raw, ".") : raw);
    return extractCarryRefuses(doc);
  } catch {
    return null;
  }
}
