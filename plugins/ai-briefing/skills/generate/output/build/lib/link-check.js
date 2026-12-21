import fs from "node:fs/promises";
import { shouldSkipLinkCheck } from "./url-policy.js";

const DEFAULT_TIMEOUT_MS = 8000;
const DEFAULT_CONCURRENCY = 6;
const MAX_REDIRECTS = 5;
const HEAD_FALLBACK_STATUSES = new Set([403, 405, 501]);
const HREF_ATTR_RE = /\bhref\s*=\s*(?:"([^"]*)"|'([^']*)')/gi;
const HTML_ENTITY_RE =
  /&(?:(amp|lt|gt|quot|apos)|#(\d+)|#x([0-9a-f]+));/gi;
const NAMED_ENTITIES = {
  amp: "&",
  lt: "<",
  gt: ">",
  quot: '"',
  apos: "'",
};

function decodeHtmlEntities(value) {
  return value.replace(HTML_ENTITY_RE, (match, named, dec, hex) => {
    if (named) return NAMED_ENTITIES[named.toLowerCase()];
    const codePoint = dec ? Number.parseInt(dec, 10) : Number.parseInt(hex, 16);
    if (!Number.isInteger(codePoint) || codePoint < 0 || codePoint > 0x10ffff) {
      return match;
    }
    return String.fromCodePoint(codePoint);
  });
}

export function extractHtmlLinks(html) {
  const seen = new Set();
  for (const match of html.matchAll(HREF_ATTR_RE)) {
    const raw = decodeHtmlEntities(match[1] ?? match[2] ?? "").trim();
    if (raw) seen.add(raw);
  }
  return [...seen];
}

function isHttpUrl(value) {
  try {
    const { protocol } = new URL(value);
    return protocol === "http:" || protocol === "https:";
  } catch {
    return false;
  }
}

async function fetchStatusOnce(url, method, fetchImpl, timeoutMs) {
  const res = await fetchImpl(url, {
    method,
    redirect: "manual",
    signal: AbortSignal.timeout(timeoutMs),
  });
  await res.body?.cancel?.().catch(() => {});
  return res;
}

async function probeUrl(initialUrl, { fetchImpl, shouldSkip, timeoutMs }) {
  let current = initialUrl;
  for (let hop = 0; hop <= MAX_REDIRECTS; hop++) {
    let res = await fetchStatusOnce(current, "HEAD", fetchImpl, timeoutMs);
    if (HEAD_FALLBACK_STATUSES.has(res.status)) {
      res = await fetchStatusOnce(current, "GET", fetchImpl, timeoutMs);
    }
    const location = res.headers?.get?.("location");
    if (res.status >= 300 && res.status < 400 && location) {
      const next = new URL(location, current).href;
      if (!isHttpUrl(next) || (await shouldSkip(next))) {
        return { state: "SKIPPED", status: res.status };
      }
      current = next;
      continue;
    }
    return {
      state: res.status >= 200 && res.status < 400 ? "OK" : "BROKEN",
      status: res.status,
    };
  }
  return { state: "BROKEN", status: 310 };
}

async function checkSingleLink(url, opts) {
  if (!isHttpUrl(url) || (await opts.shouldSkip(url))) {
    return { url, state: "SKIPPED", status: 0 };
  }
  try {
    const outcome = await probeUrl(url, opts);
    return { url, ...outcome };
  } catch {
    return { url, state: "BROKEN", status: 0 };
  }
}

export async function checkUrlReachability(urls, options = {}) {
  const opts = {
    fetchImpl: options.fetchImpl ?? fetch,
    shouldSkip: options.shouldSkip ?? shouldSkipLinkCheck,
    timeoutMs: options.timeoutMs ?? DEFAULT_TIMEOUT_MS,
  };
  const concurrency = Math.max(1, options.concurrency ?? DEFAULT_CONCURRENCY);
  const queue = [...new Set(urls)];
  const results = [];
  let cursor = 0;

  async function worker() {
    while (cursor < queue.length) {
      const url = queue[cursor++];
      // biome-ignore lint/performance/noAwaitInLoops: bounded worker pool drains queue sequentially per slot
      results.push(await checkSingleLink(url, opts));
    }
  }

  const slots = Math.min(concurrency, queue.length);
  await Promise.all(Array.from({ length: slots }, () => worker()));
  const broken = results
    .filter((entry) => entry.state === "BROKEN")
    .map((entry) => `${entry.url} [${entry.status}]`);
  return { links: results, broken };
}

export async function checkHtmlLinks(htmlPath, options = {}) {
  const html = await fs.readFile(htmlPath, "utf8");
  return checkUrlReachability(extractHtmlLinks(html), options);
}
