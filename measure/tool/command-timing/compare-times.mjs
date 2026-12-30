import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import process from "node:process";
import { parseArgs } from "node:util";

const DEFAULTS = new URL("../check-defaults/check-defaults.json", import.meta.url);
const MS_PER_SECOND = 1000;
const SIDES = ["base", "change"];

function median(values) {
  const sorted = values.toSorted((a, b) => a - b);
  const middle = sorted.length >> 1;
  return sorted.length % 2 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2;
}

export function judge(results, { maxSlowdownSeconds, maxSlowdownPercent }) {
  const [base, change] = SIDES.map((side) =>
    results
      .filter(({ parameters }) => parameters.side.value === side)
      .map(({ summary }) => summary.time_wall_clock.median),
  );
  const seconds = median(change.map((time, pair) => time - base[pair]));
  const percent = (seconds / median(base)) * 100;
  return {
    base: median(base),
    change: median(change),
    seconds,
    percent,
    isSlower: seconds > maxSlowdownSeconds && percent > maxSlowdownPercent,
  };
}

function startHyperfine({ command, trees, prepare }, options, stdout) {
  const { status, error, ...output } = spawnSync(
    "hyperfine",
    [
      ...["--runs", "1", "--parameter-list", "side", SIDES.join(",")],
      ...(prepare ? ["--prepare", prepare] : []),
      ...options,
      command,
    ],
    {
      cwd: trees,
      encoding: "utf8",
      stdio: ["ignore", stdout, "inherit"],
      maxBuffer: Number.POSITIVE_INFINITY,
    },
  );
  if (error) throw error;
  return { hasFailed: status !== 0, output: output.stdout };
}

function measure(timing, pairs) {
  const rounds = Array.from({ length: pairs }, (_, index) => index + 1).join(",");
  // Why: the parameter named first changes fastest, so base and change run in turn.
  const inTurn = ["--parameter-list", "round", rounds];
  const { hasFailed, output } = startHyperfine(
    timing,
    [...inTurn, "--style", "none", "--export-json", "-"],
    "pipe",
  );
  if (!hasFailed) return JSON.parse(output).results;
  startHyperfine(timing, ["--show-output"], "inherit");
  throw new Error(
    `'${timing.command}' failed, so it was not timed. Fix: correct what it reports above. Not a fix: leaving the command out.`,
  );
}

function main() {
  const { values, positionals } = parseArgs({
    allowPositionals: true,
    options: {
      trees: { type: "string", default: "." },
      prepare: { type: "string" },
      budget: { type: "string" },
    },
  });
  const [command] = positionals;
  const defaults = JSON.parse(readFileSync(DEFAULTS, "utf8"));
  const limits = defaults.commandTiming;
  const { base, change, seconds, percent, isSlower } = judge(
    measure({ command, ...values }, limits.pairs),
    limits,
  );
  process.stdout.write(
    `${command}: base ${base.toFixed(2)} s, change ${change.toFixed(2)} s, median difference of ${limits.pairs} pairs ${seconds.toFixed(3)} s (${percent.toFixed(1)} %). Limit: ${limits.maxSlowdownSeconds} s and ${limits.maxSlowdownPercent} %.\n`,
  );
  const budget = defaults[values.budget] / MS_PER_SECOND;
  if (change > budget)
    process.stdout.write(`NOTICE: this computer needs more than the ${budget} s budget.\n`);
  if (!isSlower) return;
  process.stderr.write(
    `${command}: this change makes it slower. Fix: find the step that got slower and make it faster. Not a fix: a higher limit in check-defaults.json or leaving a check out.\n`,
  );
  process.exitCode = 1;
}

if (import.meta.main) {
  try {
    main();
  } catch (error) {
    process.stderr.write(`${error.message}\n`);
    process.exitCode = 1;
  }
}
