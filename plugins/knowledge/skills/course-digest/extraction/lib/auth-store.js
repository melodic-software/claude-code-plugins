import { mkdirSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

export function resolveAuthDir() {
  const base = process.env.CLAUDE_PLUGIN_DATA || join(homedir(), ".claude", "course-digest");
  const dir = join(base, "auth");
  mkdirSync(dir, { recursive: true });
  return dir;
}

/**
 * @param {string} platform
 * @returns {string}
 */
export function resolveAuthStatePath(platform) {
  const safe = String(platform).replace(/[^a-z0-9_-]/gi, "-");
  return join(resolveAuthDir(), `${safe}.auth-state.json`);
}
