import { existsSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

function findRepoRoot(fromUrl = import.meta.url) {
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
export const repoPath = (...segments) => path.join(REPO_ROOT, ...segments);
