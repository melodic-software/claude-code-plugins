import assert from "node:assert/strict";
import { chmodSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { delimiter, join, relative } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

import {
  ghCommand,
  ghxBin,
  RateLimited,
  runGh,
  seamBash,
  seamGhxBin,
  seamPath,
} from "./gh-run.mjs";
import { tempDir } from "./test-tmp.mjs";

const SEAM = fileURLToPath(new URL("./gh-reads.sh", import.meta.url));
const CAPTURED = readFileSync(new URL("./fixtures/gh-reads/200.txt", import.meta.url), "utf8");

function ghIncludeOutput() {
  const split = CAPTURED.indexOf("\n\n");
  const [status, ...headers] = CAPTURED.slice(0, split).split("\n");
  return `${status}\n${headers.map((h) => `${h}\r\n`).join("")}\r\n${CAPTURED.slice(split + 2).replace(/\n$/, "")}`;
}

function stub(body) {
  const dir = tempDir("gh-run-");
  mkdirSync(join(dir, "bin"));
  writeFileSync(
    join(dir, "bin", "gh"),
    `#!/usr/bin/env bash\nprintf '%s\\n' "$*" >>"${dir}/calls"\n${body}\n`,
  );
  chmodSync(join(dir, "bin", "gh"), 0o755);
  const env = {
    PATH: `${join(dir, "bin")}${delimiter}${process.env.PATH}`,
    HOME: dir,
    XDG_STATE_HOME: join(dir, "state"),
  };
  return { dir, env, calls: () => readFileSync(join(dir, "calls"), "utf8") };
}

test("every call goes through gh-reads outside CI", () => {
  assert.equal(ghCommand({ PATH: process.env.PATH })[1], SEAM);
});

test("CI runs the CLI directly, the one GHX_BIN names or gh", () => {
  assert.deepEqual(ghCommand({ RUNNER_TEMP: "/tmp/x", PATH: process.env.PATH }), ["gh"]);
  assert.deepEqual(ghCommand({ RUNNER_TEMP: "/tmp/x", GHX_BIN: "ghx-cli" }), ["ghx-cli"]);
});

test("a seam read reaches gh through gh-reads and returns its body", () => {
  const s = stub('cat "${0%/*}/../answer"');
  writeFileSync(join(s.dir, "answer"), ghIncludeOutput());
  const out = runGh(["api", "repos/acme/app/pulls/7"], { env: s.env });
  assert.equal(out, "{}");
  assert.equal(s.calls().trim(), "api -i repos/acme/app/pulls/7");
});

test("exit 75 from the seam is RateLimited, with no call sent", () => {
  const s = stub("exit 0");
  mkdirSync(join(s.dir, "state", "source-control"), { recursive: true });
  writeFileSync(
    join(s.dir, "state", "source-control", "cooldown-core"),
    `${Math.floor(Date.now() / 1000) + 600} test\n`,
  );
  assert.throws(() => runGh(["api", "repos/acme/app/pulls/7"], { env: s.env }), RateLimited);
  assert.throws(() => s.calls(), /ENOENT/);
});

test("plain gh: a rate-limit answer is RateLimited, any other failure an Error naming the call", () => {
  const limited = stub("echo 'gh: API rate limit exceeded (HTTP 403)' >&2; exit 1");
  assert.throws(
    () => runGh(["api", "x"], { env: { ...limited.env, RUNNER_TEMP: limited.dir } }),
    RateLimited,
  );
  const broken = stub("echo 'gh: Not Found (HTTP 404)' >&2; exit 1");
  assert.throws(
    () => runGh(["api", "x"], { env: { ...broken.env, RUNNER_TEMP: broken.dir } }),
    (e) => !(e instanceof RateLimited) && /gh api x: gh: Not Found/.test(e.message),
  );
});

test("Windows uses Git Bash beside git, never System32's bash", () => {
  const dir = tempDir("gh-run-win-");
  mkdirSync(join(dir, "Git", "cmd"), { recursive: true });
  mkdirSync(join(dir, "Git", "bin"));
  writeFileSync(join(dir, "Git", "cmd", "git.exe"), "");
  writeFileSync(join(dir, "Git", "bin", "bash.exe"), "");
  assert.equal(
    seamBash({ PATH: join(dir, "Git", "cmd") }, "win32"),
    join(dir, "Git", "bin", "bash.exe"),
  );
  assert.equal(seamBash({ PATH: dir }, "win32"), null);
});

test("with no bash on PATH, the CLI runs directly", () => {
  assert.deepEqual(ghCommand({ PATH: tempDir("gh-run-nobash-") }), ["gh"]);
});

test("a relative GHX_BIN gets the starting directory in front, so a cwd option keeps it", () => {
  const s = stub("echo ok");
  const rel = relative(process.cwd(), join(s.dir, "bin", "gh"));
  assert.ok(ghxBin({ GHX_BIN: rel }).startsWith(process.cwd()));
  assert.equal(
    runGh(["api", "x"], {
      cwd: tempDir("gh-run-cwd-"),
      env: { ...s.env, RUNNER_TEMP: s.dir, GHX_BIN: rel },
    }).trim(),
    "ok",
  );
});

test("GHX_BIN follows lib/gh.sh: a bare name or a rooted path stays as given", () => {
  for (const bin of ["ghx-cli", "/opt/current/../bin/ghx"])
    assert.equal(ghxBin({ GHX_BIN: bin }, "linux", "/w"), bin);
  for (const bin of ["C:\\tools\\ghx.exe", "/c/tools/ghx", "\\\\host\\share\\ghx.exe"])
    assert.equal(ghxBin({ GHX_BIN: bin }, "win32", "D:\\w"), bin);
  assert.equal(ghxBin({ GHX_BIN: "tools/ghx" }, "linux", "/w"), "/w/tools/ghx");
  assert.equal(ghxBin({ GHX_BIN: "tools\\ghx.exe" }, "win32", "D:\\w"), "D:\\w\\tools\\ghx.exe");
  assert.equal(ghxBin({ GHX_BIN: "\\tools\\ghx.exe" }, "win32", "D:\\w"), "D:\\tools\\ghx.exe");
  assert.equal(
    ghxBin({ GHX_BIN: "\\tools\\ghx.exe" }, "win32", "\\\\host\\share\\w"),
    "\\\\host\\share\\tools\\ghx.exe",
  );
});

test("the seam gets GHX_BIN and its own path with forward slashes on Windows, where Git Bash splits paths only at /", () => {
  assert.equal(seamGhxBin({ GHX_BIN: "tools\\ghx.exe" }, "win32", "D:\\w"), "D:/w/tools/ghx.exe");
  assert.equal(seamGhxBin({ GHX_BIN: "/c/tools/ghx" }, "win32", "D:\\w"), "/c/tools/ghx");
  assert.equal(seamGhxBin({ GHX_BIN: "/opt/ghx" }, "linux"), "/opt/ghx");
  assert.equal(seamPath("C:\\repo\\lib\\gh-reads.sh", "win32"), "C:/repo/lib/gh-reads.sh");
});
