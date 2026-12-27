import { mkdirSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

export function resolveAuthDir() {
  const claudeConfigDir = process.env.CLAUDE_CONFIG_DIR || join(homedir(), ".claude");
  const base = process.env.CLAUDE_PLUGIN_DATA || join(claudeConfigDir, "course-digest");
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
