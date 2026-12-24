import path from "node:path";

/** @typedef {'manual-and-auto' | 'platform-asr'} CaptionClass */

/**
 * @typedef {'manual-en' | 'auto-en' | 'auto-translate-en' | 'platform-asr-en' | 'platform-asr-und'} CaptionRung
 */

/**
 * @typedef {Object} CaptionSelection
 * @property {string} path
 * @property {CaptionRung} rung
 * @property {boolean} isAutoCaption
 * @property {string} [provenanceNote]
 */

export const CAPTION_CLASSES = Object.freeze(
  /** @type {readonly CaptionClass[]} */ (["manual-and-auto", "platform-asr"]),
);

const MANUAL_AND_AUTO_LADDER = /** @type {readonly CaptionRung[]} */ (
  Object.freeze(["manual-en", "auto-en", "auto-translate-en"])
);
const PLATFORM_ASR_LADDER = /** @type {readonly CaptionRung[]} */ (
  Object.freeze(["platform-asr-en", "platform-asr-und"])
);

const TLANG_TRANSLATE_PATTERN = /\.(tlang|translate)/;
const EN_ORIG_PATTERN = /\.en-orig\.vtt$/;
const EN_AUTO_PATTERN = /\.en\.auto\.vtt$/;
const EN_PATTERN = /\.en(?:-[a-z]{2,3})?\.vtt$/;
const AUTO_TRANSLATE_EN_PATTERN = /\.en(?:-[a-z]{2,3})?\.[a-z]{2,3}\.vtt$/;
const PLATFORM_UND_PATTERN = /\.und\.vtt$/;

/**
 * @param {CaptionClass} captionClass
 * @returns {readonly CaptionRung[]}
 */
function ladderForClass(captionClass) {
  switch (captionClass) {
    case "manual-and-auto":
      return MANUAL_AND_AUTO_LADDER;
    case "platform-asr":
      return PLATFORM_ASR_LADDER;
    default:
      throw new TypeError(
        `Unknown captionClass "${captionClass}" (known: ${CAPTION_CLASSES.join(", ")})`,
      );
  }
}

/**
 * @param {string} name
 * @returns {CaptionRung | null}
 */
function classifyManualAndAuto(name) {
  if (TLANG_TRANSLATE_PATTERN.test(name)) {
    return "auto-translate-en";
  }

  if (EN_ORIG_PATTERN.test(name) || EN_AUTO_PATTERN.test(name)) {
    return "auto-en";
  }

  if (EN_PATTERN.test(name) && !name.includes("en-orig")) {
    return "manual-en";
  }

  if (AUTO_TRANSLATE_EN_PATTERN.test(name)) {
    return "auto-translate-en";
  }

  return null;
}

/**
 * @param {string} name
 * @returns {CaptionRung | null}
 */
function classifyPlatformAsr(name) {
  if (EN_PATTERN.test(name)) {
    return "platform-asr-en";
  }
  if (PLATFORM_UND_PATTERN.test(name)) {
    return "platform-asr-und";
  }
  return null;
}

/**
 * @param {string} filePath
 * @param {CaptionClass} [captionClass]
 * @returns {CaptionRung | null}
 */
export function classifyCaptionRung(filePath, captionClass = "manual-and-auto") {
  ladderForClass(captionClass);
  const name = path.basename(filePath).toLowerCase();
  if (!name.endsWith(".vtt")) return null;

  return captionClass === "platform-asr"
    ? classifyPlatformAsr(name)
    : classifyManualAndAuto(name);
}

/**
 * @param {string} filePath
 * @returns {string}
 */
function captionLanguageKey(filePath) {
  return path.basename(filePath).slice(0, -".vtt".length).split(".").pop()?.toLowerCase() ?? "";
}

/**
 * @param {string} filePath
 * @param {CaptionRung | null} rung
 * @param {ReadonlySet<string> | null} manualKeys
 * @returns {CaptionRung | null}
 */
function refineWithManualKeys(filePath, rung, manualKeys) {
  if (rung !== "manual-en" || !manualKeys) return rung;
  const key = captionLanguageKey(filePath);
  if (manualKeys.has(key)) return rung;
  return key === "en" ? "auto-en" : "auto-translate-en";
}

/**
 * @param {string[]} captionPaths
 * @param {CaptionClass} [captionClass]
 * @param {{ manualLanguages?: readonly string[] }} [options]
 * @returns {{ success: true, selection: CaptionSelection } | { success: false, error: string, available: string[] }}
 */
export function selectCaptionFile(
  captionPaths,
  captionClass = "manual-and-auto",
  { manualLanguages } = {},
) {
  const ladder = ladderForClass(captionClass);
  const vttPaths = captionPaths.filter((p) => p.toLowerCase().endsWith(".vtt"));
  const manualKeys =
    manualLanguages && captionClass === "manual-and-auto"
      ? new Set(manualLanguages.map((language) => language.toLowerCase()))
      : null;
  /** @type {Map<CaptionRung, string>} */
  const byRung = new Map();
  /** @type {string | undefined} */
  let autoBareEn;

  for (const filePath of vttPaths) {
    const filenameRung = classifyCaptionRung(filePath, captionClass);
    const rung = refineWithManualKeys(filePath, filenameRung, manualKeys);
    if (filenameRung === "manual-en" && rung === "auto-en") {
      autoBareEn ??= filePath;
    } else if (rung && !byRung.has(rung)) {
      byRung.set(rung, filePath);
    }
  }
  if (autoBareEn && !byRung.has("auto-en")) {
    byRung.set("auto-en", autoBareEn);
  }

  for (const rung of ladder) {
    const match = byRung.get(rung);
    if (!match) continue;
    return {
      success: true,
      selection: {
        path: match,
        rung,
        isAutoCaption: rung !== "manual-en",
        ...(match === autoBareEn && {
          provenanceNote: `${path.basename(match)} is not a manual track in info.json; treated as auto captions`,
        }),
      },
    };
  }

  return {
    success: false,
    error:
      captionClass === "platform-asr"
        ? "No usable captions found (platform-ASR EN → und ladder exhausted)"
        : "No English captions found (manual EN → auto EN → auto-translate EN ladder exhausted)",
    available: vttPaths,
  };
}
