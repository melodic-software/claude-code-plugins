import { readFileSync, writeFileSync } from "node:fs";
import process from "node:process";

const [timing, pairs] = process.argv.slice(2);
const change = (file, find, put) =>
  writeFileSync(file, readFileSync(file, "utf8").replace(find, put));
change(`${timing}/../check-defaults/check-defaults.json`, /"pairs": \d+/u, `"pairs": ${pairs}`);
change(
  `${timing}/compare-times.mjs`,
  "  return JSON.parse(stdout).results;",
  `  const raw = JSON.parse(stdout).results.map((r) => r.summary.time_wall_clock.median.toFixed(3));
  process.stdout.write(\`RAW \${JSON.stringify(raw.map(Number))}\\n\`);
  return JSON.parse(stdout).results;`,
);
