import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import {
  BPS_JQ_SHA256,
  BPS_SEED_ENV,
  bpsSeed,
  bpsSeedPlatform,
  parseLaunchArgs,
  resolveTool,
} from "./exec-bash.mjs";
import { tempDir } from "./test-tmp.mjs";

const here = path.dirname(fileURLToPath(import.meta.url));
const lib = path.join(here, "hook-bash-parse.sh");
const jqProgram = path.join(here, "hook-bash-parse.jq");
const launcher = path.join(here, "exec-bash.mjs");
const payload = (command, tool = "Bash") =>
  Buffer.from(JSON.stringify({ tool_name: tool, tool_input: { command } }));

assert.match(parseLaunchArgs(["--bps-seed", ""]).error, /^usage: --bps-seed /);
assert.deepEqual(parseLaunchArgs(["--bps-seed", lib, "x.sh"]).gates, [
  { flag: "--bps-seed", value: lib },
]);

{
  const on = (set) => (p) => set.includes(p);
  assert.equal(
    resolveTool(
      "shfmt",
      { PATH: ".:bin:/opt/b:/usr/bin" },
      "linux",
      on(["shfmt", "bin/shfmt", "/usr/bin/shfmt"]),
    ),
    "/usr/bin/shfmt",
    "relative entries skipped",
  );
  assert.equal(
    resolveTool(
      "jq",
      { Path: 'C:\\w;"C:\\Tools";.' },
      "win32",
      on(["C:\\Tools\\jq.exe", "jq.exe"]),
    ),
    "C:\\Tools\\jq.exe",
    "win32: .exe in an absolute entry",
  );
  assert.equal(
    resolveTool("jq", { PATH: ".;rel" }, "win32", () => true),
    null,
    "win32: the working directory never supplies jq",
  );
}

const abs = (name) => `/abs/${name}`;
const ok = (stdout) => ({ status: 0, stdout: Buffer.from(stdout) });
const fake = (...results) => {
  const calls = [];
  const run = (cmd, args, opts) => {
    calls.push({ cmd, args, input: String(opts.input) });
    return results.shift();
  };
  return { run, calls };
};
const lsTree = JSON.stringify({
  Type: "File",
  Stmts: [
    {
      Pos: { Offset: 0 },
      End: { Offset: 6 },
      Cmd: {
        Type: "CallExpr",
        Args: [
          {
            Pos: { Offset: 0 },
            End: { Offset: 2 },
            Parts: [{ Type: "Lit", Pos: { Offset: 0 }, End: { Offset: 2 }, Value: "ls" }],
          },
          {
            Pos: { Offset: 3 },
            End: { Offset: 6 },
            Parts: [
              {
                Type: "DblQuoted",
                Parts: [{ Type: "Lit", Pos: { Offset: 4 }, End: { Offset: 5 }, Value: "a" }],
              },
            ],
          },
        ],
      },
    },
  ],
});
{
  const { run, calls } = fake(ok(lsTree));
  assert.deepEqual(bpsSeed(payload('ls "a"'), lib, run, abs), {
    key: 'ls "a"',
    value: "'G' '2' '0' '0' '1' 'L' 'ls' '2' '1' 'L' 'a'",
  });
  assert.equal(calls.length, 1, "shfmt only: the tree becomes the list in process");
  assert.equal(calls[0].cmd, "/abs/shfmt", "shfmt by absolute path");
  assert.deepEqual(calls[0].args, ["-ln", "bash", "--to-json"]);
  assert.equal(calls[0].input, 'ls "a"');
}
const never = () => assert.fail("spawned for a payload it should not seed");
assert.equal(
  bpsSeed(payload("ls x;"), lib, fake(ok("{not json")).run, abs),
  null,
  "unparsable shfmt output",
);
assert.equal(
  bpsSeed(
    payload("ls;"),
    lib,
    fake(
      ok(
        JSON.stringify({ Stmts: [{ Pos: {}, Cmd: { Type: "CallExpr", Args: [] }, Redirs: [{}] }] }),
      ),
    ).run,
    abs,
  ),
  null,
  "a tree outside shfmt's shape seeds nothing",
);
assert.equal(bpsSeed(payload("ls", "Write"), lib, never, abs), null, "another tool");
assert.equal(bpsSeed(payload("echo héllo"), lib, never, abs), null, "non-ASCII");
assert.equal(bpsSeed(payload("echo \0"), lib, never, abs), null, "NUL");
assert.equal(bpsSeed(payload("x".repeat(8193)), lib, never, abs), null, "over the command cap");
assert.equal(bpsSeed(Buffer.from("{not json"), lib, never, abs), null, "malformed payload");
assert.equal(
  bpsSeed(payload("ls"), path.join(here, "no-such-lib.sh"), never, abs),
  null,
  "missing library",
);
{
  const changed = path.join(tempDir("exec-bash-lib-"), "hook-bash-parse.sh");
  writeFileSync(changed, readFileSync(lib));
  assert.equal(
    bpsSeed(payload("ls"), changed, never, abs),
    null,
    "a library without its hook-bash-parse.jq seeds nothing",
  );
  const changedProgram = changed.replace(/\.sh$/, ".jq");
  writeFileSync(changedProgram, ` ${readFileSync(jqProgram, "utf8")}`);
  assert.equal(
    bpsSeed(payload("ls"), changed, never, abs),
    null,
    "a hook-bash-parse.jq that bpsTree does not port seeds nothing",
  );
  writeFileSync(
    changedProgram,
    `# GENERATED from lib/hook-bash-parse.jq\n# edit that file\n${readFileSync(jqProgram, "utf8")}`,
  );
  assert.equal(
    bpsSeed(payload("ls"), changed, fake(ok(lsTree)).run, abs)?.key,
    "ls",
    "a synced copy, with its header, seeds",
  );
}
assert.equal(
  bpsSeed(payload("ls"), lib, fake({ error: new Error("ENOENT") }).run, abs),
  null,
  "shfmt fails to start",
);
assert.equal(
  bpsSeed(payload("ls"), lib, never, (name) => (name === "jq" ? "/abs/jq" : null)),
  null,
  "no shfmt on PATH",
);
assert.equal(
  bpsSeed(payload("ls"), lib, never, (name) => (name === "shfmt" ? "/abs/shfmt" : null)),
  null,
  "no jq on PATH",
);
assert.equal(
  bpsSeed(payload("ls"), lib, fake({ status: 1, stdout: Buffer.from("") }).run, abs),
  null,
  "shfmt refuses",
);
assert.equal(
  bpsSeed(
    payload("ls"),
    lib,
    fake({ status: null, signal: "SIGTERM", error: new Error("ETIMEDOUT") }).run,
    abs,
  ),
  null,
  "timeout",
);
{
  const lit = (v, o) => ({
    Pos: { Offset: o },
    End: { Offset: o + v.length },
    Parts: [{ Type: "Lit", Pos: { Offset: o }, End: { Offset: o + v.length }, Value: v }],
  });
  const wide = (n) =>
    JSON.stringify({
      Stmts: [
        {
          Pos: { Offset: 0 },
          Cmd: { Type: "CallExpr", Args: Array.from({ length: n }, (_, i) => lit("a", i * 2)) },
        },
      ],
    });
  assert.equal(
    bpsSeed(payload("a"), lib, fake(ok(wide(1500))).run, abs)?.value.length,
    24014,
    "a list under the cap seeds",
  );
  assert.equal(
    bpsSeed(payload("a"), lib, fake(ok(wide(1600))).run, abs),
    null,
    "a list over the cap seeds nothing",
  );
}

{
  const plant = tempDir("exec-bash-plant-");
  for (const name of ["shfmt", "shfmt.exe", "jq", "jq.exe"])
    writeFileSync(path.join(plant, name), "#!/bin/sh\necho planted\n", { mode: 0o755 });
  const saved = { cwd: process.cwd(), PATH: process.env.PATH, Path: process.env.Path };
  process.chdir(plant);
  process.env.PATH = `.${path.delimiter}bin`;
  delete process.env.Path;
  try {
    assert.equal(
      bpsSeed(payload("ls"), lib, never),
      null,
      "default resolver: no absolute PATH entry, so nothing is spawned",
    );
    process.env.PATH = path.join(plant, "absent");
    assert.equal(
      bpsSeed(payload("ls"), lib, never),
      null,
      "default resolver: the cwd copies are not a fallback",
    );
  } finally {
    process.chdir(saved.cwd);
    process.env.PATH = saved.PATH;
    if (saved.Path !== undefined) process.env.Path = saved.Path;
  }
}

const has = (tool) => spawnSync(tool, ["--version"]).status === 0;
const bash = spawnSync("bash", ["-c", "true"]).status === 0;
if (has("shfmt") && has("jq") && bash) {
  assert.equal(
    createHash("sha256").update(readFileSync(jqProgram)).digest("hex"),
    BPS_JQ_SHA256,
    "bpsTree ports this hook-bash-parse.jq: port a program change to bpsTree, then update BPS_JQ_SHA256",
  );
  for (const command of [
    "git status",
    "git log -1 && git diff | head -5",
    "cat <<'EOF' >f\nx $y\nEOF",
    "echo a\\",
    "bash -c 'git reset --hard'",
  ]) {
    const want = spawnSync("bash", [
      "-c",
      'source "$1"; hook::_bps_shfmt_to l "$2" && printf %s "$l"',
      "--",
      lib,
      command,
    ]).stdout.toString();
    assert.ok(want.length > 0, `bash parsed ${JSON.stringify(command)}`);
    assert.deepEqual(bpsSeed(payload(command), lib), { key: command, value: want }, command);
  }
  assert.equal(bpsSeed(payload("echo ("), lib), null, "a syntax error seeds nothing");

  const dir = tempDir("exec-bash-seed-");
  const script = path.join(dir, "show.sh");
  writeFileSync(script, 'printf "%s|%s" "${HOOK_BPS_SEED_KEY-unset}" "${#HOOK_BPS_SEED_VAL}"\n');
  const launch = (args, input) =>
    new Promise((resolve) => {
      const child = spawn(process.execPath, [launcher, ...args], {
        env: { ...process.env, [BPS_SEED_ENV[0]]: "forged", [BPS_SEED_ENV[1]]: "forged list" },
      });
      let out = "";
      child.stdout.on("data", (d) => {
        out += d;
      });
      child.on("exit", (code) => resolve({ code, out }));
      child.stdin.end(input);
    });
  const seeded = await launch(["--bps-seed", lib, script], payload("git status"));
  assert.equal(seeded.code, 0);
  if (bpsSeedPlatform(process.platform))
    assert.match(seeded.out, /^git status\|[1-9][0-9]*$/, "the launcher's own pair");
  else
    assert.equal(
      seeded.out,
      "unset|0",
      "off Windows the flag is inert: no pair, the inherited one dropped",
    );
  assert.equal(
    (await launch(["--bps-seed", lib, script], payload("ls", "Write"))).out,
    "unset|0",
    "inherited pair dropped, none set",
  );
  assert.equal(
    (await launch([script], payload("ls"))).out,
    "unset|0",
    "a row without the flag drops an inherited pair too",
  );
} else {
  process.stdout.write("skip: live --bps-seed cases need bash, shfmt and jq on PATH\n");
}
process.stdout.write("ok: exec-bash --bps-seed\n");
