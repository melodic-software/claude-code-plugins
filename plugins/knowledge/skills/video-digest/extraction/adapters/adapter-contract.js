import { CAPTION_CLASSES } from "../acquisition/select-caption.js";

/** @import { CaptionClass, CaptionSelection } from '../acquisition/select-caption.js' */
/** @import { HarvestedLink } from '../harvesting/models.js' */

/** @typedef {'captions'|'captions+repair'|'asr'} TranscriptStrategy */

export class UnsupportedSourceError extends Error {
  /**
   * @param {string} url
   * @param {readonly string[]} supportedHosts
   */
  constructor(url, supportedHosts) {
    super(
      `Unsupported source URL: ${url}. Supported sources: ${supportedHosts.join(", ")}`,
    );
    this.name = "UnsupportedSourceError";
    this.supportedHosts = supportedHosts;
  }
}

export class RetryableSourceError extends Error {
  /**
   * @param {string} message
   * @param {Record<string, unknown>|null} [degradation]
   */
  constructor(message, degradation = null) {
    super(message);
    this.name = "RetryableSourceError";
    this.degradation = degradation;
  }
}

export class FatalSourceError extends Error {
  /** @param {string} message */
  constructor(message) {
    super(message);
    this.name = "FatalSourceError";
  }
}

export class LoginRequiredError extends Error {
  /** @param {string} message */
  constructor(message) {
    super(message);
    this.name = "LoginRequiredError";
  }
}

/**
 * @typedef {Object} SourceErrorPatterns
 * @property {readonly RegExp[]} retryable
 * @property {readonly RegExp[]} fatal
 * @property {readonly RegExp[]} loginRequired
 */

/**
 * @param {SourceErrorPatterns} errorPatterns
 * @param {string} detail
 * @returns {'login-required'|'fatal'|'retryable'|null}
 */
export function classifyErrorDetail(errorPatterns, detail) {
  if (!detail) return null;
  if (errorPatterns.loginRequired.some((pattern) => pattern.test(detail))) {
    return "login-required";
  }
  if (errorPatterns.fatal.some((pattern) => pattern.test(detail))) {
    return "fatal";
  }
  if (errorPatterns.retryable.some((pattern) => pattern.test(detail))) {
    return "retryable";
  }
  return null;
}

/**
 * @typedef {Object} UrlClaim
 * @property {string} sliceKey
 * @property {string} canonicalUrl
 */

/**
 * @typedef {Object} EnqueueDecision
 * @property {boolean} ok
 * @property {string} [key]
 * @property {string} [note]
 * @property {string} [reason]
 */

/**
 * @typedef {Object} SourceMetadata
 * @property {string} id
 * @property {string} title
 * @property {string} description
 * @property {number|null} [durationSec]
 */

/**
 * @param {SourceMetadata} metadata
 * @returns {Record<string, unknown>}
 */
export function sourceMetadataSubset(metadata) {
  return Object.fromEntries(
    Object.entries(metadata).filter(([key]) => key.startsWith("source:")),
  );
}

/**
 * @typedef {Object} SourceEntryResult
 * @property {string} mediaPath
 * @property {string[]} captionPaths
 * @property {string} metadataPath
 * @property {CaptionSelection|null} caption
 */

/**
 * @typedef {Object} AcquisitionEnvelope
 * @property {readonly SourceEntryResult[]} entries
 * @property {SourceMetadata} metadata
 * @property {string} workDir
 * @property {Record<string, unknown>} [acquireMetrics]
 */

/**
 * @param {Object} parts
 * @param {SourceEntryResult[]} parts.entries
 * @param {SourceMetadata} parts.metadata
 * @param {string} parts.workDir
 * @param {Record<string, unknown>} [parts.acquireMetrics]
 * @returns {AcquisitionEnvelope}
 */
export function createAcquisitionEnvelope({ entries, metadata, workDir, acquireMetrics }) {
  if (!Array.isArray(entries)) {
    throw new TypeError("AcquisitionEnvelope.entries must be an array (0..N entries)");
  }
  for (const [index, entry] of entries.entries()) {
    if (!entry || typeof entry !== "object") {
      throw new TypeError(`AcquisitionEnvelope.entries[${index}] must be an object`);
    }
    if (typeof entry.mediaPath !== "string") {
      throw new TypeError(`AcquisitionEnvelope.entries[${index}].mediaPath must be a string`);
    }
    if (!Array.isArray(entry.captionPaths)) {
      throw new TypeError(`AcquisitionEnvelope.entries[${index}].captionPaths must be an array`);
    }
    if (typeof entry.metadataPath !== "string") {
      throw new TypeError(`AcquisitionEnvelope.entries[${index}].metadataPath must be a string`);
    }
  }
  if (!metadata || typeof metadata !== "object") {
    throw new TypeError("AcquisitionEnvelope.metadata must be an object");
  }
  if (typeof workDir !== "string") {
    throw new TypeError("AcquisitionEnvelope.workDir must be a string");
  }
  /** @type {AcquisitionEnvelope} */
  const envelope = {
    entries: Object.freeze(entries.map((entry) => Object.freeze({ ...entry }))),
    metadata,
    workDir,
    ...(acquireMetrics !== undefined ? { acquireMetrics } : {}),
  };
  return Object.freeze(envelope);
}

/**
 * @param {AcquisitionEnvelope} envelope
 * @returns {SourceEntryResult|null}
 */
export function singleEntry(envelope) {
  return envelope.entries.length === 1 ? envelope.entries[0] : null;
}

/**
 * @param {AcquisitionEnvelope} envelope
 * @returns {SourceEntryResult|null}
 */
export function primaryEntry(envelope) {
  const { entries } = envelope;
  return (
    entries.find((entry) => Boolean(entry.mediaPath)) ??
    entries.find((entry) => Boolean(entry.caption)) ??
    entries[0] ??
    null
  );
}

/**
 * @typedef {Object} AcquireOutcome
 * @property {boolean} success
 * @property {AcquisitionEnvelope} [data]
 * @property {string} [error]
 * @property {import('../acquisition/caption-wait.js').CaptionWaitDecision} [captionWait]
 */

/**
 * @typedef {Object} AcquireContext
 * @property {string} workDir
 * @property {'full'|'transcript'} mode
 * @property {string|null} [captionWaitDeadline]
 * @property {import('../lib/time-range.js').TimeRange|null} [timeRange]
 * @property {boolean} [skipCaptionWait]
 * @property {object} [deps]
 */

/**
 * @callback MatchUrlFn
 * @param {string} url
 * @returns {UrlClaim|null}
 */

/**
 * @callback ExtractSliceKeyFn
 * @param {string} url
 * @param {SourceMetadata|null} metadata
 * @returns {string|null}
 */

/**
 * @callback AcquireFn
 * @param {string} url
 * @param {AcquireContext} context
 * @returns {Promise<AcquireOutcome>}
 */

/**
 * @callback HarvestLinksFn
 * @param {SourceMetadata} metadata
 * @returns {HarvestedLink[]}
 */

/**
 * @callback AcceptForEnqueueFn
 * @param {string} url
 * @returns {EnqueueDecision}
 */

/**
 * @typedef {Object} SourceCapabilities
 * @property {boolean} [comments]
 * @property {boolean} [browserCookieFallback]
 * @property {boolean} [mediaOptional]
 * @property {boolean} [timeRange]
 * @property {boolean} [contentClaim]
 */

/**
 * @typedef {Object} SourceAdapter
 * @property {string} id
 * @property {readonly string[]} hosts
 * @property {string|null} extractorArgs
 * @property {string|null} allowedExtractors
 * @property {CaptionClass} captionClass
 * @property {string} [subLangs]
 * @property {boolean} [omitAutoSubs]
 * @property {(detail: string) => boolean} [isMedialessRefusal]
 * @property {SourceErrorPatterns} errorPatterns
 * @property {TranscriptStrategy} transcriptStrategy
 * @property {SourceCapabilities} capabilities
 * @property {MatchUrlFn} matchUrl
 * @property {ExtractSliceKeyFn} extractSliceKey
 * @property {AcquireFn} acquire
 * @property {HarvestLinksFn} harvestLinks
 * @property {AcceptForEnqueueFn} acceptForEnqueue
 */

/** @typedef {SourceAdapter} SourceAdapterSpec */

export const REQUIRED_METHOD_ARITY = Object.freeze({
  matchUrl: 1,
  extractSliceKey: 2,
  acquire: 2,
  harvestLinks: 1,
  acceptForEnqueue: 1,
});

export const REQUIRED_METHODS = Object.freeze(Object.keys(REQUIRED_METHOD_ARITY));

export const TRANSCRIPT_STRATEGIES = Object.freeze(
  /** @type {readonly TranscriptStrategy[]} */ (["captions", "captions+repair", "asr"]),
);
const KNOWN_CAPABILITIES = Object.freeze([
  "comments",
  "browserCookieFallback",
  "mediaOptional",
  "timeRange",
  "contentClaim",
]);
const ERROR_PATTERN_CLASSES = Object.freeze(["retryable", "fatal", "loginRequired"]);
const HOST_KEY_PATTERN = /^[a-z0-9][a-z0-9.-]*$/;
const ADAPTER_ID_PATTERN = /^[a-z][a-z0-9-]*$/;

/**
 * @param {string} hostname
 * @param {string} host
 * @returns {boolean}
 */
export function hostnameMatches(hostname, host) {
  const normalized = hostname.toLowerCase().replace(/\.$/, "");
  return normalized === host || normalized.endsWith(`.${host}`);
}

/**
 * @param {object} spec
 * @returns {string[]}
 */
export function validateAdapter(spec) {
  /** @type {string[]} */
  const violations = [];
  if (!spec || typeof spec !== "object") {
    return ["adapter spec must be an object"];
  }
  const record = /** @type {Record<string, unknown>} */ (spec);

  for (const [method, expected] of Object.entries(REQUIRED_METHOD_ARITY)) {
    const value = record[method];
    if (typeof value !== "function") {
      violations.push(`required method "${method}" is missing or not a function`);
      continue;
    }
    if (value.length !== expected) {
      violations.push(
        `method "${method}" declares ${value.length} parameter(s); the contract requires exactly ${expected} (no defaulted/rest required parameters)`,
      );
    }
  }

  if (typeof record.id !== "string" || !ADAPTER_ID_PATTERN.test(record.id)) {
    violations.push('attribute "id" must be a lowercase slug (e.g. "youtube")');
  }
  if (
    !Array.isArray(record.hosts) ||
    record.hosts.length === 0 ||
    !record.hosts.every(
      (host) => typeof host === "string" && HOST_KEY_PATTERN.test(host),
    )
  ) {
    violations.push(
      'attribute "hosts" must be a non-empty array of lowercase bare hostnames (no scheme, no path)',
    );
  } else if (new Set(record.hosts).size !== record.hosts.length) {
    violations.push('attribute "hosts" must not declare the same host twice');
  }
  for (const attribute of ["extractorArgs", "allowedExtractors"]) {
    const value = record[attribute];
    if (value !== null && (typeof value !== "string" || value.length === 0)) {
      violations.push(`attribute "${attribute}" must be a non-empty string or null`);
    }
  }
  if (!CAPTION_CLASSES.includes(/** @type {CaptionClass} */ (record.captionClass))) {
    violations.push(
      `attribute "captionClass" must be one of: ${CAPTION_CLASSES.join(", ")} (the classes the shared caption ladder consumes)`,
    );
  }
  if (
    !TRANSCRIPT_STRATEGIES.includes(/** @type {TranscriptStrategy} */ (record.transcriptStrategy))
  ) {
    violations.push(
      `attribute "transcriptStrategy" must be one of: ${TRANSCRIPT_STRATEGIES.join(", ")}`,
    );
  }

  const patterns = record.errorPatterns;
  if (!patterns || typeof patterns !== "object") {
    violations.push('attribute "errorPatterns" must be an object');
  } else {
    const patternRecord = /** @type {Record<string, unknown>} */ (patterns);
    for (const cls of ERROR_PATTERN_CLASSES) {
      const list = patternRecord[cls];
      if (!Array.isArray(list) || !list.every((entry) => entry instanceof RegExp)) {
        violations.push(`errorPatterns.${cls} must be an array of RegExp`);
      } else if (list.some((entry) => entry.global || entry.sticky)) {
        violations.push(
          `errorPatterns.${cls} must not use the g or y RegExp flags (stateful lastIndex breaks repeated classification)`,
        );
      }
    }
    for (const key of Object.keys(patternRecord)) {
      if (!ERROR_PATTERN_CLASSES.includes(key)) {
        violations.push(
          `errorPatterns declares unknown class "${key}" (taxonomy is exactly: ${ERROR_PATTERN_CLASSES.join(", ")})`,
        );
      }
    }
  }

  const capabilities = record.capabilities;
  if (!capabilities || typeof capabilities !== "object") {
    violations.push('attribute "capabilities" must be an object (closed by default)');
  } else {
    const capabilityRecord = /** @type {Record<string, unknown>} */ (capabilities);
    for (const [key, value] of Object.entries(capabilityRecord)) {
      if (!KNOWN_CAPABILITIES.includes(key)) {
        violations.push(
          `capabilities declares unknown capability "${key}" (capabilities are closed; known: ${KNOWN_CAPABILITIES.join(", ")})`,
        );
      } else if (typeof value !== "boolean") {
        violations.push(`capability "${key}" must be a boolean`);
      }
    }
    if (Object.is(capabilityRecord.contentClaim, true)) {
      violations.push('capability "contentClaim" is reserved and unimplemented; it must not be declared true');
    }
  }

  return violations;
}

/**
 * @param {SourceAdapterSpec} spec
 * @returns {SourceAdapter}
 */
export function createSourceAdapter(spec) {
  const violations = validateAdapter(spec);
  if (violations.length > 0) {
    throw new Error(
      `Invalid source adapter${spec && typeof spec.id === "string" ? ` "${spec.id}"` : ""}:\n- ${violations.join("\n- ")}`,
    );
  }
  const adapter = {
    ...spec,
    hosts: Object.freeze([...spec.hosts]),
    errorPatterns: Object.freeze({
      retryable: Object.freeze([...spec.errorPatterns.retryable]),
      fatal: Object.freeze([...spec.errorPatterns.fatal]),
      loginRequired: Object.freeze([...spec.errorPatterns.loginRequired]),
    }),
    capabilities: Object.freeze({ ...spec.capabilities }),
  };
  return Object.freeze(adapter);
}
