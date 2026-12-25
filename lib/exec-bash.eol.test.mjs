import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import { parseLaunchArgs, stdinGateOpen, stdinStallOpen } from "./exec-bash.mjs";
import { tempDir } from "./test-tmp.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

assert.match(
  parseLaunchArgs(["--skip-unless-eol-work", "", "x.sh"]).error,
  /^usage: --skip-unless-eol-work /,
);
assert.match(
  parseLaunchArgs(["--skip-unless-eol-work", "Write,,Edit", "x.sh"]).error,
  /^usage: --skip-unless-eol-work /,
);
const gates = parseLaunchArgs(["--skip-unless-eol-work", "Write,Edit,MultiEdit", "x.sh"]).gates;
assert.equal(stdinStallOpen(gates), true, "a stalled payload runs the script");

const root = tempDir("exec-bash-eol-");
const home = path.join(root, "home");
mkdirSync(home);
const env = {
  HOME: home,
  XDG_CONFIG_HOME: path.join(home, ".config"),
  GIT_CONFIG_NOSYSTEM: "1",
  GIT_ATTR_NOSYSTEM: "1",
  PATH: "",
};
const ctx = { env, platform: "posix" };

function repo(name, attributes) {
  const dir = path.join(root, name);
  const init = spawnSync("git", ["init", "-q", dir], { encoding: "utf8" });
  assert.equal(init.status, 0, init.stderr);
  if (attributes !== null) writeFileSync(path.join(dir, ".gitattributes"), attributes);
  return dir;
}
function file(dir, name, body) {
  const p = path.join(dir, name);
  mkdirSync(path.dirname(p), { recursive: true });
  writeFileSync(p, body);
  return p;
}
const post = (tool, filePath) =>
  Buffer.from(
    JSON.stringify({
      hook_event_name: "PostToolUse",
      tool_name: tool,
      tool_input: { file_path: filePath },
    }),
  );
const open = (filePath, tool = "Edit", c = ctx) => stdinGateOpen(gates, post(tool, filePath), c);

const lf = repo("lf", "* text=auto eol=lf\n");
const lfA = path.join(lf, "a.txt");
const openEnv = (filePath, envPatch, ctxPatch = {}) =>
  open(filePath, "Edit", { ...ctx, ...ctxPatch, env: { ...env, ...envPatch } });
assert.equal(
  open(file(lf, "a.txt", "one\ntwo\n")),
  false,
  "an LF file under eol=lf starts no bash",
);
assert.equal(
  open(file(lf, "deep/er/b.txt", "one\n")),
  false,
  "a nested LF file under the root's eol=lf starts no bash",
);
assert.equal(
  open(file(lf, "c.txt", "one\r\ntwo\r\n")),
  true,
  "a CRLF file under eol=lf runs the script",
);
assert.equal(open(file(lf, "d.txt", "one\rtwo\n")), true, "a lone CR under eol=lf runs the script");
for (const tool of ["Write", "MultiEdit"])
  assert.equal(open(lfA, tool), false, `${tool} of an LF file`);
assert.equal(
  stdinGateOpen(
    gates,
    Buffer.from(
      JSON.stringify({ tool_name: "Read", tool_input: { file_path: path.join(lf, "c.txt") } }),
    ),
    ctx,
  ),
  false,
  "a Read names no written file",
);
assert.equal(
  stdinGateOpen(gates, Buffer.from("not json"), ctx),
  true,
  "an unparsable payload is left to the script",
);
const batch = (...files) =>
  Buffer.from(
    JSON.stringify({
      tool_calls: files.map((f) => ({ tool_name: "Edit", tool_input: { file_path: f } })),
    }),
  );
assert.equal(
  stdinGateOpen(gates, batch(lfA, path.join(lf, "c.txt")), ctx),
  true,
  "one CRLF file in a batch runs the script",
);
assert.equal(
  stdinGateOpen(gates, batch(lfA, path.join(lf, "deep/er/b.txt")), ctx),
  false,
  "a batch of LF files starts no bash",
);

const crlf = repo("crlf", "*.txt eol=crlf\n");
assert.equal(
  open(file(crlf, "a.txt", "one\r\ntwo\r\n")),
  false,
  "a CRLF file under eol=crlf starts no bash",
);
assert.equal(
  open(file(crlf, "b.txt", "one\ntwo\n")),
  true,
  "an LF file under eol=crlf runs the script",
);
assert.equal(
  open(file(crlf, "c.txt", "one\r\ntwo")),
  true,
  "no final newline: the awk fallback would add one, so the script runs",
);
assert.equal(open(file(crlf, "d.txt", "a\r\n\0b\r\n")), true, "a NUL byte runs the script");

const none = repo("none", null);
assert.equal(
  open(file(none, "a.txt", "one\r\ntwo\n")),
  false,
  "a repository with no eol rule starts no bash for mixed endings",
);
const outside = path.join(root, "loose");
assert.equal(
  open(file(outside, "a.txt", "x\r\n")),
  false,
  "a file in no repository starts no bash",
);

const nested = repo("nested", null);
file(nested, "sub/.gitattributes", "*.bat eol=crlf\n");
assert.equal(
  open(file(nested, "sub/a.txt", "one\n")),
  true,
  "an eol=crlf rule in a subdirectory's .gitattributes counts",
);
assert.equal(
  open(file(nested, "top.txt", "one\r\n")),
  false,
  "a sibling directory's rule does not count",
);

const info = repo("info", null);
file(info, ".git/info/attributes", "* eol=crlf\n");
assert.equal(open(file(info, "a.txt", "one\n")), true, "$GIT_DIR/info/attributes counts");

const glob = repo("glob", null);
assert.equal(open(file(glob, "a.txt", "one\n"), "Edit", ctx), false);
file(home, ".config/git/attributes", "* eol=crlf\n");
assert.equal(open(path.join(glob, "a.txt")), true, "the default global attributes file counts");
assert.equal(
  openEnv(path.join(glob, "a.txt"), {
    HOME: path.join(root, "elsewhere"),
    XDG_CONFIG_HOME: undefined,
  }),
  false,
);
rmSync(path.join(home, ".config/git/attributes"));

const cfg = repo("cfg", null);
const lfFile = file(cfg, "a.txt", "one\n");
assert.equal(open(lfFile), false);
for (const text of [
  "[core]\n\tattributesFile = /x\n",
  "[include]\n\tpath = /x\n",
  '[includeIf "gitdir:/x/"]\n\tpath = /x\n',
]) {
  writeFileSync(path.join(home, ".gitconfig"), text);
  assert.equal(
    open(lfFile),
    true,
    `a global config that may name another attributes file runs the script: ${JSON.stringify(text)}`,
  );
}
writeFileSync(path.join(home, ".gitconfig"), "[user]\n\tname = t\n");
assert.equal(open(lfFile), false);
file(cfg, ".git/config.worktree", "[core]\n\tattributesFile = /x\n");
assert.equal(
  open(lfFile),
  true,
  "a repository config that may name another attributes file runs the script",
);
for (const key of [
  "GIT_DIR",
  "GIT_WORK_TREE",
  "GIT_COMMON_DIR",
  "GIT_ATTR_SOURCE",
  "GIT_CONFIG_COUNT",
  "GIT_CONFIG_PARAMETERS",
]) {
  assert.equal(openEnv(lfA, { [key]: "x" }), true, `${key} set runs the script`);
}
const sys = path.join(root, "system-gitconfig");
writeFileSync(sys, "[core]\n\tattributesFile = /x\n");
const { GIT_CONFIG_NOSYSTEM: _n, ...withSystem } = env;
assert.equal(
  open(lfA, "Edit", { ...ctx, env: { ...withSystem, GIT_CONFIG_SYSTEM: sys } }),
  true,
  "GIT_CONFIG_SYSTEM's file counts",
);
const globalCfg = path.join(root, "global-gitconfig");
writeFileSync(globalCfg, "[include]\n\tpath = /x\n");
assert.equal(
  openEnv(lfA, { GIT_CONFIG_GLOBAL: globalCfg }),
  true,
  "GIT_CONFIG_GLOBAL's file counts",
);
writeFileSync(path.join(home, ".gitconfig"), "[include]\n\tpath = /x\n");
assert.equal(
  openEnv(lfA, { GIT_CONFIG_GLOBAL: "/dev/null" }),
  false,
  "GIT_CONFIG_GLOBAL replaces ~/.gitconfig",
);
writeFileSync(path.join(home, ".gitconfig"), "");

assert.equal(
  openEnv(lfA, { HOME: "/c/Users/t" }, { platform: "win32" }),
  true,
  "on Windows a POSIX-style HOME node cannot read runs the script",
);

const wt = repo("wt-main", null);
spawnSync("git", [
  "-C",
  wt,
  "-c",
  "user.name=t",
  "-c",
  "user.email=t@t",
  "commit",
  "-q",
  "--allow-empty",
  "-m",
  "i",
]);
const linked = path.join(root, "wt-linked");
assert.equal(spawnSync("git", ["-C", wt, "worktree", "add", "-q", linked]).status, 0);
assert.equal(
  open(file(linked, "a.txt", "one\r\n")),
  false,
  "a linked worktree with no rule starts no bash",
);
file(wt, ".git/info/attributes", "* eol=lf\n");
assert.equal(
  open(path.join(linked, "a.txt")),
  true,
  "a linked worktree reads the common directory's info/attributes",
);

assert.equal(
  open(path.join(lf, "missing.txt")),
  true,
  "a path node cannot read is left to the script",
);
assert.equal(open("relative.txt"), true, "a relative path is left to the script");

const launcher = fileURLToPath(new URL("./exec-bash.mjs", import.meta.url));
const sentinel = file(root, "sentinel.sh", "cat >/dev/null\necho started\n");
const run = (filePath) =>
  spawnSync(
    process.execPath,
    [launcher, "--skip-unless-eol-work", "Write,Edit,MultiEdit", sentinel],
    {
      env: { ...env, PATH: process.env.PATH, SystemRoot: process.env.SystemRoot },
      input: post("Edit", filePath),
      encoding: "utf8",
    },
  );
const skipped = run(lfA);
assert.deepEqual(
  [skipped.status, skipped.stdout, skipped.stderr],
  [0, "", ""],
  "the PostToolUse payload for an LF file under eol=lf starts no bash",
);
const reached = run(path.join(lf, "c.txt"));
assert.deepEqual(
  [reached.status, reached.stdout],
  [0, "started\n"],
  `the PostToolUse payload for a CRLF file under eol=lf starts the script: ${reached.stderr}`,
);
