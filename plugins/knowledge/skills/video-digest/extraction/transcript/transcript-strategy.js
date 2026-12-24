import { TRANSCRIPT_STRATEGIES } from "../adapters/adapter-contract.js";

/** @import { TranscriptStrategy } from '../adapters/adapter-contract.js' */

/**
 * @typedef {Object} TranscriptPlan
 * @property {TranscriptStrategy|null} strategy
 * @property {string|null} degradation
 */

/**
 * @param {unknown} value
 * @returns {value is TranscriptStrategy}
 */
export function isTranscriptStrategy(value) {
  return (
    typeof value === "string" &&
    TRANSCRIPT_STRATEGIES.includes(/** @type {TranscriptStrategy} */ (value))
  );
}

/**
 * @param {string[]} argv
 * @returns {{ ok: true, override: TranscriptStrategy|null } | { ok: false, error: string }}
 */
export function parseTranscriptStrategyOverride(argv) {
  const flagIndex = argv.indexOf("--transcript-strategy");
  if (flagIndex === -1) {
    return { ok: true, override: null };
  }
  const value = argv[flagIndex + 1];
  if (!value || !isTranscriptStrategy(value)) {
    return {
      ok: false,
      error: `--transcript-strategy requires one of: ${TRANSCRIPT_STRATEGIES.join(", ")}`,
    };
  }
  return { ok: true, override: value };
}

/**
 * @param {boolean} mediaAvailable
 * @returns {string}
 */
function asrBlockedReason(mediaAvailable) {
  if (!mediaAvailable) {
    return "the ASR rung needs the media file, which this mode did not download (run the watch action for an ASR transcript)";
  }
  return "the optional ASR capability (faster-whisper) is not installed — install the documented optional prerequisite to enable the ASR rung";
}

/**
 * @param {boolean} mediaAvailable
 * @returns {TranscriptPlan}
 */
function noTranscriptPlan(mediaAvailable) {
  return {
    strategy: null,
    degradation: `no captions were selected and ${asrBlockedReason(mediaAvailable)} — digest proceeds without a transcript`,
  };
}

/**
 * @param {Object} inputs
 * @param {TranscriptStrategy} inputs.adapterDefault
 * @param {TranscriptStrategy|null} [inputs.override]
 * @param {boolean} inputs.captionPresent
 * @param {boolean} inputs.mediaAvailable
 * @param {boolean} inputs.asrAvailable
 * @returns {TranscriptPlan}
 */
export function resolveTranscriptStrategy({
  adapterDefault,
  override = null,
  captionPresent,
  mediaAvailable,
  asrAvailable,
}) {
  if (!isTranscriptStrategy(adapterDefault)) {
    throw new TypeError(
      `adapterDefault must be one of: ${TRANSCRIPT_STRATEGIES.join(", ")} (got ${JSON.stringify(adapterDefault)})`,
    );
  }
  if (override !== null && !isTranscriptStrategy(override)) {
    throw new TypeError(
      `override must be null or one of: ${TRANSCRIPT_STRATEGIES.join(", ")} (got ${JSON.stringify(override)})`,
    );
  }
  const requested = override ?? adapterDefault;
  const asrRunnable = asrAvailable && mediaAvailable;

  if (requested === "asr") {
    if (asrRunnable) {
      return { strategy: "asr", degradation: null };
    }
    if (captionPresent) {
      const fallback = adapterDefault === "asr" ? "captions" : adapterDefault;
      return {
        strategy: fallback,
        degradation: `transcript strategy "asr" could not run (${asrBlockedReason(mediaAvailable)}); fell back to "${fallback}" over the selected caption`,
      };
    }
    return noTranscriptPlan(mediaAvailable);
  }

  if (captionPresent) {
    return { strategy: requested, degradation: null };
  }

  if (override !== null) {
    return {
      strategy: null,
      degradation: `transcript strategy "${override}" was explicitly requested but no captions were selected — digest proceeds without a transcript`,
    };
  }

  if (asrRunnable) {
    return { strategy: "asr", degradation: null };
  }
  return noTranscriptPlan(mediaAvailable);
}
