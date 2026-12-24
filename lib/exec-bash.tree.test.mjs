import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { bpsTree } from "./exec-bash.mjs";

const here = path.dirname(fileURLToPath(import.meta.url));
const program = readFileSync(path.join(here, "hook-bash-parse.sh"), "utf8").match(
  /^HOOK_BPS_JQ='([^']*)'/m,
)[1];

const tool = (name, args, input) => spawnSync(name, args, { input, maxBuffer: 64 << 20 });
const jqVersion = tool("jq", ["--version"]).stdout?.toString() ?? "";
const jqUsable = /^jq-(1\.([7-9]|\d\d)|[2-9]|\d\d)/.test(jqVersion);
if (tool("shfmt", ["--version"]).status !== 0 || !jqUsable) {
  assert.ok(
    !process.env.CI,
    "CI must have shfmt and jq 1.7 or later on PATH for the HOOK_BPS_JQ identity check",
  );
  console.log("skip: exec-bash bps tree needs shfmt and jq 1.7 or later on PATH");
  process.exit(0);
}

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
const reserved =
  "if then else elif fi case esac for select while until do done in function time coproc let declare local export readonly typeset nameref eval exec".split(
    " ",
  );
const odd = [
  "'",
  '"',
  "$",
  ";",
  "&",
  "|",
  "<",
  ">",
  "(",
  ")",
  "{",
  "}",
  "[",
  "]",
  "*",
  "?",
  "~",
  "#",
  "!",
  "\\",
  "`",
  "\n",
];
const randomWord = () => {
  if (rand() < 0.15) return pick(reserved);
  let w = "";
  for (let i = 1 + Math.floor(rand() * 6); i > 0; i--)
    w += rand() < 0.15 ? pick(odd) : pick([..."abxyzAZ09_./:@%+,=-"]);
  return w;
};
const generated = Array.from({ length: 300 }, () =>
  Array.from({ length: 1 + Math.floor(rand() * 5) }, randomWord).join(pick([" ", "\t", "  "])),
);

const branchesTheCorpusMisses = [
  "[[ -f x && $y == z* ]] && rm -rf /tmp/a",
  "[[ $(git rev-parse HEAD) =~ ^[0-9a-f]+$ ]]",
  "let i=i+1 j=2",
  "let 'x = 1 + 2'",
  'for f in a b "$c"; do rm "$f"; done',
  'for f; do echo "$f"; done',
  "for ((i=0;i<3;i++)); do git status; done",
  "case $x in a|b) rm -rf y ;; *) echo no ;; esac",
  'case "$1" in --force) git push --force ;; esac',
  'declare -a arr=(one "two three" $four)',
  'local x=1 y z="$(git status)"',
  "declare -r a b=c",
  "export A=1 B",
  "echo $'a\\nb' $'rm -rf /'",
  "git status &> out.txt",
  "git status &>> out.txt",
  "diff <(git show HEAD:a) <(cat a)",
  "cat < <(git log)",
  "shopt -s extglob; rm !(keep) @(a|b)",
  "echo `cat <<EOF\nrm -rf x\nEOF\n`",
  "cat <<-EOF\n\tx $y\n\tEOF",
  'cat <<"EOF" >f\n$x\nEOF',
  "echo a\\\nb",
  "x=a\\\nb git status",
  "cat <<E\\\nOF\nbody\nEOF",
  "coproc git status",
  "git log | tee >(wc -l) > /dev/null",
  "cat <<'EOF' | while read -r l; do\nbody\nEOF\necho \"$l\"; done",
  "cat <<E | case x in\nbody\nE\nx) sed s/^/y/ ;; esac",
  "cat <<E | while \\\nread -r l; do :; done\nx\nE\necho HIT\nE",
];
const commands = [...corpus, ...branchesTheCorpusMisses, ...generated];
const shfmtTree = (command) =>
  new Promise((resolve, reject) => {
    const child = spawn("shfmt", ["-ln", "bash", "--to-json"], {
      stdio: ["pipe", "pipe", "ignore"],
    });
    const chunks = [];
    child.stdout.on("data", (chunk) => chunks.push(chunk));
    child.on("error", reject);
    child.on("close", (code) =>
      resolve(code === 0 ? Buffer.concat(chunks).toString("utf8") : null),
    );
    child.stdin.end(command);
  });
const trees = Array(commands.length);
let started = 0;
const worker = async () => {
  while (started < commands.length) {
    const i = started++;
    trees[i] = await shfmtTree(commands[i]);
  }
};
await Promise.all(Array.from({ length: 4 }, worker));
const parsed = trees.filter((t) => t !== null);
const out = tool("jq", ["--raw-output0", program], parsed.join("\n"));
assert.equal(out.status, 0, `jq ran HOOK_BPS_JQ over the corpus: ${out.stderr}`);
const wanted = out.stdout.toString("utf8").split("\0");
let next = 0;
for (const [i, tree] of trees.entries()) {
  if (tree === null) continue;
  assert.equal(
    bpsTree(JSON.parse(tree)),
    wanted[next++],
    `bpsTree matches HOOK_BPS_JQ for ${JSON.stringify(commands[i])}`,
  );
}
assert.ok(corpus.length >= 1000, `the corpus holds the suites' commands (${corpus.length})`);
assert.ok(next >= 3000, `shfmt parsed enough of the corpus to compare (${next})`);
console.log(`ok: exec-bash bps tree (${next} commands identical to HOOK_BPS_JQ)`);
