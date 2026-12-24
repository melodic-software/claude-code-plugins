#!/usr/bin/env node
/**
 * Fetch deck and attachment URLs from source/harvested-links.json into source/decks/ and source/attachments/.
 *
 * Usage: node harvesting/fetch-deck-attachments.js <slice-dir> [--dry-run]
 */

import dns from "node:dns/promises";
import fs from "node:fs";
import https from "node:https";
import net from "node:net";
import path from "node:path";
import { Readable, Transform } from "node:stream";
import { pipeline } from "node:stream/promises";

import { writeStderr, writeStdout } from "@melodic/video-digestion/shared/terminal";

import { runMain } from "../lib/run-main.js";
import { LANES, lanePath } from "../lib/slice-lanes.js";
import { readJsonFile } from "../lib/watch-frame-index.js";

/** Default cap on a single fetched attachment; links come from attacker-controlled video descriptions. */
export const MAX_ATTACHMENT_BYTES = 500 * 1024 * 1024;

const FETCHABLE_KINDS = new Set(["deck", "doc", "attachment"]);

/**
 * Stream a WHATWG response body to disk, aborting past `maxBytes`. Enforces the
 * cap on the actual byte count (a missing/lying `content-length` cannot bypass
 * it). Writes to a `.partial` sidecar and renames on success, so a mid-stream
 * failure (including the cap firing after headers passed) removes only the
 * partial — a previously-fetched attachment at `destPath` survives a failed
 * retry, so retries stay idempotent.
 *
 * @param {ReadableStream<Uint8Array>} webStream
 * @param {string} destPath
 * @param {number} maxBytes
 * @returns {Promise<void>}
 */
async function streamToFileWithCap(webStream, destPath, maxBytes) {
  let bytes = 0;
  const cap = new Transform({
    transform(chunk, _encoding, callback) {
      bytes += chunk.length;
      if (bytes > maxBytes) {
        callback(new Error(`response exceeded ${maxBytes} bytes`));
        return;
      }
      callback(null, chunk);
    },
  });
  const partialPath = `${destPath}.partial`;
  try {
    await pipeline(
      Readable.fromWeb(/** @type {import('node:stream/web').ReadableStream} */ (webStream)),
      cap,
      fs.createWriteStream(partialPath),
    );
    fs.renameSync(partialPath, destPath);
  } catch (error) {
    fs.rmSync(partialPath, { force: true });
    throw error;
  }
}

/** One path segment, never `.` or `..`: the session writes it, from untrusted watch input. */
const SAFE_SESSION_SLUG = /^[a-zA-Z0-9][a-zA-Z0-9._-]{0,79}$/;

/** Redirect hops followed per link; each hop is re-checked like the first URL. */
export const MAX_REDIRECT_HOPS = 5;

/**
 * True when an IPv4 address is loopback, private, link-local, CGNAT, unspecified,
 * multicast or reserved.
 *
 * @param {string} address dotted-quad
 * @returns {boolean}
 */
function isNonPublicIPv4(address) {
  const parts = address.split(".").map(Number);
  if (parts.length !== 4 || parts.some((p) => !Number.isInteger(p) || p < 0 || p > 255)) {
    return true;
  }
  const [a, b, c] = parts;
  return (
    a === 0 ||
    a === 10 ||
    a === 127 ||
    (a === 100 && b >= 64 && b <= 127) ||
    (a === 169 && b === 254) ||
    (a === 172 && b >= 16 && b <= 31) ||
    (a === 192 && b === 168) ||
    (a === 192 && b === 0 && (c === 0 || c === 2)) ||
    (a === 198 && (b === 18 || b === 19)) ||
    (a === 198 && b === 51 && c === 100) ||
    (a === 203 && b === 0 && c === 113) ||
    a >= 224
  );
}

/**
 * Expand an IPv6 address (with or without an embedded dotted quad) to 8 numeric groups.
 *
 * @param {string} address
 * @returns {number[] | null}
 */
function ipv6Groups(address) {
  let text = address.toLowerCase().split("%")[0];
  const dotted = text.match(/^(.*:)(\d+\.\d+\.\d+\.\d+)$/);
  if (dotted) {
    const octets = dotted[2].split(".").map(Number);
    if (octets.some((o) => o > 255)) return null;
    text = `${dotted[1]}${((octets[0] << 8) | octets[1]).toString(16)}:${((octets[2] << 8) | octets[3]).toString(16)}`;
  }
  const halves = text.split("::");
  if (halves.length > 2) return null;
  const head = halves[0] ? halves[0].split(":") : [];
  const tail = halves.length === 2 && halves[1] ? halves[1].split(":") : [];
  const missing = 8 - head.length - tail.length;
  if (halves.length === 2 ? missing < 0 : missing !== 0) return null;
  const groups = [...head, ...Array(missing).fill("0"), ...tail].map(
    (g) => Number.parseInt(g, 16),
  );
  return groups.length === 8 && groups.every((g) => g >= 0 && g <= 0xffff) ? groups : null;
}

/**
 * @param {number} hi
 * @param {number} lo
 * @returns {boolean}
 */
function embeddedIPv4NonPublic(hi, lo) {
  return isNonPublicIPv4(`${hi >> 8}.${hi & 255}.${lo >> 8}.${lo & 255}`);
}

/**
 * True when an IPv6 address is loopback, unspecified, unique-local, link-local,
 * multicast, site-local, or a mapped, compatible, NAT64 or 6to4 form of a
 * non-public IPv4 address. An unparsable address is non-public.
 *
 * @param {string} address
 * @returns {boolean}
 */
function isNonPublicIPv6(address) {
  const g = ipv6Groups(address);
  if (!g) return true;
  const zeroPrefix = (n) => g.slice(0, n).every((x) => x === 0);
  if (zeroPrefix(7) && g[7] <= 1) return true;
  if (zeroPrefix(6)) return embeddedIPv4NonPublic(g[6], g[7]);
  if (zeroPrefix(5) && g[5] === 0xffff) return embeddedIPv4NonPublic(g[6], g[7]);
  if (zeroPrefix(4) && g[4] === 0xffff && g[5] === 0) return embeddedIPv4NonPublic(g[6], g[7]);
  if (g[0] === 0x64 && g[1] === 0xff9b && g.slice(2, 6).every((x) => x === 0)) {
    return embeddedIPv4NonPublic(g[6], g[7]);
  }
  const [first] = g;
  if (first === 0x2002) return embeddedIPv4NonPublic(g[1], g[2]);
  return (
    (first & 0xfe00) === 0xfc00 ||
    (first & 0xffc0) === 0xfe80 ||
    (first & 0xffc0) === 0xfec0 ||
    (first & 0xff00) === 0xff00
  );
}

/**
 * @param {string} address
 * @returns {boolean}
 */
export function isNonPublicAddress(address) {
  const family = net.isIP(address);
  if (family === 4) return isNonPublicIPv4(address);
  if (family === 6) return isNonPublicIPv6(address);
  return true;
}

/**
 * Throw unless `url` is https and its host resolves only to public addresses.
 * Returns the vetted address the connection must be pinned to, or null for an
 * IP-literal host (nothing to resolve).
 *
 * @param {string} url
 * @param {(host: string) => Promise<Array<{ address: string }>>} lookup
 * @returns {Promise<string | null>}
 */
async function assertPublicHttpsUrl(url, lookup) {
  let parsed;
  try {
    parsed = new URL(url);
  } catch {
    throw new Error("blocked: invalid URL");
  }
  if (parsed.protocol !== "https:") {
    throw new Error(`blocked: scheme ${parsed.protocol} not allowed (https only)`);
  }
  const host = parsed.hostname.replace(/^\[|\]$/g, "");
  if (net.isIP(host)) {
    if (isNonPublicAddress(host)) {
      throw new Error(`blocked: non-public address ${host}`);
    }
    return null;
  }
  const records = await lookup(host);
  if (records.length === 0) {
    throw new Error(`blocked: ${host} did not resolve`);
  }
  for (const { address } of records) {
    if (isNonPublicAddress(address)) {
      throw new Error(`blocked: ${host} resolves to non-public address ${address}`);
    }
  }
  return records[0].address;
}

/**
 * A `net` lookup that always answers with the already-vetted address, so the
 * socket cannot connect to a second, unchecked DNS answer (DNS rebinding).
 *
 * @param {string} address
 * @returns {(hostname: string, options: { all?: boolean }, callback: Function) => void}
 */
export function pinnedLookup(address) {
  const family = net.isIP(address);
  return (_hostname, options, callback) => {
    if (options?.all) {
      callback(null, [{ address, family }]);
      return;
    }
    callback(null, address, family);
  };
}

/**
 * @typedef {{ ok: boolean, status: number, headers: Headers, body: ReadableStream<Uint8Array> | null }} TransportResponse
 * @typedef {(url: string, address: string | null) => Promise<TransportResponse>} Transport
 */

/** Socket idle limit per request, matching undici's default headers and body timeouts that `fetch` applied. */
const REQUEST_TIMEOUT_MS = 300_000;

/** The request headers `fetch` sent by default; some hosts refuse a request with no User-Agent. No
 * Accept-Encoding: https.request does not decompress, and `fetch` asked for compression only because it did. */
const REQUEST_HEADERS = { "user-agent": "node", accept: "*/*" };

/**
 * GET `url` over node:https with the socket pinned to the vetted `address`. TLS
 * still verifies the certificate and SNI against the original hostname. Redirects
 * are not followed; the caller re-vets every hop. A socket idle past `timeoutMs`
 * destroys the request, so a stalled server cannot hang the run.
 *
 * @param {string} url
 * @param {string | null} address
 * @param {number} [timeoutMs]
 * @returns {Promise<TransportResponse>}
 */
export function httpsTransport(url, address, timeoutMs = REQUEST_TIMEOUT_MS) {
  return new Promise((resolve, reject) => {
    const request = https.request(
      new URL(url),
      { method: "GET", headers: REQUEST_HEADERS, timeout: timeoutMs, ...(address ? { lookup: pinnedLookup(address) } : {}) },
      (res) => {
        const headers = new Headers();
        for (const [name, value] of Object.entries(res.headers)) {
          for (const item of Array.isArray(value) ? value : [value]) {
            if (item !== undefined) headers.append(name, item);
          }
        }
        const status = res.statusCode ?? 0;
        resolve({
          ok: status >= 200 && status < 300,
          status,
          headers,
          body: /** @type {ReadableStream<Uint8Array>} */ (Readable.toWeb(res)),
        });
      },
    );
    request.on("timeout", () => request.destroy(new Error(`request idle for ${timeoutMs} ms`)));
    request.on("error", reject);
    request.end();
  });
}

/** @param {string} host */
const defaultLookup = (host) => dns.lookup(host, { all: true });

/**
 * Fetch with https-only, public-host enforcement on the first URL and on every
 * redirect hop (redirects are followed manually, up to MAX_REDIRECT_HOPS). Each
 * connection is pinned to the address that passed the public-host check.
 *
 * @param {string} url
 * @param {(host: string) => Promise<Array<{ address: string }>>} lookup
 * @param {Transport} transport
 * @returns {Promise<TransportResponse>}
 */
async function safeFetch(url, lookup, transport) {
  let current = url;
  for (let hop = 0; hop <= MAX_REDIRECT_HOPS; hop += 1) {
    const address = await assertPublicHttpsUrl(current, lookup);
    const response = await transport(current, address);
    if (response.status < 300 || response.status >= 400) {
      return response;
    }
    const location = response.headers.get("location");
    if (!location) {
      return response;
    }
    await response.body?.cancel();
    current = new URL(location, current).href;
  }
  throw new Error(`blocked: more than ${MAX_REDIRECT_HOPS} redirects`);
}

/**
 * @param {string} url
 * @returns {string}
 */
function slugFromUrl(url) {
  try {
    const parsed = new URL(url);
    const base = path.basename(parsed.pathname) || "download";
    return base.replace(/[^a-zA-Z0-9._-]+/g, "-").slice(0, 80);
  } catch {
    return "download";
  }
}

/**
 * @param {string} destPath
 * @param {string} url
 * @param {Map<string, string>} claimed
 * @returns {string}
 */
function claimDestPath(destPath, url, claimed) {
  const { dir, name, ext } = path.parse(destPath);
  let candidate = destPath;
  for (let n = 2; (claimed.get(candidate.toLowerCase()) ?? url) !== url; n += 1) {
    candidate = path.join(dir, `${name}-${n}${ext}`);
  }
  claimed.set(candidate.toLowerCase(), url);
  return candidate;
}

/**
 * @param {string} sliceDir
 * @param {{ dryRun?: boolean, maxBytes?: number, lookup?: (host: string) => Promise<Array<{ address: string }>>, transport?: Transport }} [options]
 * @returns {Promise<{ fetched: string[], skipped: string[] }>}
 */
export async function fetchDeckAttachments(
  sliceDir,
  { dryRun = false, maxBytes = MAX_ATTACHMENT_BYTES, lookup = defaultLookup, transport = httpsTransport } = {},
) {
  const absSlice = path.resolve(sliceDir);
  const linksPath = lanePath(absSlice, LANES.source, "harvested-links.json");
  if (!fs.existsSync(linksPath)) {
    return { fetched: [], skipped: ["harvested-links.json missing"] };
  }

  const links = readJsonFile(linksPath);
  const fetched = [];
  const skipped = [];
  /** @type {Map<string, string>} */
  const claimed = new Map();

  for (const link of links) {
    const kind = link.type ?? link.kind ?? "other";
    const url = link.url ?? link.href;
    if (!FETCHABLE_KINDS.has(kind)) {
      skipped.push(`${url}: type ${kind}`);
      continue;
    }

    if (!url) {
      skipped.push("missing url");
      continue;
    }

    const sessionSlug = link.sessionSlug ?? "unknown";
    if (kind === "deck" && !SAFE_SESSION_SLUG.test(sessionSlug)) {
      skipped.push(`${url}: unsafe sessionSlug ${JSON.stringify(sessionSlug)}`);
      continue;
    }

    const destRoot =
      kind === "deck"
        ? lanePath(absSlice, LANES.source, "decks", sessionSlug)
        : lanePath(absSlice, LANES.source, "attachments", kind);

    const destPath = claimDestPath(path.join(destRoot, slugFromUrl(url)), url, claimed);

    if (dryRun) {
      fetched.push(destPath);
      continue;
    }

    fs.mkdirSync(destRoot, { recursive: true });
    try {
      const response = await safeFetch(url, lookup, transport);
      if (!response.ok) {
        await response.body?.cancel();
        skipped.push(`${url}: HTTP ${response.status}`);
        continue;
      }
      const declaredLen = Number(response.headers.get("content-length") ?? 0);
      if (declaredLen > maxBytes) {
        await response.body?.cancel();
        skipped.push(`${url}: too large (content-length ${declaredLen} > ${maxBytes})`);
        continue;
      }
      if (!response.body) {
        skipped.push(`${url}: empty response body`);
        continue;
      }
      await streamToFileWithCap(response.body, destPath, maxBytes);
      fetched.push(destPath);
    } catch (error) {
      skipped.push(`${url}: ${error instanceof Error ? error.message : String(error)}`);
    }
  }

  return { fetched, skipped };
}

/**
 * @param {string[]} argv
 * @returns {Promise<number>}
 */
async function main(argv) {
  const sliceDir = argv[2];
  const dryRun = argv.includes("--dry-run");
  if (!sliceDir) {
    writeStderr("Usage: node harvesting/fetch-deck-attachments.js <slice-dir> [--dry-run]");
    return 2;
  }
  writeStdout(JSON.stringify(await fetchDeckAttachments(sliceDir, { dryRun }), null, 2));
  return 0;
}

runMain(import.meta.url, main);
