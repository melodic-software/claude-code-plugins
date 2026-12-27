import { hostnameMatches, UnsupportedSourceError } from "./adapter-contract.js";
import * as xModule from "./x.js";
import * as youtubeModule from "./youtube.js";

/** @import { AcquireOutcome, SourceAdapter } from './adapter-contract.js' */

/** @type {Readonly<Record<string, typeof youtubeModule | typeof xModule>>} */
export const SOURCE_MODULES = Object.freeze({
  "youtube.com": youtubeModule,
  "youtu.be": youtubeModule,
  "x.com": xModule,
  "twitter.com": xModule,
});

for (const [host, module] of Object.entries(SOURCE_MODULES)) {
  if (!module.adapter.hosts.includes(host)) {
    throw new Error(
      `Registry key "${host}" is not declared in adapter "${module.adapter.id}" hosts [${module.adapter.hosts.join(", ")}]`,
    );
  }
}
for (const module of new Set(Object.values(SOURCE_MODULES))) {
  for (const host of module.adapter.hosts) {
    if (SOURCE_MODULES[host] !== module) {
      throw new Error(
        `Adapter "${module.adapter.id}" declares host "${host}" but the registry does not map it`,
      );
    }
  }
}

/**
 * @returns {readonly string[]}
 */
export function supportedHosts() {
  return Object.keys(SOURCE_MODULES);
}

/**
 * @returns {readonly SourceAdapter[]}
 */
export function sourceAdapters() {
  return [...new Set(Object.values(SOURCE_MODULES))].map((module) => module.adapter);
}

/**
 * @param {string} url
 * @returns {SourceAdapter}
 */
export function resolveSourceAdapter(url) {
  /** @type {URL} */
  let parsed;
  try {
    parsed = new URL(url);
  } catch {
    throw new UnsupportedSourceError(url, supportedHosts());
  }

  for (const [host, module] of Object.entries(SOURCE_MODULES)) {
    if (hostnameMatches(parsed.hostname, host)) {
      return module.adapter;
    }
  }
  throw new UnsupportedSourceError(url, supportedHosts());
}

/**
 * @param {string} url
 * @param {{workDir: string, mode: 'full'|'audio-only'|'transcript', captionWaitDeadline?: string|null, timeRange?: import('../lib/time-range.js').TimeRange|null, skipCaptionWait?: boolean}} options
 * @param {object} [deps]
 * @returns {Promise<AcquireOutcome>}
 */
export async function acquireMedia(
  url,
  { workDir, mode, captionWaitDeadline = null, timeRange = null, skipCaptionWait = false },
  deps = {},
) {
  const adapter = resolveSourceAdapter(url);
  const claim = adapter.matchUrl(url);
  if (!claim) {
    throw new UnsupportedSourceError(url, supportedHosts());
  }
  if (timeRange && !adapter.capabilities.timeRange) {
    throw new Error(`${adapter.id} acquisition does not support a time range`);
  }
  return adapter.acquire(claim.canonicalUrl, {
    workDir,
    mode,
    captionWaitDeadline,
    ...(timeRange ? { timeRange } : {}),
    ...(skipCaptionWait ? { skipCaptionWait } : {}),
    deps,
  });
}
