// test-scope: lib/publish-gate.mjs lib/package.json lib/references/* lib/references/*/* prompts/loops/*
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { dirname, join, relative, resolve } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

import { MACHINE_PATTERNS } from "./publish-gate.mjs";

const REPO_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const SCANNED_ROOTS = Object.freeze(["lib/references", "prompts/loops"]);

const fleetEntry = MACHINE_PATTERNS.find(([label]) => label === "fleet hostname");
assert.ok(fleetEntry, "lib/publish-gate.mjs MACHINE_PATTERNS must define a 'fleet hostname' rule");
const [, FLEET_HOSTNAME_PATTERN] = fleetEntry;

function walkFiles(dir) {
  const results = [];
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    const fullPath = join(dir, entry.name);
    if (entry.isDirectory()) {
      results.push(...walkFiles(fullPath));
    } else if (entry.isFile()) {
      results.push(fullPath);
    }
  }
  return results;
}

test("lib/references and prompts/loops contain no private fleet hostnames", () => {
  const violations = [];

  for (const relRoot of SCANNED_ROOTS) {
    const absRoot = join(REPO_ROOT, relRoot);
    for (const filePath of walkFiles(absRoot)) {
      const relPath = relative(REPO_ROOT, filePath).replaceAll("\\", "/");
      const lines = readFileSync(filePath, "utf8").split(/\r?\n/);
      for (let i = 0; i < lines.length; i += 1) {
        const match = FLEET_HOSTNAME_PATTERN.exec(lines[i]);
        if (match) {
          violations.push(`${relPath}:${i + 1}: private fleet hostname '${match[0]}'`);
        }
      }
    }
  }

  assert.deepEqual(
    violations,
    [],
    "Tracked reference and loop prompt docs must not expose private fleet hostnames. " +
      "Fix: replace private fleet hostnames with generic placeholders (such as desktop-host or laptop-host) " +
      `and keep Markdown heading anchors synchronized.\n${violations.join("\n")}`,
  );
});
