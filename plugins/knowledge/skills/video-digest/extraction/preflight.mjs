#!/usr/bin/env node
/**
 * Read-only readiness report for /knowledge:video-digest: one plain command, so the skill's
 * pre-computed context and a by-hand rerun are the same call. It probes the node dependencies
 * (in the data directory `--data-dir` names), yt-dlp, ffmpeg, ImageMagick and faster-whisper,
 * prints where setup-deps.mjs would install and how to relocate that, and always exits 0: a
 * missing prerequisite is reported, never a failure, so the report survives to be read.
 *
 * The data directory resolves like run.mjs resolves it (`resolvePluginData`); an unusable
 * value is reported as a line, not thrown.
 *
 * Usage: node preflight.mjs --data-dir <dir> [--asr-python <path>]
 */
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";

import {
  parseYtDlpEjsProbe,
  YT_DLP_EJS_LOCAL_REMEDIATION,
} from "./acquisition/yt-dlp-ejs.js";
import { parseRunArgs, resolvePluginData } from "./lib/run-args.js";

function probe(command, args) {
  const result = spawnSync(command, args, { encoding: "utf8", timeout: 15000 });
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
} else if (!data) {
  lines.push(
    'video-extraction deps: UNKNOWN - the plugin data directory was not passed. Run this script with --data-dir "${CLAUDE_PLUGIN_DATA}" as the skill shows it.',
  );
} else {
  const installed = fs.existsSync(path.join(data, "node_modules", "@melodic", "video-digestion"));
  lines.push(
    installed
      ? "video-extraction deps: installed"
      : "video-extraction deps: MISSING - run setup-deps.mjs (see Prerequisites)",
  );
  lines.push(
    `install target: ${path.join(data, "node_modules")} (relocate by passing a different --data-dir to setup-deps.mjs and run.mjs)`,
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
lines.push(`ffmpeg: ${ffmpeg ?? "MISSING - install ffmpeg (watch action only)"}`);

const magick = probe("magick", ["-version"]);
lines.push(`ImageMagick: ${magick ?? "MISSING - install ImageMagick 7 (watch action only)"}`);

const configuredPython = [asrPython, process.env.CLAUDE_PLUGIN_OPTION_ASR_PYTHON]
  .map((value) => value?.trim())
  .find((value) => value && !value.includes("${"));
const whisper = [configuredPython, "python", "python3", "py"]
  .filter(Boolean)
  .find((python) => probe(python, ["-c", "import faster_whisper"]) !== undefined);
lines.push(
  `faster-whisper: ${whisper ? `available (via ${whisper})` : "not found (optional; the asr transcript rung degrades)"}`,
);

process.stdout.write(`${lines.join("\n")}\n`);
