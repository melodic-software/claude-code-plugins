import { TRANSCRIPT_STRATEGIES } from "../adapters/adapter-contract.js";
import { SPEECH_ENGINE_LABELS } from "./speech-engines.js";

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

const MEDIA_MISSING_REASON = "the ASR rung needs the media file, and this run downloaded none";
const ENGINE_MISSING_REASON = `the optional ASR capability (${SPEECH_ENGINE_LABELS}) is not available — install a documented optional prerequisite to enable the ASR rung`;

/**
 * @param {string} asrBlockedReason
 * @returns {TranscriptPlan}
 */
function noTranscriptPlan(asrBlockedReason) {
  return {
    strategy: null,
    degradation: `no captions were selected and ${asrBlockedReason} — digest proceeds without a transcript`,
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
    const blockedReason = asrAvailable ? MEDIA_MISSING_REASON : ENGINE_MISSING_REASON;
    if (captionPresent) {
      const fallback = adapterDefault === "asr" ? "captions" : adapterDefault;
      return {
        strategy: fallback,
        degradation: `transcript strategy "asr" could not run (${blockedReason}); fell back to "${fallback}" over the selected caption`,
      };
    }
    return noTranscriptPlan(blockedReason);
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
  return noTranscriptPlan(mediaAvailable ? ENGINE_MISSING_REASON : MEDIA_MISSING_REASON);
}
