import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { join } from "node:path";

import { NEEDS_PROTOTYPE } from "../lib/lane-vocabulary.mjs";

export const LANE = "work-prototype-issue";
export const STATE = NEEDS_PROTOTYPE;
export const COMMENT_MARKER = "<!-- work-prototype-issue round -->";
export const DEFAULT_PREFIX = "dossier/";
export const MAX_FILES = 20;
export const MAX_FILE_BYTES = 120_000;
export const MAX_TOTAL_BYTES = 240_000;
const SAFE_REF = /^[A-Za-z0-9._/-]+$/;
export const SAFE_PATH = /^[A-Za-z0-9][A-Za-z0-9._-]*(\/[A-Za-z0-9][A-Za-z0-9._-]*){0,3}$/;
export const FILE_TYPES = /\.(html|css|js|mjs|json|md|txt|svg|csv)$/;

export function dossierPrefix(root) {
  let text;
  try {
    text = readFileSync(join(root, "docs/conventions/source-control.yaml"), "utf8");
  } catch (error) {
    if (error.code === "ENOENT") return DEFAULT_PREFIX;
    throw error;
  }
  const { parse } = createRequire(new URL("../../actions/resolve-config/package.json", import.meta.url))("yaml");
  const prefix = parse(text)?.dossier_branch_prefix ?? DEFAULT_PREFIX;
  if (typeof prefix !== "string" || !SAFE_REF.test(prefix) || prefix.includes("..") || !prefix.endsWith("/")) {
    throw new Error(`dossier_branch_prefix ${JSON.stringify(prefix)} is no branch prefix ending in /`);
  }
  return prefix;
}

export const slugOf = (title) =>
  String(title ?? "")
    .toLowerCase()
    .replaceAll(/[^a-z0-9]+/g, "-")
    .replaceAll(/^-+|-+$/g, "")
    .slice(0, 50)
    .replace(/-+$/, "") || "issue";

export function branchFor(prefix, number, title, existing) {
  const base = `${prefix}${number}`;
  const owned = existing.filter((name) => typeof name === "string" && (name === base || name.startsWith(`${base}-`)));
  if (owned.length > 1) {
    throw new Error(`more than one branch starts ${base} (${owned.length}), so the issue's dossier branch is ambiguous; a person keeps one`);
  }
  if (owned.length === 1) {
    const [name] = owned;
    if (!SAFE_REF.test(name) || name.includes("..")) throw new Error(`the dossier branch name ${JSON.stringify(name)} is unsafe`);
    return { branch: name, created: false };
  }
  return { branch: base, created: true };
}

export const folderOf = (prefix, branch) => `${branch.slice(prefix.length)}/prototype`;

export function checkFiles(files) {
  if (!Array.isArray(files) || files.length === 0) return ["the prototype has no files"];
  const problems = [];
  if (files.length > MAX_FILES) problems.push(`the prototype has ${files.length} files, over ${MAX_FILES}`);
  const seen = new Set();
  let total = 0;
  for (const file of files) {
    const path = file?.path;
    if (typeof path !== "string" || !SAFE_PATH.test(path) || !FILE_TYPES.test(path)) {
      problems.push(`${JSON.stringify(String(path).slice(0, 80))} is no relative path of an allowed file type`);
      continue;
    }
    if (seen.has(path.toLowerCase())) problems.push(`${path} is listed twice`);
    seen.add(path.toLowerCase());
    if (typeof file.content !== "string") {
      problems.push(`${path} has no text content`);
      continue;
    }
    const bytes = Buffer.byteLength(file.content);
    total += bytes;
    if (bytes > MAX_FILE_BYTES) problems.push(`${path} is ${bytes} bytes, over ${MAX_FILE_BYTES}`);
  }
  if (total > MAX_TOTAL_BYTES) problems.push(`the prototype is ${total} bytes, over ${MAX_TOTAL_BYTES}`);
  return problems;
}
