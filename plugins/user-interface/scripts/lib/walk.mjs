import { readdirSync } from "node:fs";
import { join } from "node:path";

const SKIP_DIRS = new Set(["node_modules", "dist", "build", "coverage", "out", "obj"]);
const PROJECT_FILE = /\.(?:cs|fs|vb)proj$/i;
const MAX_ENTRIES = 20_000;

/** The path of every regular file under root, hidden, dependency and build folders aside. `bin`
 * is one beside a .NET project file. Links are not followed. The walk stops after `limit` entries and
 * calls `onLimit` when any are left. */
export function* walkFiles(root, { limit = MAX_ENTRIES, onLimit = () => {} } = {}) {
  const stack = [root];
  let seen = 0;
  while (stack.length) {
    let entries;
    const dir = stack.pop();
    try {
      entries = readdirSync(dir, { withFileTypes: true });
    } catch {
      continue;
    }
    const dotnet = entries.some((e) => PROJECT_FILE.test(e.name));
    for (const e of entries) {
      if (++seen > limit) return onLimit();
      const path = join(dir, e.name);
      if (e.isDirectory()) {
        const lower = e.name.toLowerCase();
        if (!lower.startsWith(".") && !SKIP_DIRS.has(lower) && !(dotnet && lower === "bin")) stack.push(path);
      } else if (e.isFile()) yield path;
    }
  }
}
