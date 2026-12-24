import { spawnSync } from "node:child_process";
import { join } from "node:path";

const DEFAULT_HOME = "docs/conventions";
const SHOWN = 5;

export function sayErrors(layers, say) {
  for (const { name, path, errors } of layers) {
    for (const error of errors.slice(0, SHOWN)) say(error);
    if (errors.length > SHOWN)
      say(`${name}${path ? ` (${path})` : ""}: and ${errors.length - SHOWN} more`);
  }
}

export function conventionHome(root, project) {
  const r = spawnSync("bash", [join(root, "lib/resolve-convention-home.sh"), "--root", project], {
    cwd: root,
    encoding: "utf8",
    timeout: 15_000,
  });
  if (r.status === 0) return { home: r.stdout.trim() };
  if (r.status === 1) return { home: DEFAULT_HOME };
  if (r.status === 4) return { home: null, why: "the repository declined a convention home" };
  if (r.status === 5) return { home: null, why: "no convention home applies to this project" };
  const cause = r.error?.code || r.stderr?.trim().split("\n").at(-1) || `exit ${r.status}`;
  return { home: null, why: `the convention home is unresolved (${cause})` };
}
