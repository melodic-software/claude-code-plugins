import { readdirSync } from "node:fs";
import { join } from "node:path";

const SKIP_DIRS = new Set(["node_modules", "dist", "build", "coverage", "out"]);
const MAX_ENTRIES = 20_000;

/** The path of every regular file under root, hidden, dependency and build folders aside. Links are
 * not followed, and the walk stops after a fixed number of entries. */
export function* walkFiles(root) {
  const stack = [root];
  let seen = 0;
  while (stack.length && seen < MAX_ENTRIES) {
    let entries;
    const dir = stack.pop();
    try {
      entries = readdirSync(dir, { withFileTypes: true });
    } catch {
      continue;
    }
    for (const e of entries) {
      if (++seen > MAX_ENTRIES) break;
      const path = join(dir, e.name);
      if (e.isDirectory()) {
        const lower = e.name.toLowerCase();
        if (!lower.startsWith(".") && !SKIP_DIRS.has(lower)) stack.push(path);
      } else if (e.isFile()) yield path;
    }
  }
}
