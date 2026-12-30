#!/usr/bin/env node
import { existsSync, readFileSync } from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { readDefaultBranchTip, requireBehindTip } from "../lib/default-branch-tip.mjs";
import { createGitHub } from "../lib/github-client.mjs";
import { print } from "../lib/step-runtime.mjs";
import {
  escapeCommand,
  ghDownload,
  newestTrustedRun,
  sharedReads,
  writeAtomic,
} from "./rotation.mjs";

export { writeAtomic };

export const MAP_ARTIFACT = "pr-merge-head-refs";
export const MAP_FILE = "head-refs.json";
const VERSION = 1;
export const REPO = /^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/;
const ID = /^[1-9][0-9]{0,15}$/;
const SHA = /^[0-9a-f]{40}$/;
const RECORD_SECTION = "fail-head-ref";

export const isObject = (value) =>
  value !== null && typeof value === "object" && !Array.isArray(value);

export function parseMap(text, repo) {
  const data = JSON.parse(text);
  if (
    !isObject(data) ||
    data.version !== VERSION ||
    data.repo !== repo ||
    !isObject(data.head_refs)
  ) {
    throw new Error("the head-ref map has an unexpected shape");
  }
  for (const [id, ref] of Object.entries(data.head_refs)) {
    if (!ID.test(id) || typeof ref !== "string") {
      throw new Error("the head-ref map holds an entry of another shape");
    }
  }
  return data.head_refs;
}

const serialize = (repo, refs) => JSON.stringify({ version: VERSION, repo, head_refs: refs });

let mainTip;
export function forgetMainTip() {
  mainTip = undefined;
}

export async function onMain({ repo, actions, sha, env = process.env }) {
  if (!SHA.test(sha ?? "")) return false;
  const listed = env.PR_MERGE_MAIN_TIP ?? "";
  mainTip ??= SHA.test(listed)
    ? Promise.resolve(listed)
    : readDefaultBranchTip(actions, repo, "main", "off-main");
  try {
    await requireBehindTip(actions, repo, sha, await mainTip, "off-main");
    return true;
  } catch {
    return false;
  }
}

export function carriedReader({ repo, env, actions, download, name, file }) {
  return {
    repo,
    runId: String(env.GITHUB_RUN_ID),
    actions:
      actions ??
      createGitHub({ token: env.ACTIONS_TOKEN, apiUrl: env.GITHUB_API_URL || undefined }),
    download:
      download ??
      ghDownload({
        repo,
        token: env.ACTIONS_TOKEN,
        dir: env.RUNNER_TEMP,
        name,
        file,
        shared: env.PR_MERGE_READS_PATH,
      }),
    shared: env.PR_MERGE_READS_PATH,
    workflow: env.CARRY_WORKFLOW_PATH ?? "",
  };
}

export async function readCarried(
  { repo, runId, actions: client, download, shared, workflow = "" },
  name,
  parse,
) {
  const actions = sharedReads(client, shared);
  const accept = (run) => onMain({ repo, actions, sha: run.head_sha });
  const run = await newestTrustedRun({ repo, runId, actions, name, accept, workflow });
  return run === undefined ? undefined : { run, value: parse(download(run), repo) };
}

export async function readMap(reader) {
  const found = await readCarried(reader, MAP_ARTIFACT, parseMap);
  return found && { run: found.run, refs: found.value };
}

export function nextMap({ previous = {}, runCache, listing, repo }) {
  const listed = new Set(
    (Array.isArray(listing?.artifacts) ? listing.artifacts : [])
      .filter((a) => Object.is(a?.expired, false) && Number.isSafeInteger(a.id) && a.id > 0)
      .map((a) => String(a.id)),
  );
  const refs = {};
  for (const [id, ref] of Object.entries(previous)) {
    if (listed.has(id)) refs[id] = ref;
  }
  const downloaded = isObject(runCache?.[RECORD_SECTION]) ? runCache[RECORD_SECTION] : {};
  for (const [key, entry] of Object.entries(downloaded)) {
    const id = key.slice(repo.length + 1);
    if (!key.startsWith(`${repo}|`) || !ID.test(id) || !listed.has(id) || !isObject(entry?.value))
      continue;
    const ref = entry.value.head_ref;
    refs[id] = typeof ref === "string" ? ref : "";
  }
  return refs;
}

async function runReadMode({ repo, env, actions, download, log }) {
  const found = await readMap(
    carriedReader({ repo, env, actions, download, name: MAP_ARTIFACT, file: MAP_FILE }),
  );
  if (found === undefined) {
    log("no earlier head-ref map; the gate downloads each untied FAIL");
    return;
  }
  writeAtomic(env.HEAD_REFS_PATH, serialize(repo, found.refs));
  log(`head-ref map of run ${found.run}: ${Object.keys(found.refs).length} artifacts`);
}

export function readListing(path) {
  if (!existsSync(path ?? "")) return undefined;
  const listing = JSON.parse(readFileSync(path, "utf8"));
  if (!Array.isArray(listing?.artifacts))
    throw new Error("the saved artifact listing has an unexpected shape");
  return listing;
}

function readPreviousMap(path, repo, log) {
  if (!path || !existsSync(path)) return undefined;
  try {
    return parseMap(readFileSync(path, "utf8"), repo);
  } catch (error) {
    log(
      `::warning title=head-ref map::the map read before the gate is dropped: ${escapeCommand(error?.message ?? error)}`,
    );
    return undefined;
  }
}

function runWriteMode({ repo, env, log }) {
  const listing = readListing(env.BABYSIT_VERIFY_LISTING);
  const previous = readPreviousMap(env.HEAD_REFS_PATH, repo, log);
  if (listing === undefined && previous === undefined) {
    log("no saved artifact listing and no head-ref map to carry");
    return;
  }
  if (listing === undefined) {
    writeAtomic(env.HEAD_REFS_OUT, serialize(repo, previous));
    log(
      `no saved artifact listing; the head-ref map is carried as it is: ${Object.keys(previous).length} artifacts`,
    );
    return;
  }
  const runCache = existsSync(env.BABYSIT_RUN_CACHE ?? "")
    ? JSON.parse(readFileSync(env.BABYSIT_RUN_CACHE, "utf8"))
    : {};
  const refs = nextMap({ previous, runCache, listing, repo });
  writeAtomic(env.HEAD_REFS_OUT, serialize(repo, refs));
  log(`head-ref map for the next run: ${Object.keys(refs).length} artifacts`);
}

export async function main({
  mode = process.argv[2],
  env = process.env,
  actions,
  download,
  log = print,
} = {}) {
  const repo = env.GITHUB_REPOSITORY ?? "";
  try {
    if (!REPO.test(repo)) throw new Error("GITHUB_REPOSITORY is not owner/repo");
    if (mode === "read") {
      await runReadMode({ repo, env, actions, download, log });
    } else if (mode === "write") {
      runWriteMode({ repo, env, log });
    } else {
      throw new Error("the mode is read or write");
    }
  } catch (error) {
    log(
      `::warning title=head-ref map::${escapeCommand(error?.message ?? error)}; the gate downloads each untied FAIL`,
    );
  }
  return 0;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  process.exitCode = await main();
}
