// test-scope: .github/capabilities/upstream-changelog/preflight.ts .github/capabilities/upstream-changelog/npm-latest-release.ts .github/scripts/lib/step-runtime.mjs .github/workflows/upstream-apply-changelog.yml
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";

import { compareSemver, evaluatePreflight, main, parseTrackedVersion } from "./preflight.ts";

const LEDGER = "**Last audited upstream state:** changelog through `2.1.340`\n";

test("parseTrackedVersion extracts semver from ledger line", () => {
  assert.equal(parseTrackedVersion(LEDGER), "2.1.340");
  assert.equal(parseTrackedVersion("no version here"), "");
});

test("compareSemver orders numeric major, minor, and patch segments", () => {
  assert.equal(compareSemver("2.1.341", "2.1.340"), 1);
  assert.equal(compareSemver("2.1.340", "2.1.340"), 0);
  assert.equal(compareSemver("2.1.9", "2.1.10"), -1);
  assert.equal(compareSemver("3.0.0", "2.99.99"), 1);
});

test("evaluatePreflight always proceeds on workflow_dispatch without fetching", async () => {
  let fetched = false;
  const result = await evaluatePreflight(
    { EVENT_NAME: "workflow_dispatch" },
    {
      fetchImpl: async () => {
        fetched = true;
        throw new Error("should not fetch");
      },
    },
  );
  assert.equal(fetched, false);
  assert.deepEqual(result, { proceed: true, message: "" });
});

test("evaluatePreflight skips when npm latest <= tracked and proceeds when > tracked", async () => {
  const mkFetch =
    (version: string): typeof fetch =>
    async () =>
      new Response(JSON.stringify({ version }), { status: 200 });

  const same = await evaluatePreflight(
    { EVENT_NAME: "schedule" },
    { fetchImpl: mkFetch("2.1.340"), readFile: () => LEDGER },
  );
  assert.equal(same.proceed, false);
  assert.match(same.message, /2\.1\.340 <= tracked 2\.1\.340/);

  const newer = await evaluatePreflight(
    { EVENT_NAME: "schedule" },
    { fetchImpl: mkFetch("2.1.341"), readFile: () => LEDGER },
  );
  assert.equal(newer.proceed, true);
  assert.match(newer.message, /2\.1\.341 > tracked 2\.1\.340/);
});

test("evaluatePreflight fails open on fetch error, non-200 status, ledger failure, or unparsable version", async () => {
  const netFail = await evaluatePreflight(
    { EVENT_NAME: "schedule" },
    {
      fetchImpl: async () => {
        throw new Error("boom");
      },
      readFile: () => LEDGER,
    },
  );
  assert.equal(netFail.proceed, true);
  assert.match(netFail.message, /::notice::preflight fetch failed/);

  const httpFail = await evaluatePreflight(
    { EVENT_NAME: "schedule" },
    {
      fetchImpl: async () => new Response("err", { status: 503 }),
      readFile: () => LEDGER,
    },
  );
  assert.equal(httpFail.proceed, true);
  assert.match(httpFail.message, /HTTP 503/);

  const ledgerFail = await evaluatePreflight(
    { EVENT_NAME: "schedule" },
    {
      readFile: () => {
        throw new Error("ENOENT");
      },
    },
  );
  assert.equal(ledgerFail.proceed, true);
  assert.match(ledgerFail.message, /ledger read failed/);

  const badVer = await evaluatePreflight(
    { EVENT_NAME: "schedule" },
    {
      fetchImpl: async () =>
        new Response(JSON.stringify({ version: "2.1.341-beta.1" }), {
          status: 200,
        }),
      readFile: () => LEDGER,
    },
  );
  assert.equal(badVer.proceed, true);
  assert.match(badVer.message, /could not parse versions/);
});

test("main writes proceed output to GITHUB_OUTPUT", async (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "uac-preflight-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const outFile = path.join(dir, "out");
  writeFileSync(outFile, "");
  const code = await main(
    { EVENT_NAME: "schedule", GITHUB_OUTPUT: outFile },
    {
      fetchImpl: async () => new Response(JSON.stringify({ version: "2.1.340" }), { status: 200 }),
      readFile: () => LEDGER,
    },
  );
  assert.equal(code, 0);
  assert.equal(readFileSync(outFile, "utf8"), "proceed=false\n");
});
