import fs from "node:fs/promises";

const SPEECH_TERMS_FLAG = "--speech-terms";

/**
 * @param {string[]} argv
 * @returns {Promise<{ ok: true, terms: string[] } | { ok: false, error: string }>}
 */
export async function parseSpeechTerms(argv) {
  const flagIndex = argv.indexOf(SPEECH_TERMS_FLAG);
  if (flagIndex === -1) return { ok: true, terms: [] };
  const file = argv[flagIndex + 1];
  if (!file || file.startsWith("--")) {
    return { ok: false, error: `${SPEECH_TERMS_FLAG} requires a file with one term per line` };
  }
  let text;
  try {
    text = await fs.readFile(file, "utf8");
  } catch (error) {
    const reason = error instanceof Error ? error.message : String(error);
    return { ok: false, error: `${SPEECH_TERMS_FLAG} could not be read: ${reason}` };
  }
  const terms = text
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter(Boolean);
  return { ok: true, terms: [...new Set(terms)] };
}
