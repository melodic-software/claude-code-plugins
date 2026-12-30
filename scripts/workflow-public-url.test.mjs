// test-scope: plugins/discovery/workflows/research-sweep.js plugins/knowledge/workflows/docpage-digest-batch.js plugins/multi-agent/workflows/drift-audit.js plugins/multi-agent/workflows/registry-audit.js
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const FILES = [
  "plugins/discovery/workflows/research-sweep.js",
  "plugins/knowledge/workflows/docpage-digest-batch.js",
  "plugins/multi-agent/workflows/drift-audit.js",
  "plugins/multi-agent/workflows/registry-audit.js",
];

// Why: a workflow script runs as the body of a function, so it cannot import the check.
const checkOf = (file) => {
  const block = /^const PRIVATE_NAME = [\s\S]*?^function isPublicUrl\(u\) \{\n[\s\S]*?^\}$/m.exec(
    readFileSync(join(root, file), "utf8"),
  );
  assert.ok(block, file + ": the check for public addresses is missing");
  return block[0];
};

test("each workflow script has the same check for public addresses", () => {
  const [first, ...others] = FILES.map(checkOf);
  for (const [index, other] of others.entries()) assert.equal(other, first, FILES[index + 1]);
});

test("the check refuses private and special-purpose addresses and accepts their public neighbors", () => {
  const isPublicUrl = new Function(checkOf(FILES[0]) + "\nreturn isPublicUrl;")();
  const refused = [
    "localhost.localdomain",
    "printer.local",
    "db.internal",
    "printer.lan",
    "wiki.corp",
    "api.svc",
    "printer.home.arpa",
    "0.0.0.0",
    "10.0.0.5",
    "100.64.0.1",
    "127.0.0.1",
    "169.254.169.254",
    "172.16.0.1",
    "192.168.1.1",
    "192.0.0.8",
    "198.18.0.1",
    "198.19.255.254",
    "224.0.0.1",
    "10.0.0.5.nip.io",
  ];
  const accepted = [
    "docs.example.com",
    "corp.example.com",
    "svc.example.com",
    "100.63.0.1",
    "172.32.0.1",
    "192.0.1.8",
    "198.17.0.1",
    "198.20.0.1",
  ];
  assert.deepEqual(
    refused.filter((host) => isPublicUrl("https://" + host + "/x")),
    [],
  );
  assert.deepEqual(
    accepted.filter((host) => !isPublicUrl("https://" + host + "/x")),
    [],
  );
});
