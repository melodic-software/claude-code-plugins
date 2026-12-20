// test-scope: scripts/lane-transcripts/envelope.mjs scripts/lane-transcripts/keygen.mjs
import assert from "node:assert/strict";
import crypto from "node:crypto";
import { spawnSync } from "node:child_process";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { NO_KEY, OpenError, openRecord, parsePrivateKey, parsePublicKey, SealError, sealRecord, VERSION } from "./envelope.mjs";
import { generate, main as keygenMain } from "./keygen.mjs";

const KEYGEN_PATH = fileURLToPath(new URL("./keygen.mjs", import.meta.url));

test("envelope round-trips sealed payload and rejects tampered, truncated, wrong-version, wrong-key, and wrong-context records", () => {
  const pair = generate();
  const pub = parsePublicKey(pair.publicLine);
  const priv = parsePrivateKey(pair.privateText);
  assert.equal(pub.keyId, priv.keyId);

  const payload = Buffer.from("transcript line 1\n");
  const sealed = sealRecord(pub, "transcript.jsonl", payload, "12345", "run_job");
  const opened = openRecord({ recipient: priv, expected: [priv.keyId], name: "transcript.jsonl", record: sealed, runId: "12345", jobId: "run_job" });
  assert.deepEqual(opened, payload);

  assert.throws(
    () => openRecord({ recipient: priv, expected: [priv.keyId], name: "transcript.jsonl", record: sealed.subarray(0, 10), runId: "12345", jobId: "run_job" }),
    /truncated/,
  );

  const badVer = Buffer.from(sealed);
  badVer[0] = VERSION + 1;
  assert.throws(
    () => openRecord({ recipient: priv, expected: [priv.keyId], name: "transcript.jsonl", record: badVer, runId: "12345", jobId: "run_job" }),
    /unknown version/,
  );

  assert.throws(
    () => openRecord({ recipient: priv, expected: ["0000000000000000"], name: "transcript.jsonl", record: sealed, runId: "12345", jobId: "run_job" }),
    /unknown key id/,
  );

  const other = generate();
  const otherPriv = parsePrivateKey(other.privateText);
  assert.throws(
    () => openRecord({ recipient: otherPriv, expected: [priv.keyId, otherPriv.keyId], name: "transcript.jsonl", record: sealed, runId: "12345", jobId: "run_job" }),
    /sealed to a key other than/,
  );

  assert.throws(
    () => openRecord({ recipient: priv, expected: [priv.keyId], name: "other.jsonl", record: sealed, runId: "12345", jobId: "run_job" }),
    /does not open/,
  );

  for (const offset of [41, 53, sealed.length - 1]) {
    const tampered = Buffer.from(sealed);
    tampered[offset] ^= 1;
    assert.throws(
      () => openRecord({ recipient: priv, expected: [priv.keyId], name: "transcript.jsonl", record: tampered, runId: "12345", jobId: "run_job" }),
      /does not open/,
    );
  }
});

test("parsePublicKey, parsePrivateKey, and sealRecord enforce key type, key id, and bound-context validation", () => {
  assert.throws(() => parsePublicKey("x25519 0000000000000000 AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="), SealError);
  assert.throws(() => parsePrivateKey(""), { name: "Error", message: NO_KEY });
  assert.throws(() => parsePrivateKey("not-base64!"), { name: "Error", message: NO_KEY });
  const ed25519 = crypto.generateKeyPairSync("ed25519").privateKey.export({ format: "der", type: "pkcs8" }).toString("base64");
  assert.throws(() => parsePrivateKey(ed25519), OpenError);

  const pub = parsePublicKey(generate().publicLine);
  assert.throws(() => sealRecord(pub, "../bad", Buffer.from("x"), "1", "job"), SealError);
  assert.throws(() => sealRecord(pub, "ok.jsonl", Buffer.from("x"), "0", "job"), SealError);
  assert.throws(() => sealRecord(pub, "ok.jsonl", Buffer.from("x"), "1", "bad job"), SealError);
});

test("keygen rejects missing/invalid flags, fd < 3, and closed descriptors", () => {
  assert.throws(() => keygenMain([]), /usage:/);
  assert.throws(() => keygenMain(["--private-key-fd", "1"]), /fd 3 or above/);
  assert.throws(() => keygenMain(["--private-key-fd", "99"]), /not open/);
  const proc = spawnSync(process.execPath, [KEYGEN_PATH, "--private-key-fd", "2"], { encoding: "utf8" });
  assert.equal(proc.status, 2);
  assert.match(proc.stderr, /fd 3 or above/);
});
