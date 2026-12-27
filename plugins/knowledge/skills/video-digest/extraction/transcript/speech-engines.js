import path from "node:path";

/**
 * @typedef {Object} SpeechRequest
 * @property {string} mediaPath
 * @property {readonly string[]} termHints
 */

/**
 * @typedef {Object} SpeechEngine
 * @property {string} label
 * @property {boolean} takesTermHints
 * @property {readonly string[]} probeArgs
 * @property {(request: SpeechRequest) => string[]} transcribeArgs
 */

const scriptPath = (/** @type {string} */ name) => path.join(import.meta.dirname, name);

const VIBEVOICE_SCRIPT = scriptPath("vibevoice_transcribe.py");
const FASTER_WHISPER_SCRIPT = scriptPath("faster_whisper_transcribe.py");

export const FASTER_WHISPER_MODEL = "large-v3";
export const FASTER_WHISPER_BATCH_SIZE = 8;

/**
 * Most accurate first; an interpreter runs the first engine that it can.
 * @type {readonly SpeechEngine[]}
 */
export const SPEECH_ENGINES = Object.freeze([
  {
    label: "VibeVoice",
    takesTermHints: true,
    probeArgs: [VIBEVOICE_SCRIPT, "--probe"],
    transcribeArgs: ({ mediaPath, termHints }) => [
      VIBEVOICE_SCRIPT,
      "--media",
      mediaPath,
      ...(termHints.length > 0 ? [`--terms=${termHints.join(", ")}`] : []),
    ],
  },
  {
    label: "faster-whisper",
    takesTermHints: false,
    probeArgs: ["-c", "import faster_whisper; print(faster_whisper.__version__)"],
    transcribeArgs: ({ mediaPath }) => [
      FASTER_WHISPER_SCRIPT,
      "--media",
      mediaPath,
      "--model",
      FASTER_WHISPER_MODEL,
      "--batch-size",
      String(FASTER_WHISPER_BATCH_SIZE),
    ],
  },
]);

export const SPEECH_ENGINE_LABELS = SPEECH_ENGINES.map((engine) => engine.label).join(" or ");

export const PYTHON_CANDIDATES = Object.freeze(["python", "python3", "py"]);
