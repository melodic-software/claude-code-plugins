#!/usr/bin/env node
import { existsSync as _existsSync } from "node:fs";
import { dirname as _dirname, join as _join } from "node:path";
import { fileURLToPath as _fileURLToPath, pathToFileURL as _pathToFileURL } from "node:url";

function _findPluginRoot(fromUrl) {
  let dir = _dirname(_fileURLToPath(fromUrl));
  while (!_existsSync(_join(dir, ".claude-plugin", "plugin.json"))) {
    const parent = _dirname(dir);
    if (parent === dir) throw new Error(`Could not locate plugin root from ${fromUrl}`);
    dir = parent;
  }
  return dir;
}
const _PLUGIN_ROOT = _findPluginRoot(import.meta.url);
const _pluginPath = (rel) => _join(_PLUGIN_ROOT, rel);
const _pluginUrl = (rel) => _pathToFileURL(_pluginPath(rel));
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { dirname, isAbsolute, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const { publishGate } = await import(_pluginUrl("lib/publish-gate.mjs").href);
const { validateView } = await import(_pluginUrl("lib/view-builder.mjs").href);
import { effectiveVisibility, lookupVisibility, prFromFacts } from "./repo-visibility.mjs";

const ID = /^[A-Za-z0-9_-]{22}$/;
const VISIBILITIES = ["public", "private"];

/** The data block's strings, one per line, so a credential the JSON escaping split is still read whole. */
function dataStrings(html) {
  const block = /<script type="application\/json" id="rv-data">([\s\S]*?)<\/script>/.exec(html);
  const out = [];
  const walk = (value) => {
    if (typeof value === "string") out.push(value);
    else if (value && typeof value === "object") Object.values(value).forEach(walk);
  };
  try {
    walk(JSON.parse(block?.[1] ?? "null"));
  } catch {
  }
  return out;
}

const valid = (e) => ID.test(e?.id) && VISIBILITIES.includes(e?.visibility);
const entry = ({ id, visibility, url }) => ({ id, visibility, url });

const readSidecar = (path) => {
  try {
    const old = JSON.parse(readFileSync(path, "utf8"));
    if (!valid(old)) return null;
    return { ...entry(old), stale: (Array.isArray(old.stale) ? old.stale : []).filter(valid).map(entry) };
  } catch {
    return null;
  }
};

function writeSidecar(path, current, stale) {
  mkdirSync(dirname(path), { recursive: true, mode: 0o700 });
  const temp = `${path}.tmp`;
  writeFileSync(temp, `${JSON.stringify(stale.length ? { ...current, stale } : current)}\n`, { mode: 0o600 });
  renameSync(temp, path);
}

const pagesPublish = (args) => spawnSync("pages-publish", args, { encoding: "utf8", stdio: ["ignore", "pipe", "inherit"] });

/** @returns {{exit: number, result: object}} */
export function publishHosted({ page, host, repo, pr, dataDir, factsPath = null, extraRepos = [], lookup = lookupVisibility }) {
  const html = readFileSync(page, "utf8");
  if (!validateView(html).ok || /connect-src http:\/\/127\.0\.0\.1:\d{1,5}"/.test(html)) {
    return { exit: 2, result: { medium: "file", reason: "not a page the builder made for publishing" } };
  }
  const visibility = factsPath || extraRepos.length ? effectiveVisibility({ host, repo, pr }, factsPath, { extraRepos, lookup }) : lookup(host, repo);
  const text = [html, ...dataStrings(html)].join("\n");
  const gate = publishGate({ explicit: false, visibility, text, subject: "page", medium: "hosted" });
  if (gate.medium !== "hosted") return { exit: 4, result: gate };

  const [owner, name] = repo.split("/");
  const key = host && host.toLowerCase() !== "github.com" ? `${host.toLowerCase()}__${owner}__${name}` : `${owner}__${name}`;
  const sidecar = join(dataDir, "hosted", `${key}__${pr}.json`);
  const old = readSidecar(sidecar);
  const args = [page, "--visibility", gate.destination];
  const replacing = old?.visibility === gate.destination;
  let run = pagesPublish(replacing ? [...args, "--id", old.id] : args);
  if (replacing && !run.error && run.status === 6) run = pagesPublish(args);
  const failed = (reason) => ({ exit: 1, result: { medium: "file", reason } });
  if (run.error) return failed(`pages-publish did not run (${run.error.code ?? run.error.message})`);
  if (run.status === 4) return { exit: 4, result: { medium: "file", reason: "pages-publish refused credential-shaped content" } };
  if (run.status !== 0) return failed(`pages-publish exited ${run.status}`);
  let published;
  try {
    published = JSON.parse(run.stdout.trim().split("\n").pop());
  } catch {
    return failed("pages-publish printed no JSON line");
  }
  const { id, visibility: landed, url } = published ?? {};
  if (!ID.test(id ?? "") || !VISIBILITIES.includes(landed) || !/^https:\/\/\S+$/.test(url ?? "")) {
    return failed("pages-publish printed an unexpected result");
  }
  const current = { id, visibility: landed, url };
  const stale = (old?.stale ?? []).filter((e) => e.id !== id);
  if (old && old.id !== id) stale.push(entry(old));
  writeSidecar(sidecar, current, stale);

  const result = { medium: "hosted", visibility: landed, url, reason: gate.reason };
  if (stale.length) {
    const left = stale.filter((e) => pagesPublish(["--delete", e.id, "--visibility", e.visibility]).status !== 0);
    if (left.length < stale.length) writeSidecar(sidecar, current, left);
    result.old_copy = left.length
      ? `delete failed; ${left.map((e) => e.url ?? e.id).join(", ")} still up, retried on the next publish`
      : `deleted from the ${[...new Set(stale.map((e) => e.visibility))].join(" and ")} host`;
  }
  if (gate.destination === "private" && landed === "public") {
    return { exit: 1, result: { ...result, reason: `the gate chose the private host (${gate.reason}) but pages-publish put the page on the public host; take down ${url}` } };
  }
  return { exit: 0, result };
}

function main(argv) {
  const [page, ...rest] = argv;
  let factsPath = null;
  let dataDir = null;
  const extraRepos = [];
  let badFlag = !page || page.startsWith("--");
  for (let i = 0; i < rest.length && !badFlag; i += 2) {
    const [flag, val] = [rest[i], rest[i + 1]];
    if (flag === "--facts" && val && !val.startsWith("--")) factsPath = val;
    else if (flag === "--data-dir" && val && !val.startsWith("--")) dataDir = val;
    else if (flag === "--source-repo" && val && !val.startsWith("--")) extraRepos.push(val);
    else badFlag = true;
  }
  const ok = !badFlag && factsPath && isAbsolute(dataDir ?? "");
  if (!ok || !existsSync(page)) {
    process.stderr.write("usage: publish-hosted.mjs <page> --facts <facts.json> --data-dir <absolute dir> [--source-repo <owner/repo>]...\n");
    return 2;
  }
  const target = prFromFacts(factsPath);
  if (!target) {
    process.stdout.write(`${JSON.stringify({ medium: "file", reason: "the facts file names no pull request URL this script can read; nothing was published" }, null, 2)}\n`);
    return 2;
  }
  const { exit, result } = publishHosted({ ...target, page: resolve(page), dataDir, factsPath, extraRepos });
  process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
  return exit;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exitCode = main(process.argv.slice(2));
}
