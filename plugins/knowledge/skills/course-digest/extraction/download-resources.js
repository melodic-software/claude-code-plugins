import { existsSync, mkdirSync, readdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import http from "node:http";
import https from "node:https";
import { basename, dirname, extname, join, parse } from "node:path";

import { createLogger } from "@melodic/video-digestion/shared/logger";
import { isMainModule } from "@melodic/video-digestion/shared/main-module";

import { loadCourseDir, parseCliArgs, resolveLogLevel, writeJson } from "./utils.js";

const UNSAFE_FILENAME_CHARS = /[\\/\p{Cc}]+/gu;
const UNSAFE_WINDOWS_FILENAME_CHARS = /[<>:"|?*\\/\p{Cc}]+/gu;
const DOWNLOADS_DIR = "code/downloads";
const SLIDES_DIR = "slides";
const RESOURCES_DIR = "resources";

let args;
let log;

function bindCli() {
  args = parseCliArgs({
    "dry-run": { type: "boolean", default: false },
  });
  log = createLogger(resolveLogLevel(args));
}

/**
 * A received client response always carries a status code, unlike the
 * server-side `IncomingMessage` where it is optional.
 *
 * @typedef {import('node:http').IncomingMessage & {statusCode: number}} ClientResponse
 */

/**
 * @typedef {Object} CollectedResource
 * @property {string} href
 * @property {string} [label]
 * @property {string} lessonDir
 * @property {string} moduleDir
 * @property {string} source
 */

/**
 * @typedef {Object} ResourceBuckets
 * @property {CollectedResource[]} allDownloads
 * @property {CollectedResource[]} allPdfs
 * @property {CollectedResource[]} allArticles
 */

const MAX_REDIRECTS = 5;

function followRedirect(location, { url, destPath, timeout, redirectsLeft }) {
  if (redirectsLeft === 0) throw new Error(`More than ${MAX_REDIRECTS} redirects`);
  return download(new URL(location, url).href, destPath, {
    timeout,
    redirectsLeft: redirectsLeft - 1,
  });
}

function download(url, destPath, { timeout = 30000, redirectsLeft = MAX_REDIRECTS } = {}) {
  return new Promise((resolve, reject) => {
    const client = url.startsWith("https") ? https : http;
    const req = client.get(url, { timeout }, (/** @type {ClientResponse} */ res) => {
      const { location } = res.headers;
      if (res.statusCode >= 300 && res.statusCode < 400 && location) {
        res.resume();
        Promise.resolve()
          .then(() => followRedirect(location, { url, destPath, timeout, redirectsLeft }))
          .then(resolve, reject);
        return;
      }
      if (res.statusCode !== 200) {
        reject(new Error(`HTTP ${res.statusCode} for ${url.substring(0, 80)}`));
        return;
      }
      const chunks = [];
      res.on("data", (chunk) => chunks.push(chunk));
      res.on("end", () => {
        const buffer = Buffer.concat(chunks);
        writeFileSync(destPath, buffer);
        resolve(buffer.length);
      });
      res.on("error", reject);
    });
    req.on("error", reject);
    req.on("timeout", () => {
      req.destroy();
      reject(new Error("Timeout"));
    });
  });
}

function collectResourcesFromFile(full, buckets) {
  const data = JSON.parse(readFileSync(full, "utf-8"));
  const lessonDir = basename(dirname(full));
  const moduleDir = basename(dirname(dirname(full)));
  const context = { lessonDir, moduleDir, source: full };

  for (const d of data.downloads ?? []) {
    buckets.allDownloads.push({ ...d, ...context });
  }
  for (const p of data.pdfLinks ?? []) {
    buckets.allPdfs.push({ ...p, ...context });
  }
  for (const a of data.articleLinks ?? []) {
    if (!a.href?.includes("affiliate")) {
      buckets.allArticles.push({ ...a, ...context });
    }
  }
}

function walkModules(dir, buckets) {
  for (const entry of readdirSync(dir)) {
    const full = join(dir, entry);
    if (statSync(full).isDirectory()) {
      walkModules(full, buckets);
    } else if (entry === "resources.json") {
      collectResourcesFromFile(full, buckets);
    }
  }
}

export function resourceFilename(resource, platform = process.platform) {
  const name = resource.label || basename(new URL(resource.href).pathname);
  const unsafe = platform === "win32" ? UNSAFE_WINDOWS_FILENAME_CHARS : UNSAFE_FILENAME_CHARS;
  return name.replace(unsafe, "-").replace(/^\.+$/, "") || "download";
}

function fileKey(dir, name) {
  return `${dir}/${name}`.toLowerCase();
}

/**
 * Give each resource its own file. A file stays with the URL recorded for it, whatever the
 * list order; an unrecorded file is reused only when a single resource wants its name.
 */
function assignFiles(items, { courseDir, recordedSources }) {
  const sources = new Map(Object.entries(recordedSources));
  const wanted = items.map(({ dir, filename }) => fileKey(dir, filename));

  const downloadItems = items.map(({ href, filename, dir }, index) => {
    const { name, ext } = parse(filename);
    const contested = wanted.indexOf(wanted[index]) !== wanted.lastIndexOf(wanted[index]);
    const isAvailable = (candidate) => {
      const source = sources.get(fileKey(dir, candidate));
      if (source !== undefined) return source === href;
      return !(contested && existsSync(join(courseDir, dir, candidate)));
    };
    let unique = filename;
    for (let n = 2; !isAvailable(unique); n++) {
      unique = `${name} (${n})${ext}`;
    }
    sources.set(fileKey(dir, unique), href);
    return { href, filename: unique, destPath: join(courseDir, dir, unique) };
  });
  return { downloadItems, sources: Object.fromEntries(sources) };
}

function uniqueByHref(resources) {
  return [...new Map(resources.map((r) => [r.href, r])).values()];
}

function listDownloadItems(uniqueDownloads, uniquePdfs) {
  return [
    ...uniqueDownloads.map((d) => {
      const filename = resourceFilename(d);
      const ext = extname(filename).toLowerCase();
      const dir = ext === ".sql" || ext === ".json" ? RESOURCES_DIR : DOWNLOADS_DIR;
      return { href: d.href, filename, dir };
    }),
    ...uniquePdfs.map((p) => ({ href: p.href, filename: resourceFilename(p), dir: SLIDES_DIR })),
  ];
}

async function downloadOneItem(item, stats) {
  if (existsSync(item.destPath)) {
    stats.skipped++;
    return;
  }

  try {
    const bytes = await download(item.href, item.destPath);
    stats.totalBytes += bytes;
    stats.success++;
    if (stats.success % 10 === 0) {
      log.info(`  ${stats.success} downloaded, ${stats.failed} failed, ${stats.skipped} skipped`);
    }
  } catch (e) {
    stats.failed++;
    log.warn(`  FAIL: ${item.filename} — ${e.message.substring(0, 60)}`);
  }
}

async function downloadAllItems(downloadItems) {
  const stats = { success: 0, failed: 0, skipped: 0, totalBytes: 0 };
  for (const item of downloadItems) {
    await downloadOneItem(item, stats);
  }
  return stats;
}

async function main() {
  bindCli();
  const { courseDir } = loadCourseDir(args, { logger: log });
  const modulesDir = join(courseDir, "modules");

  if (!existsSync(modulesDir)) {
    log.error(`Modules directory not found: ${modulesDir}`);
    process.exit(1);
  }

  /** @type {ResourceBuckets} */
  const buckets = { allDownloads: [], allPdfs: [], allArticles: [] };
  walkModules(modulesDir, buckets);

  const uniqueDownloads = uniqueByHref(buckets.allDownloads);
  const uniquePdfs = uniqueByHref(buckets.allPdfs);
  const uniqueArticles = uniqueByHref(buckets.allArticles);

  log.info("\nResources found:");
  log.info(`  Downloads: ${uniqueDownloads.length} unique files`);
  log.info(`  PDFs: ${uniquePdfs.length} unique files`);
  log.info(`  Articles: ${uniqueArticles.length} unique links (saved as references)`);

  if (args["dry-run"]) {
    log.info("\n[DRY RUN] Would download:");
    for (const d of uniqueDownloads) {
      log.info(`  DL: ${d.label}`);
    }
    for (const p of uniquePdfs) {
      log.info(`  PDF: ${p.label}`);
    }
    log.info("\nArticle references:");
    for (const a of uniqueArticles) {
      log.info(`  ${a.label}`);
    }
    return;
  }

  const outputDirs = [DOWNLOADS_DIR, SLIDES_DIR, RESOURCES_DIR].map((d) => join(courseDir, d));
  for (const dir of outputDirs) {
    mkdirSync(dir, { recursive: true });
  }

  const sourcesPath = join(courseDir, "download-sources.json");
  const { downloadItems, sources } = assignFiles(listDownloadItems(uniqueDownloads, uniquePdfs), {
    courseDir,
    recordedSources: existsSync(sourcesPath) ? JSON.parse(readFileSync(sourcesPath, "utf-8")) : {},
  });
  writeJson(sourcesPath, sources);

  log.info("\nDownloading files...\n");
  const { success, failed, skipped, totalBytes } = await downloadAllItems(downloadItems);

  const articlesPath = join(courseDir, "article-links.json");
  writeJson(articlesPath, uniqueArticles);

  const mb = (totalBytes / 1024 / 1024).toFixed(1);
  log.info("\n========================================");
  log.info(`Downloaded: ${success} files (${mb} MB)`);
  log.info(`Skipped (exist): ${skipped}`);
  log.info(`Failed: ${failed}`);
  log.info(`Articles saved: ${uniqueArticles.length} references`);
  log.info("\nOutput:");
  for (const path of [...outputDirs, articlesPath]) {
    log.info(`  ${path}`);
  }
}

if (isMainModule(import.meta.url)) {
  main().catch((e) => {
    log.error("Fatal:", e);
    process.exit(1);
  });
}
