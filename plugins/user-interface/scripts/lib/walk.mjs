import { readdirSync } from "node:fs";
import { join } from "node:path";

const SKIP_DIRS = new Set(["node_modules", "dist", "build", "coverage", "out", "obj"]);
const PROJECT_FILE = /\.(?:cs|fs|vb)proj$/i;
const MAX_ENTRIES = 20_000;

const entriesOf = (dir) => {
  try {
    return readdirSync(dir, { withFileTypes: true });
  } catch {
    return [];
  }
};

const isSkipped = (name, inDotnetProject) =>
  name.startsWith(".") || SKIP_DIRS.has(name) || (inDotnetProject && name === "bin");

export function* walkFiles(root, { limit = MAX_ENTRIES, onLimit = () => {} } = {}) {
  const stack = [root];
  let seen = 0;
  while (stack.length) {
    const dir = stack.pop();
    const entries = entriesOf(dir);
    const dotnet = entries.some((e) => PROJECT_FILE.test(e.name));
    for (const e of entries) {
      if (++seen > limit) return onLimit();
      const path = join(dir, e.name);
      if (e.isFile()) yield path;
      else if (e.isDirectory() && !isSkipped(e.name.toLowerCase(), dotnet)) stack.push(path);
    }
  }
}
