#!/usr/bin/env node

import { spawnAsync } from "@melodic-software/video-digestion/shared/process";
import { writeStderr, writeStdout } from "@melodic-software/video-digestion/shared/terminal";

import { classifyErrorDetail, UnsupportedSourceError } from "../adapters/adapter-contract.js";
import { resolveSourceAdapter } from "../adapters/registry.js";
import { runMain } from "../lib/run-main.js";
import { parseTimeRangeArgs, rangedSliceKey } from "../lib/time-range.js";
import { adapterSourceDeclarations } from "./acquire.js";
import { spawnFailureDetail } from "./acquire-with-retry.js";
import { resolveYtDlpAuthArgs } from "./build-yt-dlp-args.js";
import { spawnYtDlpWithAuthFallback } from "./spawn-yt-dlp-with-auth-fallback.js";

export const PREFLIGHT_FIELD_SEP = String.fromCharCode(0x1f);

export const PREFLIGHT_PRINT_TEMPLATE = [
  "%(id)s",
  "%(title)s",
  "%(channel)s",
  "%(uploader_id)s",
  "%(description&D|)s",
  "%(repost_count)s",
  "%(comment_count)s",
  "%(like_count)s",
  "%(live_status)s",
].join(PREFLIGHT_FIELD_SEP);

const LIVE_STATUS_FIELD = 8;

const STREAM_PROCESSING_STATUSES = new Set(["is_live", "post_live"]);

export const MAX_QUEUE_TITLE_CHARS = 60;

const YT_DLP_NULL_FIELD = "NA";

/**
 * @param {string} text
 * @returns {string}
 */
export function escapeTableCell(text) {
  return (text ?? "").replace(/\s+/g, " ").trim().replace(/[\\|]/g, "\\$&");
}

/**
 * @param {string} text
 * @param {number} [max]
 * @returns {string}
 */
export function truncateTitle(text, max = MAX_QUEUE_TITLE_CHARS) {
  const safe = text ?? "";
  const chars = [...safe];
  if (chars.length <= max) {
    return safe;
  }
  return `${chars.slice(0, max - 1).join("")}…`;
}

/**
 * @param {string} channel
 * @param {string} handle
 * @returns {string}
 */
export function formatChannel(channel, handle) {
  if (channel && handle) {
    return `${channel} (${handle})`;
  }
  return channel || handle || "";
}

/**
 * @param {string} value
 * @returns {string}
 */
function normalizeField(value) {
  const trimmed = (value ?? "").trim();
  return trimmed === YT_DLP_NULL_FIELD ? "" : trimmed;
}

/**
 * @param {string} text
 * @returns {string}
 */
function firstNonEmptyLine(text) {
  return (
    (text ?? "")
      .split(/\r?\n/)
      .map((entry) => entry.trim())
      .find((entry) => entry.length > 0) ?? ""
  );
}

/**
 * @param {string} stdout
 * @returns {{ id: string, title: string, channel: string, handle: string }}
 */
export function parsePreflightLine(stdout) {
  const line = firstNonEmptyLine(stdout);
  const [id = "", title = "", channel = "", handle = ""] = line.split(PREFLIGHT_FIELD_SEP);
  return {
    id: normalizeField(id),
    title: normalizeField(title),
    channel: normalizeField(channel),
    handle: normalizeField(handle),
  };
}

/**
 * @param {string} stdout
 * @returns {boolean}
 */
export function isEmptyPostShell(stdout) {
  const fields = firstNonEmptyLine(stdout).split(PREFLIGHT_FIELD_SEP);
  if (fields.length < 8) {
    return false;
  }
  return fields.slice(2, 8).every((field) => normalizeField(field) === "");
}

/**
 * @param {string} stdout
 * @returns {string}
 */
export function parsePreflightLiveStatus(stdout) {
  return normalizeField(firstNonEmptyLine(stdout).split(PREFLIGHT_FIELD_SEP)[LIVE_STATUS_FIELD]);
}

/**
 * @param {string} detail
 * @param {import('../adapters/adapter-contract.js').SourceErrorPatterns} errorPatterns
 * @returns {'unavailable' | 'transient'}
 */
export function classifyPreflightFailure(detail, errorPatterns) {
  return classifyErrorDetail(errorPatterns, detail) === "fatal" ? "unavailable" : "transient";
}

/**
 * @param {string} url
 * @param {{ env?: NodeJS.ProcessEnv, authOverride?: import('./build-yt-dlp-args.js').YtDlpAuthOverride, source?: import('./build-yt-dlp-args.js').YtDlpSourceOptions }} [options]
 * @returns {string[]}
 */
export function buildPreflightArgs(
  url,
  { env = process.env, authOverride = {}, source = {} } = {},
) {
  return [
    "--skip-download",
    "--no-warnings",
    "--no-playlist",
    ...(source.allowedExtractors ? ["--use-extractors", source.allowedExtractors] : []),
    ...(source.ignoreNoFormatsError ? ["--ignore-no-formats-error"] : []),
    "--print",
    PREFLIGHT_PRINT_TEMPLATE,
    ...resolveYtDlpAuthArgs(env, authOverride, Boolean(source.allowBrowserCookieProfileFallback)),
    "--",
    url,
  ];
}

/**
 * @param {string} detail
 * @returns {string}
 */
function summarizeDetail(detail) {
  const cleaned = firstNonEmptyLine(detail).replace(/^ERROR:\s*/i, "");
  return cleaned.length > 120 ? `${cleaned.slice(0, 119)}…` : cleaned;
}

/**
 * @typedef {Object} PreflightResult
 * @property {string} url
 * @property {string|null} videoId
 * @property {string|null} queueKey
 * @property {boolean} ok
 * @property {'ok'|'unavailable'|'transient'|'invalid-url'} status
 * @property {'enqueue'|'reject'} action
 * @property {string} note
 * @property {string} reason
 * @property {string} title
 * @property {string} channel
 * @property {string} handle
 * @property {string} displayTitle
 * @property {string} displayChannel
 * @property {string} liveStatus
 */

/**
 * @param {Pick<PreflightResult, 'url' | 'videoId' | 'ok' | 'status' | 'action'> & Partial<Omit<PreflightResult, 'queueKey'>> & { timeRange?: import('../lib/time-range.js').TimeRange|null }} fields
 * @returns {PreflightResult}
 */
function preflightResult({
  url,
  videoId,
  timeRange = null,
  ok,
  status,
  action,
  note = "",
  reason = "",
  title = "",
  channel = "",
  handle = "",
  displayTitle = "",
  displayChannel = "",
  liveStatus = "",
}) {
  return {
    url,
    videoId,
    queueKey: videoId === null ? null : rangedSliceKey(videoId, timeRange),
    ok,
    status,
    action,
    note,
    reason,
    title,
    channel,
    handle,
    displayTitle,
    displayChannel,
    liveStatus,
  };
}

/**
 * @typedef {Object} PreflightDeps
 * @property {(command: string, args: string[], options?: object) => ReturnType<typeof spawnAsync>} [spawn]
 * @property {NodeJS.ProcessEnv} [env]
 */

/**
 * @param {string} url
 * @param {PreflightDeps} [deps]
 * @param {{ timeRange?: import('../lib/time-range.js').TimeRange|null }} [options]
 * @returns {Promise<PreflightResult>}
 */
export async function preflightVideo(url, deps = {}, { timeRange = null } = {}) {
  const { spawn = spawnAsync, env = process.env } = deps;

  /** @param {string} note @param {string} reason @returns {PreflightResult} */
  const rejectInvalid = (note, reason) =>
    preflightResult({
      url,
      videoId: null,
      ok: false,
      status: "invalid-url",
      action: "reject",
      note: escapeTableCell(note),
      reason: escapeTableCell(reason),
    });

  /** @type {import('../adapters/adapter-contract.js').SourceAdapter} */
  let adapter;
  try {
    adapter = resolveSourceAdapter(url);
  } catch (error) {
    if (error instanceof UnsupportedSourceError) {
      return rejectInvalid(
        `unsupported source (supported: ${error.supportedHosts.join(", ")})`,
        error.message,
      );
    }
    throw error;
  }

  const decision = adapter.acceptForEnqueue(url);
  if (!decision.ok) {
    return rejectInvalid(decision.note ?? "rejected by source adapter", decision.reason ?? "");
  }
  if (timeRange && !adapter.capabilities.timeRange) {
    const message = `--from/--to are not supported for ${adapter.id} sources`;
    return rejectInvalid(message, message);
  }
  const videoId = decision.key ?? adapter.extractSliceKey(url, null);
  /** @param {Omit<Parameters<typeof preflightResult>[0], 'url' | 'videoId' | 'timeRange'>} fields */
  const row = (fields) => preflightResult({ url, videoId, timeRange, ...fields });

  const claim = adapter.matchUrl(url);
  if (!claim) {
    return rejectInvalid(
      "not claimed by source adapter",
      "the owning adapter declined to claim this URL",
    );
  }
  const sourceDeclarations = adapterSourceDeclarations(adapter);
  const buildArgs = (
    /** @type {import('./build-yt-dlp-args.js').YtDlpAuthOverride} */ authOverride = {},
  ) => buildPreflightArgs(claim.canonicalUrl, { env, authOverride, source: sourceDeclarations });
  const result = await spawnYtDlpWithAuthFallback(spawn, buildArgs, {
    env,
    source: sourceDeclarations,
  });

  const mediaOptional = Boolean(adapter.capabilities.mediaOptional);

  if (result.success && mediaOptional && isEmptyPostShell(result.stdout)) {
    return row({
      ok: false,
      status: "unavailable",
      action: "reject",
      reason: "post removed or nonexistent (no uploader, description or counts)",
    });
  }

  if (result.success) {
    const { title, channel, handle } = parsePreflightLine(result.stdout);
    const liveStatus = parsePreflightLiveStatus(result.stdout);
    return row({
      ok: true,
      status: "ok",
      action: "enqueue",
      note: STREAM_PROCESSING_STATUSES.has(liveStatus)
        ? `live stream (${liveStatus}): captions may follow post-stream processing`
        : "",
      liveStatus,
      title,
      channel,
      handle,
      displayTitle: escapeTableCell(truncateTitle(title)),
      displayChannel: escapeTableCell(formatChannel(channel, handle)),
    });
  }

  const detail = spawnFailureDetail(result);
  if (mediaOptional && adapter.isMedialessRefusal?.(detail)) {
    return row({
      ok: true,
      status: "ok",
      action: "enqueue",
      note: "link post, no video (empty media)",
    });
  }
  const status = classifyPreflightFailure(detail, adapter.errorPatterns);
  const reason = escapeTableCell(summarizeDetail(detail));
  return row({
    ok: false,
    status,
    action: status === "unavailable" ? "reject" : "enqueue",
    note: status === "unavailable" ? "" : `preflight: ${reason || "needs auth/cookies"}`,
    reason,
  });
}

/**
 * @param {string[]} urls
 * @param {PreflightDeps} [deps]
 * @param {{ timeRange?: import('../lib/time-range.js').TimeRange|null }} [options]
 * @returns {Promise<PreflightResult[]>}
 */
export async function preflightVideos(urls, deps = {}, options = {}) {
  /** @type {PreflightResult[]} */
  const results = [];
  for (const url of urls) {
    results.push(await preflightVideo(url, deps, options));
  }
  return results;
}

const RANGE_FLAGS = new Set(["--from", "--to"]);

/**
 * @param {string[]} args
 * @returns {{ ok: true, urls: string[], timeRange: import('../lib/time-range.js').TimeRange|null } | { ok: false, error: string }}
 */
export function parsePreflightArgs(args) {
  const rangeArg = parseTimeRangeArgs(args);
  if (!rangeArg.ok) return rangeArg;
  const urls = args.filter(
    (arg, index) => arg.length > 0 && !RANGE_FLAGS.has(arg) && !RANGE_FLAGS.has(args[index - 1]),
  );
  if (rangeArg.range && urls.length !== 1) {
    return { ok: false, error: "--from/--to take exactly one URL" };
  }
  return { ok: true, urls, timeRange: rangeArg.range };
}

/**
 * @param {string[]} argv
 * @returns {Promise<number>}
 */
async function main(argv) {
  const parsed = parsePreflightArgs(argv.slice(2));
  if (!parsed.ok) {
    writeStderr(parsed.error);
    return 1;
  }
  const { urls, timeRange } = parsed;
  if (urls.length === 0) {
    writeStderr(
      "Usage: preflight-metadata.js <video-url> [<video-url>...] | <video-url> [--from <h:mm:ss>] [--to <h:mm:ss>]",
    );
    return 1;
  }

  const results = await preflightVideos(urls, {}, { timeRange });
  writeStdout(JSON.stringify(results, null, 2));

  return results.some((entry) => entry.action === "reject") ? 2 : 0;
}

runMain(import.meta.url, main);
