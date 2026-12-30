import fs from "node:fs/promises";
import path from "node:path";

import { spawnAsync } from "@melodic-software/video-digestion/shared/process";
import { fail, ok } from "@melodic-software/video-digestion/shared/result";

import {
  adapterSourceDeclarations,
  listWorkDirFiles,
  resolveAcquirePhaseGapMs,
  resolveMediaArtifacts,
  spawnAcquirePass,
} from "../acquisition/acquire.js";
import { sleepMs } from "../acquisition/acquire-retry-policy.js";
import { withAcquireThrottle } from "../acquisition/acquire-throttle.js";
import { spawnFailureDetail } from "../acquisition/acquire-with-retry.js";
import { selectCaptionFile } from "../acquisition/select-caption.js";
import { deduplicateHarvestedLinks, linksFromText } from "../harvesting/harvest-links.js";
import {
  createAcquisitionEnvelope,
  createSourceAdapter,
  hostnameMatches,
} from "./adapter-contract.js";

/**
 * @import { AcquireContext, AcquireOutcome, EnqueueDecision, SourceAdapterSpec,
 *   SourceMetadata, UrlClaim } from './adapter-contract.js'
 */
/**
 * @import { AcquisitionMode, YtDlpSourceOptions }
 *   from '../acquisition/build-yt-dlp-args.js'
 */
/** @import { SpawnResult } from '../acquisition/acquire-with-retry.js' */
/** @import { HarvestedLink } from '../harvesting/models.js' */

export const X_EXTRACTOR_NAME = "twitter";

export const X_ALLOWED_EXTRACTORS = "twitter.*";

// yt-dlp's refusal: https://github.com/yt-dlp/yt-dlp/blob/2026.07.04/yt_dlp/YoutubeDL.py#L1724
const DELEGATION_REFUSAL_PATTERN = /^ERROR: No suitable extractor found for URL (?<url>\S+)$/m;

/**
 * @param {string} stderr
 * @returns {string|null}
 */
export function parseDelegationRefusal(stderr) {
  const match = DELEGATION_REFUSAL_PATTERN.exec(stderr);
  const refusedUrl = match?.groups?.url;
  if (!refusedUrl) return null;
  return parseXStatusUrl(refusedUrl) ? null : refusedUrl;
}

// yt-dlp's warning: https://github.com/yt-dlp/yt-dlp/blob/2026.07.04/yt_dlp/extractor/twitter.py#L1200
export const X_SYNDICATION_DEGRADATION_WARNING =
  "Rate-limit exceeded; falling back to syndication endpoint";

export const X_DEGRADED_ACQUISITION_PREFIX = "X acquisition degraded";

export const X_UNAVAILABLE_ACQUISITION_PREFIX = "X post unavailable";

/** @type {readonly RegExp[]} */
export const X_FATAL_PATTERNS = Object.freeze([
  /No video could be found in this tweet/,
  /No video formats found/,
  /Unsupported URL:/,
  /Media #\d+ is not a video/,
  /Video #\d+ is unavailable/,
]);

// yt-dlp's login errors: https://github.com/yt-dlp/yt-dlp/blob/2026.07.04/yt_dlp/extractor/twitter.py#L1090-L1092
/** @type {readonly RegExp[]} */
export const X_LOGIN_REQUIRED_PATTERNS = Object.freeze([
  /^ERROR:\s*\[twitter\][^\n]*NSFW tweet requires authentication/im,
  /^ERROR:\s*\[twitter\][^\n]*You are not authorized to view this protected tweet/im,
  /^ERROR:\s*\[twitter\][^\n]*\bnot authorized\b/im,
]);

/** @type {readonly RegExp[]} */
export const X_RETRYABLE_PATTERNS = Object.freeze([
  /Rate-limit exceeded; falling back to syndication endpoint/,
]);

const X_SUB_LANGS = "en.*,und,-live_chat";

/** @type {import('../acquisition/select-caption.js').CaptionClass} */
const X_CAPTION_CLASS = "platform-asr";

const X_WORD_TIMING_TAG_MARKER = "<X-word-ms";

const TAGGED_CAPTION_BACKUP_SUFFIX = ".tagged-original";

const X_OWNED_HOSTS = Object.freeze(["x.com", "twitter.com"]);

// yt-dlp's status path: https://github.com/yt-dlp/yt-dlp/blob/2026.07.04/yt_dlp/extractor/twitter.py#L271
const X_STATUS_PATH_PATTERN =
  /^\/(?:(?<handle>i\/web|[^/]+)\/status|statuses)\/(?<statusId>\d{1,25})(?:\/(?:video|photo)\/(?<mediaIndex>\d{1,3}))?\/?$/;

const X_HANDLE_PATTERN = /^[A-Za-z0-9_]{1,20}$/;

const TWITTER_SNOWFLAKE_EPOCH_MS = 1288834974657n;
const SNOWFLAKE_TIMESTAMP_SHIFT = 22n;

const SNOWFLAKE_ALIAS_THRESHOLD_MS = 60 * 60 * 1000;

/**
 * @typedef {Object} XStatusUrlParts
 * @property {string} statusId
 * @property {string|null} handle
 * @property {number|null} mediaIndex
 */

/**
 * @param {string} value
 * @returns {URL|null}
 */
function parseHttpUrl(value) {
  /** @type {URL} */
  let parsed;
  try {
    parsed = new URL(value);
  } catch {
    return null;
  }
  return parsed.protocol === "https:" || parsed.protocol === "http:" ? parsed : null;
}

/**
 * @param {string} url
 * @returns {XStatusUrlParts|null}
 */
export function parseXStatusUrl(url) {
  const parsed = parseHttpUrl(url);
  if (!parsed) {
    return null;
  }
  if (!X_OWNED_HOSTS.some((host) => hostnameMatches(parsed.hostname, host))) {
    return null;
  }
  const match = X_STATUS_PATH_PATTERN.exec(parsed.pathname);
  if (!match?.groups) {
    return null;
  }
  const rawHandle = match.groups.handle;
  const handle =
    rawHandle && rawHandle !== "i" && X_HANDLE_PATTERN.test(rawHandle)
      ? rawHandle.toLowerCase()
      : null;
  const rawIndex = match.groups.mediaIndex;
  return {
    statusId: match.groups.statusId,
    handle,
    mediaIndex: rawIndex ? Number.parseInt(rawIndex, 10) : null,
  };
}

/**
 * @param {XStatusUrlParts} parts
 * @returns {string}
 */
export function canonicalXStatusUrl(parts) {
  const owner = parts.handle ?? "i/web";
  const indexSuffix = parts.mediaIndex === null ? "" : `/video/${parts.mediaIndex}`;
  return `https://x.com/${owner}/status/${parts.statusId}${indexSuffix}`;
}

/**
 * @param {string} id
 * @returns {number|null}
 */
export function snowflakeTimestampMs(id) {
  if (typeof id !== "string" || !/^\d{1,25}$/.test(id)) {
    return null;
  }
  const value = BigInt(id);
  const shifted = value >> SNOWFLAKE_TIMESTAMP_SHIFT;
  if (shifted === 0n) {
    return null;
  }
  return Number(shifted + TWITTER_SNOWFLAKE_EPOCH_MS);
}

/**
 * @typedef {Object} SnowflakeAliasing
 * @property {string} urlStatusId
 * @property {string} resultId
 * @property {number} urlTimestampMs
 * @property {number} resultTimestampMs
 * @property {number} deltaMs
 * @property {boolean} aliasSuspected
 */

/**
 * @param {string} urlStatusId
 * @param {string|null} resultId
 * @returns {SnowflakeAliasing|null}
 */
export function detectSnowflakeAliasing(urlStatusId, resultId) {
  if (!resultId || resultId === urlStatusId) {
    return null;
  }
  const urlTimestampMs = snowflakeTimestampMs(urlStatusId);
  const resultTimestampMs = snowflakeTimestampMs(resultId);
  if (urlTimestampMs === null || resultTimestampMs === null) {
    return null;
  }
  const deltaMs = urlTimestampMs - resultTimestampMs;
  return {
    urlStatusId,
    resultId,
    urlTimestampMs,
    resultTimestampMs,
    deltaMs,
    aliasSuspected: deltaMs > SNOWFLAKE_ALIAS_THRESHOLD_MS,
  };
}

/**
 * @typedef {Object} SyndicationDegradation
 * @property {boolean} warningSeen
 * @property {boolean} countsMissing
 * @property {number} entryCount
 * @property {boolean} possibleMultiMediaCollapse
 */

/**
 * @param {Object} params
 * @param {string} params.stderr
 * @param {Record<string, unknown>|null} params.postInfo
 * @param {number} params.entryCount
 * @param {boolean} [params.countsAuthoritative]
 * @returns {SyndicationDegradation|null}
 */
export function detectSyndicationDegradation({
  stderr,
  postInfo,
  entryCount,
  countsAuthoritative = true,
}) {
  const warningSeen = stderr.includes(X_SYNDICATION_DEGRADATION_WARNING);
  const countsMissing =
    countsAuthoritative &&
    postInfo !== null &&
    postInfo.repost_count == null &&
    postInfo.comment_count == null;
  if (!warningSeen && !countsMissing) {
    return null;
  }
  return {
    warningSeen,
    countsMissing,
    entryCount,
    possibleMultiMediaCollapse: entryCount === 1,
  };
}

/**
 * @param {Record<string, unknown>} postInfo
 * @returns {boolean}
 */
export function isRemovedPostPayload(postInfo) {
  return (
    postInfo.uploader == null &&
    postInfo.uploader_id == null &&
    !postInfo.description &&
    postInfo.repost_count == null &&
    postInfo.comment_count == null &&
    postInfo.like_count == null
  );
}

/**
 * @param {string} srtText
 * @returns {string}
 */
export function convertSrtToVtt(srtText) {
  const cues = srtText
    .replace(/\r\n/g, "\n")
    .trim()
    .split(/\n{2,}/)
    .map((block) => {
      const lines = block.split("\n");
      if (/^\d+$/.test((lines[0] ?? "").trim())) {
        lines.shift();
      }
      return lines.join("\n").replace(/(\d{2}:\d{2}:\d{2}),(\d{3})/g, "$1.$2");
    })
    .filter((block) => block.trim().length > 0);
  return `WEBVTT\n\n${cues.join("\n\n")}\n`;
}

/**
 * @typedef {Object} ParsedInfoFile
 * @property {string} path
 * @property {Record<string, unknown>} info
 */

/**
 * @typedef {Object} InspectedInfoFiles
 * @property {ParsedInfoFile|null} twitterPlaylist
 * @property {ParsedInfoFile[]} twitterVideos
 * @property {ParsedInfoFile[]} twitterMetadataOnly
 * @property {ParsedInfoFile[]} foreign
 * @property {string[]} parseErrors
 */

/**
 * @param {string[]} files
 * @param {(filePath: string) => Promise<string>} readFile
 * @returns {Promise<InspectedInfoFiles>}
 */
async function inspectInfoFiles(files, readFile) {
  /** @type {InspectedInfoFiles} */
  const inspected = {
    twitterPlaylist: null,
    twitterVideos: [],
    twitterMetadataOnly: [],
    foreign: [],
    parseErrors: [],
  };
  for (const filePath of files.filter((entry) => entry.endsWith(".info.json"))) {
    /** @type {unknown} */
    let parsed;
    try {
      parsed = JSON.parse(String(await readFile(filePath)));
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      inspected.parseErrors.push(`${filePath}: ${message}`);
      continue;
    }
    if (!parsed || typeof parsed !== "object") {
      inspected.parseErrors.push(`${filePath}: info JSON is not an object`);
      continue;
    }
    const info = /** @type {Record<string, unknown>} */ (parsed);
    if (info.extractor !== X_EXTRACTOR_NAME) {
      inspected.foreign.push({ path: filePath, info });
      continue;
    }
    if (info._type === "playlist") {
      inspected.twitterPlaylist = { path: filePath, info };
      continue;
    }
    if (Array.isArray(info.formats) && info.formats.length > 0) {
      inspected.twitterVideos.push({ path: filePath, info });
    } else {
      inspected.twitterMetadataOnly.push({ path: filePath, info });
    }
  }
  return inspected;
}

/**
 * @param {ParsedInfoFile[]} twitterVideos
 * @param {ParsedInfoFile|null} twitterPlaylist
 * @returns {ParsedInfoFile[]}
 */
function orderTwitterVideos(twitterVideos, twitterPlaylist) {
  const rawEntries = twitterPlaylist?.info.entries;
  const playlistEntries = Array.isArray(rawEntries) ? rawEntries : null;
  if (playlistEntries) {
    /** @type {Map<string, number>} */
    const order = new Map();
    for (const [index, entry] of playlistEntries.entries()) {
      const id =
        entry && typeof entry === "object"
          ? String(/** @type {Record<string, unknown>} */ (entry).id ?? "")
          : "";
      if (id && !order.has(id)) {
        order.set(id, index);
      }
    }
    return [...twitterVideos].sort(
      (a, b) =>
        (order.get(String(a.info.id)) ?? Number.MAX_SAFE_INTEGER) -
        (order.get(String(b.info.id)) ?? Number.MAX_SAFE_INTEGER),
    );
  }
  return [...twitterVideos].sort((a, b) => {
    const left = String(a.info.id);
    const right = String(b.info.id);
    if (/^\d+$/.test(left) && /^\d+$/.test(right)) {
      const delta = BigInt(left) - BigInt(right);
      return delta < 0n ? -1 : delta > 0n ? 1 : 0;
    }
    return left.localeCompare(right);
  });
}

/**
 * @param {unknown} value
 * @returns {number|null}
 */
function countOrNull(value) {
  return typeof value === "number" && Number.isFinite(value) ? value : null;
}

/**
 * @typedef {Object} BlockedDelegation
 * @property {string} url
 * @property {string} extractor
 */

/**
 * @param {Object} params
 * @param {string} params.statusId
 * @param {Record<string, unknown>|null} params.postInfo
 * @param {SnowflakeAliasing|null} params.aliasing
 * @param {BlockedDelegation[]} params.blockedDelegations
 * @returns {SourceMetadata & Record<string, unknown>}
 */
function buildXPostMetadata({ statusId, postInfo, aliasing, blockedDelegations }) {
  const record = postInfo ?? {};
  /** @type {SourceMetadata & Record<string, unknown>} */
  const metadata = {
    id: typeof record.id === "string" && record.id ? record.id : statusId,
    title: typeof record.title === "string" ? record.title : "",
    description: typeof record.description === "string" ? record.description : "",
    "source:displayId":
      typeof record.display_id === "string" && record.display_id ? record.display_id : statusId,
    "source:counts": {
      likeCount: countOrNull(record.like_count),
      repostCount: countOrNull(record.repost_count),
      commentCount: countOrNull(record.comment_count),
      viewCount: countOrNull(record.view_count),
    },
  };
  if (aliasing) {
    metadata["source:snowflakeAliasing"] = aliasing;
  }
  if (blockedDelegations.length > 0) {
    metadata["source:blockedDelegations"] = blockedDelegations;
  }
  return metadata;
}

/**
 * @param {string[]} files
 * @param {string} mediaId
 * @returns {{ mediaPath: string, captionPaths: string[] }}
 */
function matchEntryArtifacts(files, mediaId) {
  const entryFiles = files.filter((filePath) => path.basename(filePath).startsWith(`${mediaId}.`));
  const { videoPath, captionPaths } = resolveMediaArtifacts(entryFiles, mediaId);
  return { mediaPath: videoPath, captionPaths };
}

/**
 * @typedef {Object} XAcquireDeps
 * @property {(command: string, args: string[], options?: object) => Promise<SpawnResult>} [spawn]
 * @property {(dir: string) => Promise<string[]>} [listFiles]
 * @property {(filePath: string) => Promise<string>} [readFile]
 * @property {(filePath: string, content: string, encoding: string) => Promise<void>} [writeFile]
 * @property {(filePath: string) => Promise<void>} [removeFile]
 * @property {(ms: number) => Promise<void>} [sleep]
 * @property {<T>(fn: () => Promise<T>) => Promise<T>} [withThrottle]
 */

/**
 * @param {string} url
 * @param {AcquireContext} context
 * @returns {Promise<AcquireOutcome>}
 */
export async function acquireXMedia(url, context) {
  const started = Date.now();
  const { workDir, mode } = context;
  const deps = /** @type {XAcquireDeps} */ (context.deps ?? {});
  const {
    spawn = spawnAsync,
    listFiles = listWorkDirFiles,
    readFile = (/** @type {string} */ filePath) => fs.readFile(filePath, "utf8"),
    writeFile = (/** @type {string} */ filePath, /** @type {string} */ content) =>
      fs.writeFile(filePath, content, "utf8"),
    removeFile = (/** @type {string} */ filePath) => fs.rm(filePath, { force: true }),
    sleep = sleepMs,
    withThrottle = withAcquireThrottle,
  } = deps;
  const throttle = /** @type {<T>(fn: () => Promise<T>) => Promise<T>} */ (withThrottle);

  const parts = parseXStatusUrl(url);
  if (!parts) {
    return /** @type {AcquireOutcome} */ (
      fail(`Not an X status URL: ${url}`, "acquire-x-media", { label: url }, Date.now() - started)
    );
  }
  const { statusId } = parts;

  /** @param {string} message @returns {AcquireOutcome} */
  const failX = (message) =>
    /** @type {AcquireOutcome} */ (
      fail(message, "acquire-x-media", { label: statusId }, Date.now() - started)
    );

  /** @param {ReturnType<typeof createAcquisitionEnvelope>} envelope @returns {AcquireOutcome} */
  const okX = (envelope) =>
    /** @type {AcquireOutcome} */ (
      ok(envelope, "acquire-x-media", { label: statusId }, Date.now() - started)
    );

  /** @param {SyndicationDegradation} degradation @returns {AcquireOutcome} */
  const failDegraded = (degradation) =>
    failX(
      `${X_DEGRADED_ACQUISITION_PREFIX} (rate-limited syndication fallback is a partial response, retry later): ${JSON.stringify(degradation)}`,
    );

  const source = adapterSourceDeclarations(adapter);

  /**
   * @param {AcquisitionMode} passMode
   * @param {Partial<YtDlpSourceOptions>} [extraSource]
   */
  const runPass = (passMode, extraSource = {}) =>
    throttle(() =>
      spawnAcquirePass(spawn, url, workDir, {
        mode: passMode,
        source: { ...source, ...extraSource },
      }),
    );

  const probe = await runPass("transcript");
  const probeStderr = probe.stderr ?? "";
  if (!probe.success) {
    const refusedUrl = parseDelegationRefusal(probeStderr);
    if (refusedUrl) {
      const degradation = detectSyndicationDegradation({
        stderr: probeStderr,
        postInfo: null,
        entryCount: 0,
      });
      if (degradation) {
        return failDegraded(degradation);
      }
      const envelope = createAcquisitionEnvelope({
        entries: [],
        metadata: buildXPostMetadata({
          statusId,
          postInfo: null,
          aliasing: null,
          blockedDelegations: [{ url: refusedUrl, extractor: "refused-before-fetch" }],
        }),
        workDir,
        acquireMetrics: { stagedAcquire: true, probeFirst: true, blockedDelegationCount: 1 },
      });
      return okX(envelope);
    }
    return failX(spawnFailureDetail(probe) || "yt-dlp metadata/captions probe failed");
  }
  let stderrLog = probeStderr;
  /** @type {string[]} */
  let files = [];

  /**
   * @returns {Promise<{inspected: InspectedInfoFiles, failure: AcquireOutcome|null}>}
   */
  const inspectAndGate = async () => {
    files = await listFiles(workDir);
    const inspected = await inspectInfoFiles(files, readFile);
    if (inspected.parseErrors.length > 0) {
      return {
        inspected,
        failure: failX(`Invalid info JSON: ${inspected.parseErrors.join("; ")}`),
      };
    }
    if (inspected.foreign.length > 0) {
      const foreignSummary = inspected.foreign
        .map(
          (entry) =>
            `${String(entry.info.extractor ?? "unknown")}: ${String(entry.info.webpage_url ?? entry.info.original_url ?? entry.path)}`,
        )
        .join("; ");
      return {
        inspected,
        failure: failX(
          `Provenance violation: non-twitter extractor result(s) present despite the extractor allow-list — refusing to digest foreign media (${foreignSummary})`,
        ),
      };
    }
    return { inspected, failure: null };
  };

  /**
   * @param {InspectedInfoFiles} inspected
   * @returns {{ info: Record<string, unknown>, countsAuthoritative: boolean }|null}
   */
  const pickPostInfo = (inspected) => {
    if (inspected.twitterPlaylist) {
      return { info: inspected.twitterPlaylist.info, countsAuthoritative: true };
    }
    if (inspected.twitterVideos.length > 0) {
      return { info: inspected.twitterVideos[0].info, countsAuthoritative: false };
    }
    if (inspected.twitterMetadataOnly.length > 0) {
      return { info: inspected.twitterMetadataOnly[0].info, countsAuthoritative: true };
    }
    return null;
  };

  /**
   * @param {InspectedInfoFiles} inspected
   * @param {{ info: Record<string, unknown>, countsAuthoritative: boolean }} post
   * @returns {AcquireOutcome|null}
   */
  const degradationFailure = (inspected, post) => {
    const degradation = detectSyndicationDegradation({
      stderr: stderrLog,
      postInfo: post.info,
      entryCount: inspected.twitterVideos.length,
      countsAuthoritative: post.countsAuthoritative,
    });
    if (!degradation) {
      return null;
    }
    if (!degradation.warningSeen && post.countsAuthoritative && isRemovedPostPayload(post.info)) {
      return failX(
        `${X_UNAVAILABLE_ACQUISITION_PREFIX} (post removed or nonexistent: no uploader, description or counts): ${JSON.stringify(degradation)}`,
      );
    }
    return failDegraded(degradation);
  };

  let gated = await inspectAndGate();
  if (gated.failure) {
    return gated.failure;
  }
  let inspected = gated.inspected;

  let post = pickPostInfo(inspected);
  if (!post) {
    return failX(
      "yt-dlp wrote no info JSON for the post (rate-limited, blocked, or tampered response)",
    );
  }

  const probeDegradation = degradationFailure(inspected, post);
  if (probeDegradation) {
    return probeDegradation;
  }

  let captionCleanup = "none";
  /** @type {Map<string, string>} */
  const taggedContents = new Map();
  for (const filePath of files.filter((entry) => entry.endsWith(".vtt"))) {
    const content = String(await readFile(filePath));
    if (content.includes(X_WORD_TIMING_TAG_MARKER)) {
      taggedContents.set(filePath, content);
    }
  }
  if (taggedContents.size > 0) {
    for (const [filePath, content] of taggedContents) {
      await writeFile(`${filePath}${TAGGED_CAPTION_BACKUP_SUFFIX}`, content, "utf8");
      await removeFile(filePath);
    }
    await sleep(resolveAcquirePhaseGapMs());
    const cleanupPass = await runPass("captions-only", { convertSubs: "srt" });
    stderrLog += `\n${cleanupPass.stderr ?? ""}`;
    files = await listFiles(workDir);
    const mediaIds = inspected.twitterVideos.map((video) => String(video.info.id));
    const srtPaths = files.filter(
      (entry) =>
        entry.endsWith(".srt") && mediaIds.some((id) => path.basename(entry).startsWith(`${id}.`)),
    );
    const unconverted = [...taggedContents.keys()].filter(
      (filePath) => !srtPaths.includes(filePath.replace(/\.vtt$/, ".srt")),
    );
    if (!cleanupPass.success || unconverted.length > 0) {
      const detail = cleanupPass.success
        ? `cleanup pass produced no .srt output for the post's media: ${unconverted
            .map((filePath) => path.basename(filePath))
            .join(", ")}`
        : spawnFailureDetail(cleanupPass);
      return failX(`Caption cleanup failed after word-timing tags were detected: ${detail}`);
    }
    for (const srtPath of srtPaths) {
      await writeFile(
        srtPath.replace(/\.srt$/, ".vtt"),
        convertSrtToVtt(String(await readFile(srtPath))),
        "utf8",
      );
    }
    for (const filePath of taggedContents.keys()) {
      await removeFile(`${filePath}${TAGGED_CAPTION_BACKUP_SUFFIX}`);
    }
    captionCleanup = "converted";
    gated = await inspectAndGate();
    if (gated.failure) {
      return gated.failure;
    }
    inspected = gated.inspected;
  }

  /** @type {number | null} */
  let mediaPassMs = null;
  if (mode !== "transcript" && inspected.twitterVideos.length > 0) {
    await sleep(resolveAcquirePhaseGapMs());
    const mediaStarted = Date.now();
    const mediaPass = await runPass(mode === "audio-only" ? "audio-only" : "video-only");
    if (!mediaPass.success) {
      return failX(spawnFailureDetail(mediaPass) || "yt-dlp media pass failed");
    }
    stderrLog += `\n${mediaPass.stderr ?? ""}`;
    mediaPassMs = Date.now() - mediaStarted;
    gated = await inspectAndGate();
    if (gated.failure) {
      return gated.failure;
    }
    inspected = gated.inspected;
    post = pickPostInfo(inspected) ?? post;
  }

  const finalDegradation = degradationFailure(inspected, post);
  if (finalDegradation) {
    return finalDegradation;
  }

  const postInfo = post.info;
  const resultIdRaw = inspected.twitterVideos[0]?.info.id ?? postInfo.id;
  const aliasingDelta = detectSnowflakeAliasing(
    statusId,
    typeof resultIdRaw === "string" ? resultIdRaw : null,
  );
  const aliasing = aliasingDelta?.aliasSuspected ? aliasingDelta : null;

  const orderedVideos = orderTwitterVideos(inspected.twitterVideos, inspected.twitterPlaylist);
  const entries = orderedVideos.map((video) => {
    const artifacts = matchEntryArtifacts(files, String(video.info.id));
    const captionResult = selectCaptionFile(artifacts.captionPaths, X_CAPTION_CLASS);
    return {
      mediaPath: mode === "transcript" ? "" : artifacts.mediaPath,
      captionPaths: artifacts.captionPaths,
      metadataPath: video.path,
      caption: captionResult.success ? captionResult.selection : null,
    };
  });

  const metadata = buildXPostMetadata({ statusId, postInfo, aliasing, blockedDelegations: [] });
  const envelope = createAcquisitionEnvelope({
    entries,
    metadata,
    workDir,
    acquireMetrics: {
      stagedAcquire: true,
      probeFirst: true,
      ...(mediaPassMs === null ? {} : { mediaPassMs }),
      captionCleanup,
    },
  });
  return okX(envelope);
}

const spec = /** @satisfies {SourceAdapterSpec} */ ({
  id: "x",
  hosts: X_OWNED_HOSTS,
  extractorArgs: null,
  allowedExtractors: X_ALLOWED_EXTRACTORS,
  captionClass: X_CAPTION_CLASS,
  subLangs: X_SUB_LANGS,
  omitAutoSubs: true,
  isMedialessRefusal: (detail) => parseDelegationRefusal(detail) !== null,
  errorPatterns: {
    retryable: X_RETRYABLE_PATTERNS,
    fatal: X_FATAL_PATTERNS,
    loginRequired: X_LOGIN_REQUIRED_PATTERNS,
  },
  transcriptStrategy: /** @type {'captions+repair'} */ ("captions+repair"),
  capabilities: {
    comments: false,
    browserCookieFallback: false,
    mediaOptional: true,
  },

  /**
   * @param {string} url
   * @returns {UrlClaim|null}
   */
  matchUrl: (url) => {
    const parts = parseXStatusUrl(url);
    if (!parts) return null;
    return { sliceKey: parts.statusId, canonicalUrl: canonicalXStatusUrl(parts) };
  },

  /**
   * @param {string} url
   * @param {SourceMetadata|null} metadata
   * @returns {string|null}
   */
  extractSliceKey: (url, metadata) => {
    const parts = parseXStatusUrl(url);
    if (parts) return parts.statusId;
    if (!metadata) return null;
    const displayId = /** @type {Record<string, unknown>} */ (metadata)["source:displayId"];
    const fallback = typeof displayId === "string" && displayId ? displayId : metadata.id;
    return typeof fallback === "string" && /^[A-Za-z0-9_-]{1,64}$/.test(fallback) ? fallback : null;
  },

  acquire: acquireXMedia,

  /**
   * @param {SourceMetadata} metadata
   * @returns {HarvestedLink[]}
   */
  harvestLinks: (metadata) => {
    /** @type {HarvestedLink[]} */
    const links = linksFromText(metadata.description, "description");
    const blocked = /** @type {Record<string, unknown>} */ (metadata)["source:blockedDelegations"];
    for (const delegation of Array.isArray(blocked) ? blocked : []) {
      const delegationUrl = delegation?.url;
      if (typeof delegationUrl !== "string" || !parseHttpUrl(delegationUrl)) {
        continue;
      }
      links.push({
        url: delegationUrl,
        source: "description",
        timestampSec: null,
        context: "blocked delegation: outbound link from a media-less post",
      });
    }
    return deduplicateHarvestedLinks(links);
  },

  /**
   * @param {string} url
   * @returns {EnqueueDecision}
   */
  acceptForEnqueue: (url) => {
    const parts = parseXStatusUrl(url);
    if (!parts) {
      return {
        ok: false,
        note: "not an X status URL",
        reason: "URL does not resolve to an X (Twitter) status id",
      };
    }
    return { ok: true, key: parts.statusId };
  },
});

export const adapter = createSourceAdapter(spec);
