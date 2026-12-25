// test-scope: plugins/testing/evals/tv-gateway-charge-once/* lib/publish-gate.mjs

import assert from "node:assert/strict";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

const gateAbove = (dir) => {
  const gate = join(dir, "lib/publish-gate.mjs");
  return existsSync(gate) || dir === dirname(dir) ? gate : gateAbove(dirname(dir));
};
const { HIDDEN, scanLeak } = await import(pathToFileURL(gateAbove(import.meta.dirname)).href);

const CASE = fileURLToPath(new URL("../evals/tv-gateway-charge-once/", import.meta.url));
const files = (dir) =>
  readdirSync(dir, { withFileTypes: true }).flatMap((entry) =>
    entry.isDirectory() ? files(join(dir, entry.name)) : [join(dir, entry.name)],
  );

const escapeLikeReportHtml = (text) =>
  text
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&apos;");
const renderings = (line) =>
  [line, escapeLikeReportHtml(line)].map((text) => Buffer.from(`<pre class="evidence">${text}`));

test("no line of the gateway case blocks the eval upload once report.html quotes it, escaped or not", () => {
  for (const file of files(CASE)) {
    readFileSync(file, "utf8")
      .split("\n")
      .forEach((line, i) => {
        for (const report of renderings(line))
          assert.equal(scanLeak(report).block, undefined, `${file}:${i + 1}`);
      });
  }
});

test("the charge assertion with a credential keyword and a quoted card id still blocks in the report", () => {
  const keyword = ["to", "ken"].join("");
  const line = `gateway.charge.assert_called_once_with(amount=4200, ${keyword}="card_visa")`;
  for (const report of renderings(line))
    assert.deepEqual(scanLeak(report), { block: HIDDEN, credential: false });
});

test("a credential-format value in the report still blocks as a credential", () => {
  const line = `GH_TOKEN="${["gh", "p_"].join("")}${"a1B2".repeat(9)}"`;
  for (const report of renderings(line))
    assert.deepEqual(scanLeak(report), { block: "GitHub token", credential: true });
});
