import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { bpsTree } from "./exec-bash.mjs";

const here = path.dirname(fileURLToPath(import.meta.url));
const program = readFileSync(path.join(here, "hook-utils.sh"), "utf8").match(/^HOOK_BPS_JQ='([^']*)'/m)[1];

const tool = (name, args, input) => spawnSync(name, args, { input, maxBuffer: 64 << 20 });
const jqVersion = tool("jq", ["--version"]).stdout?.toString() ?? "";
const jqUsable = /^jq-(1\.([7-9]|\d\d)|[2-9]|\d\d)/.test(jqVersion);
if (tool("shfmt", ["--version"]).status !== 0 || !jqUsable) {
  assert.ok(!process.env.CI, "CI must have shfmt and jq 1.7 or later on PATH for the HOOK_BPS_JQ identity check");
  console.log("skip: exec-bash bps tree needs shfmt and jq 1.7 or later on PATH");
  process.exit(0);
}

// The corpus is every command the guardrails suites handed shfmt, recorded from those suites' runs.
const corpus = readFileSync(path.join(here, "fixtures", "bps-corpus.jsonl"), "utf8")
  .split("\n")
  .filter(Boolean)
  .map((line) => JSON.parse(line));
let seed = 20556;
const rand = () => {
  seed = (seed * 1103515245 + 12345) % 2147483648;
  return seed / 2147483648;
};
const pick = (a) => a[Math.floor(rand() * a.length)];
const reserved = "if then else elif fi case esac for select while until do done in function time coproc let declare local export readonly typeset nameref eval exec".split(" ");
const odd = ["'", '"', "$", ";", "&", "|", "<", ">", "(", ")", "{", "}", "[", "]", "*", "?", "~", "#", "!", "\\", "`", "\n"];
const randomWord = () => {
  if (rand() < 0.15) return pick(reserved);
  let w = "";
  for (let i = 1 + Math.floor(rand() * 6); i > 0; i--) w += rand() < 0.15 ? pick(odd) : pick([..."abxyzAZ09_./:@%+,=-"]);
  return w;
};
const generated = Array.from({ length: 300 }, () => Array.from({ length: 1 + Math.floor(rand() * 5) }, randomWord).join(pick([" ", "\t", "  "])));

const commands = [...corpus, ...generated];
const trees = commands.map((command) => {
  const json = tool("shfmt", ["-ln", "bash", "--to-json"], command);
  return json.status === 0 ? json.stdout.toString("utf8") : null;
});
const parsed = trees.filter((t) => t !== null);
const out = tool("jq", ["--raw-output0", program], parsed.join("\n"));
assert.equal(out.status, 0, `jq ran HOOK_BPS_JQ over the corpus: ${out.stderr}`);
const wanted = out.stdout.toString("utf8").split("\0");
let next = 0;
for (const [i, tree] of trees.entries()) {
  if (tree === null) continue;
  assert.equal(bpsTree(JSON.parse(tree)), wanted[next++], `bpsTree matches HOOK_BPS_JQ for ${JSON.stringify(commands[i])}`);
}
assert.ok(corpus.length >= 1000, `the corpus holds the suites' commands (${corpus.length})`);
assert.ok(next >= 3000, `shfmt parsed enough of the corpus to compare (${next})`);
console.log(`ok: exec-bash bps tree (${next} commands identical to HOOK_BPS_JQ)`);
