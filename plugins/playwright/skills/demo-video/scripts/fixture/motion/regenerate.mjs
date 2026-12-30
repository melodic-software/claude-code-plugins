import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = import.meta.dirname;
const out = path.join(here, "capture");
const env = {
  ...process.env,
  DEMO_WIDTH: "960",
  DEMO_HEIGHT: "540",
  DEMO_DSF: "1",
  DEMO_SLOW: "1",
};
const recorder = fileURLToPath(new URL("../../record.mjs", import.meta.url));
const { status } = spawnSync(
  process.execPath,
  [recorder, path.join(here, "replay.mjs"), out, ...process.argv.slice(2)],
  { env, stdio: "inherit" },
);
if (status !== 0) process.exit(status ?? 1);

const file = path.join(out, "timeline.json");
const timeline = JSON.parse(fs.readFileSync(file, "utf8"));

function shareRepeatedFrames({ frames }) {
  const kept = new Map();
  for (const frame of frames) {
    if (kept.has(frame.digest)) fs.rmSync(path.join(out, frame.file));
    else kept.set(frame.digest, frame.file);
    frame.file = kept.get(frame.digest);
  }
  return kept.size;
}

function dropLocalDirectory({ events }) {
  for (const event of events)
    if (event.url) event.url = `file:///${path.basename(new URL(event.url).pathname)}`;
}

function oneItemPerLine(document) {
  const line = ([key, value]) => {
    const text = Array.isArray(value)
      ? `[\n${value.map((item) => `  ${JSON.stringify(item)}`).join(",\n")}\n ]`
      : JSON.stringify(value);
    return ` ${JSON.stringify(key)}: ${text}`;
  };
  return `{\n${Object.entries(document).map(line).join(",\n")}\n}\n`;
}

const files = shareRepeatedFrames(timeline);
dropLocalDirectory(timeline);
fs.writeFileSync(file, oneItemPerLine(timeline));
process.stdout.write(`${timeline.frames.length} frames in ${files} files\n`);
