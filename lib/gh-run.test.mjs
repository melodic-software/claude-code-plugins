import assert from "node:assert/strict";
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { delimiter, join } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { ghCommand, RateLimited, runGh, seamBash } from "./gh-run.mjs";

const SEAM = fileURLToPath(new URL("./gh-reads.sh", import.meta.url));
const CAPTURED = readFileSync(new URL("./fixtures/gh-reads/200.txt", import.meta.url), "utf8");

function ghIncludeOutput() {
  const split = CAPTURED.indexOf("\n\n");
  const [status, ...headers] = CAPTURED.slice(0, split).split("\n");
  return `${status}\n${headers.map((h) => `${h}\r\n`).join("")}\r\n${CAPTURED.slice(split + 2).replace(/\n$/, "")}`;
}

function stub(body) {
  const dir = mkdtempSync(join(tmpdir(), "gh-run-"));
  mkdirSync(join(dir, "bin"));
  writeFileSync(join(dir, "bin", "gh"), `#!/usr/bin/env bash\nprintf '%s\\n' "$*" >>"${dir}/calls"\n${body}\n`);
  chmodSync(join(dir, "bin", "gh"), 0o755);
  const env = { PATH: `${join(dir, "bin")}${delimiter}${process.env.PATH}`, HOME: dir, XDG_STATE_HOME: join(dir, "state") };
  return { dir, env, calls: () => readFileSync(join(dir, "calls"), "utf8") };
}

test("plain gh unless the read wrapper is reads", () => {
  assert.deepEqual(ghCommand({}), ["gh"]);
  assert.deepEqual(ghCommand({ GHX_READ_WRAPPER: "gh" }), ["gh"]);
  assert.equal(ghCommand({ SOURCE_CONTROL_GH: "reads", PATH: process.env.PATH })[1], SEAM);
});

test("CI keeps plain gh even when reads is set", () => {
  assert.deepEqual(ghCommand({ GHX_READ_WRAPPER: "reads", RUNNER_TEMP: "/tmp/x", PATH: process.env.PATH }), ["gh"]);
});

test("a seam read reaches gh through gh-reads and returns its body", () => {
  const s = stub("");
  writeFileSync(join(s.dir, "answer"), ghIncludeOutput());
  writeFileSync(join(s.dir, "bin", "gh"), `#!/usr/bin/env bash\nprintf '%s\\n' "$*" >>"${s.dir}/calls"\ncat "${s.dir}/answer"\n`);
  const out = runGh(["api", "repos/acme/app/pulls/7"], { env: { ...s.env, GHX_READ_WRAPPER: "reads" } });
  assert.equal(out, "{}");
  assert.equal(s.calls().trim(), "api -i repos/acme/app/pulls/7");
});

test("exit 75 from the seam is RateLimited, with no call sent", () => {
  const s = stub("exit 0");
  mkdirSync(join(s.dir, "state", "source-control"), { recursive: true });
  writeFileSync(join(s.dir, "state", "source-control", "cooldown-core"), `${Math.floor(Date.now() / 1000) + 600} test\n`);
  assert.throws(() => runGh(["api", "repos/acme/app/pulls/7"], { env: { ...s.env, GHX_READ_WRAPPER: "reads" } }), RateLimited);
  assert.throws(() => s.calls(), /ENOENT/);
});

test("plain gh: a rate-limit answer is RateLimited, any other failure an Error naming the call", () => {
  const limited = stub("echo 'gh: API rate limit exceeded (HTTP 403)' >&2; exit 1");
  assert.throws(() => runGh(["api", "x"], { env: limited.env }), RateLimited);
  const broken = stub("echo 'gh: Not Found (HTTP 404)' >&2; exit 1");
  assert.throws(() => runGh(["api", "x"], { env: broken.env }), (e) => !(e instanceof RateLimited) && /gh api x: gh: Not Found/.test(e.message));
});

test("Windows uses Git Bash beside git, never System32's bash", () => {
  const dir = mkdtempSync(join(tmpdir(), "gh-run-win-"));
  mkdirSync(join(dir, "Git", "cmd"), { recursive: true });
  mkdirSync(join(dir, "Git", "bin"));
  writeFileSync(join(dir, "Git", "cmd", "git.exe"), "");
  writeFileSync(join(dir, "Git", "bin", "bash.exe"), "");
  assert.equal(seamBash({ PATH: join(dir, "Git", "cmd") }, "win32"), join(dir, "Git", "bin", "bash.exe"));
  assert.equal(seamBash({ PATH: dir }, "win32"), null);
});
