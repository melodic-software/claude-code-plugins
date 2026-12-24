import crypto from "node:crypto";

export const VERSION = 1;
export const NAME = /^[a-z0-9]+([._-][a-z0-9]+)*$/;
export const JOB_ID = /^[A-Za-z_][A-Za-z0-9_-]{0,99}$/;
export const RUN_ID = /^[1-9][0-9]{0,19}$/;
const KEY_LINE = /^x25519 ([0-9a-f]{16}) ([A-Za-z0-9+/]{43}=)$/;
const HEADER = 1 + 8 + 32 + 12;
const TAG = 16;
const SPKI_PREFIX = Buffer.from("302a300506032b656e032100", "hex");

export class OpenError extends Error {
  constructor(message, { rotate = false } = {}) {
    super(rotate ? `${message}\nrotate this credential` : message);
  }
}

export class SealError extends Error {}

export const NO_KEY = "no-key: the private key is missing or malformed; no payload opened";
const mismatch = (what) => new OpenError(`sealed-mismatch: ${what}; nothing is opened`);
export const keyIdOf = (raw) => crypto.createHash("sha256").update(raw).digest("hex").slice(0, 16);
export const rawPublicKey = (key) => key.export({ format: "der", type: "spki" }).subarray(-32);
const publicKeyFromRaw = (raw) =>
  crypto.createPublicKey({ key: Buffer.concat([SPKI_PREFIX, raw]), format: "der", type: "spki" });

const formatBoundContext = (name, runId, jobId) =>
  Buffer.from(`lane-output/v${VERSION}\0${name}\0${runId}\0${jobId}`);

function boundContext(name, runId, jobId) {
  if (!NAME.test(name))
    throw new SealError(`the payload name ${JSON.stringify(name)} is not a lower-case file name`);
  if (!RUN_ID.test(String(runId))) throw new SealError("GITHUB_RUN_ID is not a run id");
  if (!JOB_ID.test(jobId)) throw new SealError("the job-id input is not a job key");
  return formatBoundContext(name, runId, jobId);
}

export function parsePublicKey(text) {
  const match = KEY_LINE.exec(String(text).trim());
  const raw = match && Buffer.from(match[2], "base64");
  if (!match || raw.length !== 32 || keyIdOf(raw) !== match[1]) {
    throw new SealError(
      "the public key file holds no x25519 key line with a matching key id (is it still a placeholder?)",
    );
  }
  return { keyId: match[1], raw, key: publicKeyFromRaw(raw) };
}

export function parsePrivateKey(text) {
  const trimmed = String(text ?? "").trim();
  if (trimmed === "" || !/^[A-Za-z0-9+/]+={0,2}$/.test(trimmed)) throw new OpenError(NO_KEY);
  let key;
  try {
    key = crypto.createPrivateKey({
      key: Buffer.from(trimmed, "base64"),
      format: "der",
      type: "pkcs8",
    });
  } catch {
    throw new OpenError(NO_KEY);
  }
  if (key.asymmetricKeyType !== "x25519") throw new OpenError(NO_KEY);
  const raw = rawPublicKey(crypto.createPublicKey(key));
  return { key, raw, keyId: keyIdOf(raw) };
}

const recordKey = ({ shared, epk, recipient, bound, header }) =>
  Buffer.from(
    crypto.hkdfSync(
      "sha256",
      shared,
      Buffer.concat([epk, recipient.raw]),
      Buffer.concat([bound, Buffer.from([0]), header]),
      32,
    ),
  );

export function sealRecord(recipient, name, data, runId, jobId) {
  const bound = boundContext(name, runId, jobId);
  const ephemeral = crypto.generateKeyPairSync("x25519");
  const epk = rawPublicKey(ephemeral.publicKey);
  const nonce = crypto.randomBytes(12);
  const header = Buffer.concat([
    Buffer.from([VERSION]),
    Buffer.from(recipient.keyId, "hex"),
    epk,
    nonce,
  ]);
  const shared = crypto.diffieHellman({
    privateKey: ephemeral.privateKey,
    publicKey: recipient.key,
  });
  const key = recordKey({ shared, epk, recipient, bound, header });
  const cipher = crypto.createCipheriv("aes-256-gcm", key, nonce);
  cipher.setAAD(Buffer.concat([header, bound]));
  return Buffer.concat([header, cipher.update(data), cipher.final(), cipher.getAuthTag()]);
}

export function openRecord({ recipient, expected, name, record, runId, jobId }) {
  if (record.length < HEADER + TAG) throw mismatch(`the ${name} record is truncated`);
  const header = record.subarray(0, HEADER);
  if (header[0] !== VERSION) throw mismatch(`the ${name} record has an unknown version`);
  const keyId = header.subarray(1, 9).toString("hex");
  if (!expected.includes(keyId)) throw mismatch(`the ${name} record names an unknown key id`);
  if (keyId !== recipient.keyId)
    throw mismatch(`the ${name} record is sealed to a key other than the one given`);
  const epk = header.subarray(9, 41);
  const nonce = header.subarray(41, HEADER);
  const bound = formatBoundContext(name, runId, jobId);
  try {
    const shared = crypto.diffieHellman({
      privateKey: recipient.key,
      publicKey: publicKeyFromRaw(epk),
    });
    const key = recordKey({ shared, epk, recipient, bound, header });
    const decipher = crypto.createDecipheriv("aes-256-gcm", key, nonce);
    decipher.setAAD(Buffer.concat([header, bound]));
    decipher.setAuthTag(record.subarray(record.length - TAG));
    return Buffer.concat([
      decipher.update(record.subarray(HEADER, record.length - TAG)),
      decipher.final(),
    ]);
  } catch {
    throw mismatch(`the ${name} record does not open for this key, payload name, run and job`);
  }
}
