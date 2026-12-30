/**
 * @typedef {Object} PipelineResult
 * @property {boolean} success
 * @property {any} data
 * @property {string|null} error
 * @property {string} operation
 * @property {number} durationMs
 * @property {{ label?: string }|null} [context]
 */

/**
 * @typedef {Object} CourseExtractAdapter
 * @property {(page: import('playwright').Page, platformCfg: object) => Promise<PipelineResult>} extractTranscript
 * @property {(page: import('playwright').Page, platformCfg: object) => Promise<PipelineResult>} extractHlsUrl
 * @property {(page: import('playwright').Page, platformCfg: object) => Promise<PipelineResult>} detectResources
 * @property {(courseUrl: string, platformCfg: object) => string} deriveLandingUrl
 * @property {(course: object, lesson: object, platformCfg: object) => string} buildLessonUrl
 * @property {(page: import('playwright').Page, platformCfg: object) => Promise<void>} [setupSession]
 * @property {(page: import('playwright').Page, platformCfg: object, lesson: object) => Promise<PipelineResult>} [prepareLessonPage]
 * @property {(page: import('playwright').Page, platformCfg: object) => Promise<PipelineResult>} [extractResources]
 * @property {(page: import('playwright').Page, courseUrl: string, platformCfg: object) => Promise<PipelineResult>} [extractMetadata]
 * @property {(input: import('./auth-session.js').AuthSessionInput) => Promise<void>} [authenticate]
 * @property {(page: import('playwright').Page, platformCfg: object) => Promise<PipelineResult>} [preflight]
 * @property {(platformCfg: object) => void} [validateConfig]
 * @property {object} [defaults]
 */

import { fail, ok } from "@melodic-software/video-digestion/shared/result";

import { resolveAdapter, validatePlatformConfig } from "../lib/config.js";

const REQUIRED_METHODS = [
  "extractTranscript",
  "extractHlsUrl",
  "detectResources",
  "deriveLandingUrl",
  "buildLessonUrl",
];

/**
 * @param {object} adapter
 * @param {string} platform
 * @returns {PipelineResult}
 */
export function validateAdapter(adapter, platform) {
  const missing = REQUIRED_METHODS.filter((m) => typeof adapter[m] !== "function");
  if (missing.length > 0) {
    return fail(
      `Adapter "${platform}" missing required methods: ${missing.join(", ")}`,
      "validate-adapter",
      null,
      0,
    );
  }
  return ok(adapter, "validate-adapter", null, 0);
}

/**
 * @param {string} platform
 * @param {object} platformCfg
 * @returns {Promise<PipelineResult>}
 */
export async function createAdapter(platform, platformCfg) {
  const configResult = validatePlatformConfig(platformCfg, platform);
  if (!configResult.success) return configResult;

  const adapterModule = await resolveAdapter(platform);
  if (!adapterModule) {
    return fail(
      `No adapter found for platform "${platform}". Register it in adapters/registry.js`,
      "create-adapter",
      null,
      0,
    );
  }

  const adapterResult = validateAdapter(adapterModule, platform);
  if (!adapterResult.success) return adapterResult;

  return ok(adapterModule, "create-adapter", null, 0);
}
