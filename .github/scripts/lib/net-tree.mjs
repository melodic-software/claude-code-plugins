import { execFileSync } from "node:child_process";

import { HOLD_PATH_CLASSES, matchesHoldPath } from "../pr-merge/merge-holds.mjs";

const rawLines = (raw) => raw.split("\n").filter((l) => l.startsWith(":"));

const SCRUTINY_HOLD_PATHS = Object.freeze([
  "plugins/review/skills/security-review/**",
  "plugins/review/evals/security-review-*/**",
]);
let holdPaths;
export const loadHoldPaths = () => (holdPaths ??= [...HOLD_PATH_CLASSES.map(([glob]) => glob), ...SCRUTINY_HOLD_PATHS]);

export const changesHoldPath = (raw, globs = loadHoldPaths()) =>
  rawLines(raw).some((line) => line.split("\t").slice(1).some((p) => globs.some((g) => matchesHoldPath(p, g))));

const git = (repo, args, extra = {}) => execFileSync("git", ["-C", repo, ...args], { encoding: "utf8", ...extra }).trim();
const MAX_BLOB = 64 * 1024 * 1024;

export const netRawDiff = (repoDir, baseSha, headSha) =>
  git(repoDir, ["diff-tree", "-r", "--no-renames", "--raw", "--no-abbrev", baseSha, headSha]);

export function readNetChanges(repoDir, baseSha, headSha) {
  return rawLines(netRawDiff(repoDir, baseSha, headSha)).map((line) => {
    const [meta, path] = line.split("\t");
    const [srcMode, dstMode, , dstSha] = meta.slice(1).split(" ");
    if (dstMode === "000000") return { path, mode: srcMode, content: null };
    return { path, mode: dstMode, content: execFileSync("git", ["-C", repoDir, "cat-file", "blob", dstSha], { maxBuffer: MAX_BLOB }) };
  });
}

export async function commitNetTree(changes, { message, baseSha, baseTree, headTree, api }) {
  if (!changes.length) throw new Error("a planned branch changes nothing against the base");
  const entries = [];
  for (const { path, mode, content } of changes) {
    entries.push({ path, mode, type: "blob", sha: content === null ? null : await api.createBlob(Buffer.from(content).toString("base64")) });
  }
  const tree = await api.createTree(baseTree, entries);
  if (tree !== headTree) throw new Error(`the built tree ${tree} is not the planned head's ${headTree}`);
  return api.createCommit(message, tree, [baseSha]);
}
