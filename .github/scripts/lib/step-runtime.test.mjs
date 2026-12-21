import assert from "node:assert/strict";
import { chmodSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";

import { tempDir } from "./github-test-helpers.mjs";
import { appendSummary, formatOutputs, runScript, setOutputs } from "./step-runtime.mjs";

function parseGithubOutputs(raw) {
  const result = {};
  const lines = raw.split("\n");
  for (let i = 0; i < lines.length; i += 1) {
    const line = lines[i];
    if (!line) continue;
    const heredocIdx = line.indexOf("<<");
    const eqIdx = line.indexOf("=");
    if (heredocIdx > 0 && (eqIdx === -1 || heredocIdx < eqIdx)) {
      const key = line.slice(0, heredocIdx);
      const delimiter = line.slice(heredocIdx + 2);
      const body = [];
      for (i += 1; i < lines.length && lines[i] !== delimiter; i += 1) {
        body.push(lines[i]);
      }
      result[key] = body.join("\n");
    } else if (eqIdx > 0) {
      result[line.slice(0, eqIdx)] = line.slice(eqIdx + 1);
    }
  }
  return result;
}

test("setOutputs writes single-line values and skips null/undefined", () => {
  const dir = tempDir("step-runtime-");
  try {
    const outFile = path.join(dir, "output");
    writeFileSync(outFile, "");
    const payload = setOutputs(
      {
        slots: 3,
        proceed: true,
        empty: "",
        skippedUndefined: undefined,
        skippedNull: null,
        "kebab-name": "val=with=equals",
      },
      outFile,
    );
    const written = readFileSync(outFile, "utf8");
    assert.equal(written, payload);
    assert.deepEqual(parseGithubOutputs(written), {
      slots: "3",
      proceed: "true",
      empty: "",
      "kebab-name": "val=with=equals",
    });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("setOutputs encodes multiline values with heredoc delimiters", () => {
  const dir = tempDir("step-runtime-multiline-");
  try {
    const outFile = path.join(dir, "output");
    writeFileSync(outFile, "");
    const multiline = "line one\nline two\nline three";
    const crlf = "alpha\r\nbeta";
    const payload = setOutputs({ body: multiline, windows: crlf, flat: "ok" }, outFile);
    assert.match(payload, /^body<<EOF_[0-9a-f]{16}\nline one\nline two\nline three\nEOF_[0-9a-f]{16}\n/u);
    assert.match(payload, /windows<<EOF_[0-9a-f]{16}\nalpha\r\nbeta\nEOF_[0-9a-f]{16}\n/u);
    assert.match(payload, /\nflat=ok\n$/u);
    const parsed = parseGithubOutputs(readFileSync(outFile, "utf8"));
    assert.equal(parsed.body, multiline);
    assert.equal(parsed.windows, crlf);
    assert.equal(parsed.flat, "ok");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("setOutputs is a safe no-op when GITHUB_OUTPUT is unset or empty", () => {
  const prev = process.env.GITHUB_OUTPUT;
  try {
    delete process.env.GITHUB_OUTPUT;
    assert.equal(setOutputs({ slots: 3 }), "slots=3\n");
    assert.equal(setOutputs({ slots: 3 }, ""), "slots=3\n");
    assert.equal(setOutputs({}), "");
  } finally {
    if (prev === undefined) delete process.env.GITHUB_OUTPUT;
    else process.env.GITHUB_OUTPUT = prev;
  }
});

test("formatOutputs rejects invalid output key names", () => {
  assert.throws(() => formatOutputs({ "bad key": "x" }), /Invalid GitHub output key/);
  assert.throws(() => formatOutputs({ "bad=key": "x" }), /Invalid GitHub output key/);
  assert.throws(() => formatOutputs({ "bad\nkey": "x" }), /Invalid GitHub output key/);
});

test("appendSummary appends markdown, ensures trailing newline, and tolerates unset path", () => {
  const dir = tempDir("step-runtime-summary-");
  const prev = process.env.GITHUB_STEP_SUMMARY;
  try {
    delete process.env.GITHUB_STEP_SUMMARY;
    assert.doesNotThrow(() => appendSummary("ignored when unset"));
    assert.doesNotThrow(() => appendSummary("ignored when empty", ""));

    const summaryFile = path.join(dir, "summary.md");
    writeFileSync(summaryFile, "");
    appendSummary("first line", summaryFile);
    appendSummary("second line\n", summaryFile);
    appendSummary("", summaryFile);
    assert.equal(readFileSync(summaryFile, "utf8"), "first line\nsecond line\n");
  } finally {
    if (prev === undefined) delete process.env.GITHUB_STEP_SUMMARY;
    else process.env.GITHUB_STEP_SUMMARY = prev;
    rmSync(dir, { recursive: true, force: true });
  }
});

test("runScript executes bash scripts with arguments, captures streams, and reports exit status", () => {
  const dir = tempDir("step-runtime-script-");
  try {
    const okScript = path.join(dir, "ok.sh");
    writeFileSync(
      okScript,
      '#!/usr/bin/env bash\nprintf "args=%s|%s\\n" "$1" "$2"\nprintf "err=%s\\n" "$TEST_TAG" >&2\n',
    );
    chmodSync(okScript, 0o755);

    const ok = runScript(okScript, ["one", "two words"], {
      cwd: dir,
      env: { ...process.env, TEST_TAG: "hello" },
    });
    assert.equal(ok.status, 0);
    assert.equal(ok.stdout, "args=one|two words\n");
    assert.equal(ok.stderr, "err=hello\n");

    const failScript = path.join(dir, "fail.sh");
    writeFileSync(failScript, "#!/usr/bin/env bash\necho boom >&2\nexit 7\n");
    chmodSync(failScript, 0o755);

    const failed = runScript(failScript);
    assert.equal(failed.status, 7);
    assert.equal(failed.stderr, "boom\n");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
