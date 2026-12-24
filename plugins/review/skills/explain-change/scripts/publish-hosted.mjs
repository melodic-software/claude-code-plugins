#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { dirname, isAbsolute, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

import { pluginUrl } from "./plugin-root.mjs";
import { isPublishablePage, scanTextOf } from "./publishable-page.mjs";
import { effectiveVisibility, lookupVisibility, prFromFacts } from "./repo-visibility.mjs";

const { publishGate } = await import(pluginUrl("lib/publish-gate.mjs").href);

const ID = /^[A-Za-z0-9_-]{22}$/;
const VISIBILITIES = ["public", "private"];

const valid = (e) => ID.test(e?.id) && VISIBILITIES.includes(e?.visibility);
const entry = ({ id, visibility, url }) => ({ id, visibility, url });

const readSidecar = (path) => {
  try {
    const old = JSON.parse(readFileSync(path, "utf8"));
    if (!valid(old)) return null;
    return {
      ...entry(old),
      stale: (Array.isArray(old.stale) ? old.stale : []).filter(valid).map(entry),
    };
  } catch {
    return null;
  }
};

function writeSidecar(path, current, stale) {
  mkdirSync(dirname(path), { recursive: true, mode: 0o700 });
  const temp = `${path}.tmp`;
  writeFileSync(temp, `${JSON.stringify(stale.length ? { ...current, stale } : current)}\n`, {
    mode: 0o600,
  });
  renameSync(temp, path);
}

const pagesPublish = (args) =>
  spawnSync("pages-publish", args, { encoding: "utf8", stdio: ["ignore", "pipe", "inherit"] });

export function publishHosted({
  page,
  host,
  repo,
  pr,
  dataDir,
  factsPath = null,
  extraRepos = [],
  lookup = lookupVisibility,
}) {
  const html = readFileSync(page, "utf8");
  if (!isPublishablePage(html)) {
    return {
      exit: 2,
      result: { medium: "file", reason: "not a page the builder made for publishing" },
    };
  }
  const visibility = effectiveVisibility({ host, repo, pr }, factsPath, { extraRepos, lookup });
  const gate = publishGate({
    explicit: false,
    visibility,
    text: scanTextOf(html),
    subject: "page",
    medium: "hosted",
  });
  if (gate.medium !== "hosted") return { exit: 4, result: gate };

  const [owner, name] = repo.split("/");
  const key =
    host && host.toLowerCase() !== "github.com"
      ? `${host.toLowerCase()}__${owner}__${name}`
      : `${owner}__${name}`;
  const sidecar = join(dataDir, "hosted", `${key}__${pr}.json`);
  const old = readSidecar(sidecar);
  const args = [page, "--visibility", gate.destination];
  const replacing = old?.visibility === gate.destination;
  let run = pagesPublish(replacing ? [...args, "--id", old.id] : args);
  if (replacing && !run.error && run.status === 6) run = pagesPublish(args);
  const failed = (reason) => ({ exit: 1, result: { medium: "file", reason } });
  if (run.error)
    return failed(`pages-publish did not run (${run.error.code ?? run.error.message})`);
  if (run.status === 4)
    return {
      exit: 4,
      result: { medium: "file", reason: "pages-publish refused credential-shaped content" },
    };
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
    const left = stale.filter(
      (e) => pagesPublish(["--delete", e.id, "--visibility", e.visibility]).status !== 0,
    );
    if (left.length < stale.length) writeSidecar(sidecar, current, left);
    result.old_copy = left.length
      ? `delete failed; ${left.map((e) => e.url ?? e.id).join(", ")} still up, retried on the next publish`
      : `deleted from the ${[...new Set(stale.map((e) => e.visibility))].join(" and ")} host`;
  }
  if (gate.destination === "private" && landed === "public") {
    return {
      exit: 1,
      result: {
        ...result,
        reason: `the gate chose the private host (${gate.reason}) but pages-publish put the page on the public host; take down ${url}`,
      },
    };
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
    process.stderr.write(
      "usage: publish-hosted.mjs <page> --facts <facts.json> --data-dir <absolute dir> [--source-repo <owner/repo>]...\n",
    );
    return 2;
  }
  const target = prFromFacts(factsPath);
  if (!target) {
    process.stdout.write(
      `${JSON.stringify({ medium: "file", reason: "the facts file names no pull request URL this script can read; nothing was published" }, null, 2)}\n`,
    );
    return 2;
  }
  const { exit, result } = publishHosted({
    ...target,
    page: resolve(page),
    dataDir,
    factsPath,
    extraRepos,
  });
  process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
  return exit;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exitCode = main(process.argv.slice(2));
}
