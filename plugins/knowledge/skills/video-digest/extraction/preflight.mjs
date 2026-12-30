#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";

import { parseYtDlpEjsProbe, YT_DLP_EJS_LOCAL_REMEDIATION } from "./acquisition/yt-dlp-ejs.js";
import { parseRunArgs, resolvePluginData } from "./lib/run-args.js";
import { PYTHON_CANDIDATES, SPEECH_ENGINES } from "./transcript/speech-engines.js";

const TOOL_TIMEOUT_MS = 15_000;
const SPEECH_ENGINE_TIMEOUT_MS = 60_000;

function probe(command, args, timeout = TOOL_TIMEOUT_MS) {
  const result = spawnSync(command, args, { encoding: "utf8", timeout });
  if (result.error || result.status !== 0) return undefined;
  return (result.stdout || result.stderr).split(/\r?\n/)[0].trim() || "found";
}

function probeYtDlpEjs() {
  const result = spawnSync("yt-dlp", ["--verbose"], { encoding: "utf8", timeout: 15000 });
  if (result.error) {
    return parseYtDlpEjsProbe("");
  }
  return parseYtDlpEjsProbe(`${result.stderr || ""}\n${result.stdout || ""}`);
}

const lines = [];

let data;
let dataProblem;
let asrPython;
try {
  const parsed = parseRunArgs(process.argv.slice(2));
  asrPython = parsed.asrPython;
  data = resolvePluginData(parsed.dataDir, process.env);
} catch (error) {
  dataProblem = error.message;
}

if (dataProblem) {
  lines.push(`video-extraction deps: UNKNOWN - ${dataProblem}`);
} else if (data) {
  const installed = fs.existsSync(
    path.join(data, "node_modules", "@melodic-software", "video-digestion"),
  );
  lines.push(
    installed
      ? "video-extraction deps: installed"
      : "video-extraction deps: MISSING - run setup-deps.mjs (see Prerequisites)",
  );
  lines.push(
    `install target: ${path.join(data, "node_modules")} (relocate by passing a different --data-dir to setup-deps.mjs and run.mjs)`,
  );
} else {
  lines.push(
    'video-extraction deps: UNKNOWN - the plugin data directory was not passed. Run this script with --data-dir "${CLAUDE_PLUGIN_DATA}" as the skill shows it.',
  );
}

const ytDlp = probe("yt-dlp", ["--version"]);
lines.push(`yt-dlp: ${ytDlp ?? "MISSING - install yt-dlp (see Prerequisites)"}`);
if (ytDlp) {
  const ejs = probeYtDlpEjs();
  lines.push(`yt-dlp-ejs: ${ejs.message}`);
} else {
  lines.push(`yt-dlp-ejs: MISSING - ${YT_DLP_EJS_LOCAL_REMEDIATION} (yt-dlp missing)`);
}

const ffmpeg = probe("ffmpeg", ["-version"]);
lines.push(
  `ffmpeg: ${ffmpeg ?? "MISSING - install ffmpeg (watch action and VibeVoice transcripts)"}`,
);

const magick = probe("magick", ["-version"]);
lines.push(`ImageMagick: ${magick ?? "MISSING - install ImageMagick 7 (watch action only)"}`);

const configuredPython = [
  asrPython,
  process.env.CLAUDE_PLUGIN_OPTION_ASR_PYTHON,
  process.env.VIDEO_DIGEST_ASR_PYTHON,
]
  .map((value) => value?.trim())
  .find((value) => value && !value.includes("${"));
for (const engine of SPEECH_ENGINES) {
  const python = [configuredPython, ...PYTHON_CANDIDATES]
    .filter(Boolean)
    .find(
      (candidate) => probe(candidate, engine.probeArgs, SPEECH_ENGINE_TIMEOUT_MS) !== undefined,
    );
  lines.push(
    `${engine.label}: ${python ? `available (via ${python})` : "not found (optional; the asr transcript rung needs one speech engine)"}`,
  );
}

process.stdout.write(`${lines.join("\n")}\n`);
