import { pluginUrl } from "../plugin-root.mjs";

const { sessionRoot } = await import(pluginUrl("scripts/work-root.mjs").href);

import { resolveEnvWithLegacy } from "./env-compat.js";

/**
 * @returns {string}
 */
export function resolveWorkRoot() {
  return (
    resolveEnvWithLegacy("VIDEO_DIGEST_WORK_ROOT", "YOUTUBE_WORK_ROOT") ||
    sessionRoot(process.cwd(), process.env)
  );
}
