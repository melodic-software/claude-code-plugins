import { fail, ok } from "@melodic-software/video-digestion/shared/result";

import { lookupAdapter } from "../adapters/registry.js";

const REQUIRED_FIELDS = ["videoPlayerSelector", "loginUrl", "authEnvPrefix"];

/**
 * @param {object} platformCfg
 * @param {string} platform
 * @returns {import('../adapters/adapter-contract.js').PipelineResult}
 */
export function validatePlatformConfig(platformCfg, platform) {
  const missing = REQUIRED_FIELDS.filter((f) => !platformCfg[f]);
  if (missing.length > 0) {
    return fail(
      `Platform "${platform}" missing required platformConfig fields: ${missing.join(", ")}`,
      "validate-config",
      null,
      0,
    );
  }
  return ok(platformCfg, "validate-config", null, 0);
}

/**
 * @param {string} platform
 * @returns {Promise<object|null>}
 */
export async function resolveAdapter(platform) {
  return lookupAdapter(platform);
}
