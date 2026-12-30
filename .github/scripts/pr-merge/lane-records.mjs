#!/usr/bin/env node
import { existsSync, readFileSync, rmSync } from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { print } from "../lib/step-runtime.mjs";
import {
  carriedReader,
  isObject,
  REPO,
  readCarried,
  readListing,
  writeAtomic,
} from "./head-ref-map.mjs";
import { escapeCommand } from "./rotation.mjs";

export const RECORDS_ARTIFACT = "pr-merge-lane-records";
export const RECORDS_FILE = "lane-records.json";
const VERSION = 1;
const NAME = /^pr-merge-(?:dispatched-[1-9][0-9]{0,15}|rerun-[1-9][0-9]{0,15}-attempt-2)$/;
const ZONED = /(Z|[+-]\d\d:\d\d)$/;

const dated = (value) =>
  typeof value === "string" && ZONED.test(value) && !Number.isNaN(Date.parse(value));

export function parseRecords(text, repo) {
  const data = JSON.parse(text);
  if (
    !isObject(data) ||
    data.version !== VERSION ||
    data.repo !== repo ||
    !isObject(data.records)
  ) {
    throw new Error("the lane records file has an unexpected shape");
  }
  for (const [name, entry] of Object.entries(data.records)) {
    if (
      !NAME.test(name) ||
      !isObject(entry) ||
      !dated(entry.created_at) ||
      !dated(entry.expires_at) ||
      !Number.isSafeInteger(entry.artifact) ||
      entry.artifact <= 0 ||
      !isObject(entry.sender) ||
      !Number.isSafeInteger(entry.sender.id) ||
      entry.sender.status !== "completed"
    ) {
      throw new Error(`the lane records file holds ${name}, an entry of another shape`);
    }
  }
  return data.records;
}

const serialize = (repo, records) => JSON.stringify({ version: VERSION, repo, records });

export async function readRecords(reader) {
  const found = await readCarried(reader, RECORDS_ARTIFACT, parseRecords);
  return found && { run: found.run, records: found.value };
}

export function nextRecords({ records, listing, now }) {
  const listed =
    listing &&
    new Map(
      (Array.isArray(listing.artifacts) ? listing.artifacts : [])
        .filter((a) => Object.is(a?.expired, false) && Number.isSafeInteger(a.id))
        .map((a) => [a.id, a]),
    );
  return Object.fromEntries(
    Object.entries(records).filter(([name, entry]) => {
      if (!(Date.parse(entry.expires_at) > now)) return false;
      if (!listed) return true;
      const artifact = listed.get(entry.artifact);
      return artifact?.name === name && artifact.workflow_run?.id === entry.sender.id;
    }),
  );
}

async function runReadMode({ repo, env, actions, download, log }) {
  const found = await readRecords(
    carriedReader({ repo, env, actions, download, name: RECORDS_ARTIFACT, file: RECORDS_FILE }),
  );
  if (found === undefined) {
    log("no earlier lane records; the post-merge check reads each record");
    return;
  }
  writeAtomic(env.LANE_RECORDS_PATH, serialize(repo, found.records));
  log(`lane records of run ${found.run}: ${Object.keys(found.records).length}`);
}

function runWriteMode({ repo, env, now, log }) {
  if (!env.LANE_RECORDS_PATH || !existsSync(env.LANE_RECORDS_PATH)) {
    log("no lane records to keep");
    return;
  }
  const records = parseRecords(readFileSync(env.LANE_RECORDS_PATH, "utf8"), repo);
  const listing = readListing(env.BABYSIT_VERIFY_LISTING);
  if (listing === undefined)
    log("no saved artifact listing; lane records are kept by expiry alone");
  const kept = nextRecords({ records, listing, now });
  writeAtomic(env.LANE_RECORDS_OUT, serialize(repo, kept));
  log(`lane records for the next run: ${Object.keys(kept).length}`);
}

export async function main({
  mode = process.argv[2],
  env = process.env,
  actions,
  download,
  now = Date.now(),
  log = print,
} = {}) {
  const repo = env.GITHUB_REPOSITORY ?? "";
  try {
    if (mode === "read" && env.LANE_RECORDS_PATH) rmSync(env.LANE_RECORDS_PATH, { force: true });
    if (!REPO.test(repo)) throw new Error("GITHUB_REPOSITORY is not owner/repo");
    if (mode === "read") {
      await runReadMode({ repo, env, actions, download, log });
    } else if (mode === "write") {
      runWriteMode({ repo, env, now, log });
    } else {
      throw new Error("the mode is read or write");
    }
  } catch (error) {
    log(
      `::warning title=lane records::${escapeCommand(error?.message ?? error)}; the post-merge check reads each record`,
    );
  }
  return 0;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  process.exitCode = await main();
}
