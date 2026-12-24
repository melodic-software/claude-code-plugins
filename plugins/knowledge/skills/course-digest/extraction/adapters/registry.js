import * as dometrain from "./dometrain.js";
import * as teachable from "./teachable.js";

export const PLATFORM_ADAPTERS = Object.freeze({ dometrain, teachable });

/**
 * @param {string} platform
 * @returns {object|null}
 */
export function lookupAdapter(platform) {
  return Object.hasOwn(PLATFORM_ADAPTERS, platform) ? PLATFORM_ADAPTERS[platform] : null;
}
