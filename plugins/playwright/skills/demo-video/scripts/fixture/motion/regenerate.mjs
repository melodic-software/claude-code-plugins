// Records capture/, the real record.mjs output that test_recorded_motion.py reads. Run it after a change to what
// record.mjs writes or to this page, with playwright-core and Chromium available as for record.mjs:
//   node regenerate.mjs [--playwright-core <dir>]
// Three edits keep the sample small and free of local paths: frames with one digest share one file, the page's URL
// loses its directory, and timeline.json has one frame or event a line. The numbers stay as recorded.
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = import.meta.dirname;
const out = path.join(here, 'capture');
const env = { ...process.env, DEMO_WIDTH: '960', DEMO_HEIGHT: '540', DEMO_DSF: '1', DEMO_SLOW: '1' };
const recorder = fileURLToPath(new URL('../../record.mjs', import.meta.url));
const { status } = spawnSync(process.execPath, [recorder, path.join(here, 'replay.mjs'), out, ...process.argv.slice(2)], { env, stdio: 'inherit' });
if (status !== 0) process.exit(status ?? 1);

const file = path.join(out, 'timeline.json');
const timeline = JSON.parse(fs.readFileSync(file, 'utf8'));
const kept = new Map();
for (const frame of timeline.frames) {
  if (kept.has(frame.digest)) fs.rmSync(path.join(out, frame.file));
  else kept.set(frame.digest, frame.file);
  frame.file = kept.get(frame.digest);
}
for (const event of timeline.events) if (event.url) event.url = `file:///${path.basename(new URL(event.url).pathname)}`;
const line = ([key, value]) => {
  const text = Array.isArray(value) ? `[\n${value.map((item) => `  ${JSON.stringify(item)}`).join(',\n')}\n ]` : JSON.stringify(value);
  return ` ${JSON.stringify(key)}: ${text}`;
};
fs.writeFileSync(file, `{\n${Object.entries(timeline).map(line).join(',\n')}\n}\n`);
console.log(`${timeline.frames.length} frames in ${kept.size} files`);
