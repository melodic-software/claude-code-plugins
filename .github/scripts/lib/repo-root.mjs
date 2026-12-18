import { existsSync } from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

export function findRepoRoot(fromUrl = import.meta.url) {
  let dir = path.dirname(fileURLToPath(fromUrl));
  while (!existsSync(path.join(dir, ".claude-plugin", "marketplace.json"))) {
    const parent = path.dirname(dir);
    if (parent === dir) {
      throw new Error(`Could not locate repository root from ${fromUrl}`);
    }
    dir = parent;
  }
  return dir;
}

export const REPO_ROOT = findRepoRoot();
export const REPO_ROOT_URL = pathToFileURL(`${REPO_ROOT}${path.sep}`);
export const repoPath = (...segments) => path.join(REPO_ROOT, ...segments);
export const repoUrl = (relPath) => new URL(relPath, REPO_ROOT_URL);
export const importFromRepo = (relPath) => import(pathToFileURL(repoPath(relPath)).href);
export const ciDepsRequire = () => createRequire(repoPath("scripts/ci-deps/package.json"));
