import { mkdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";

import {
  intervalSecondsFromFps,
  writeFrameTimes,
} from "@melodic-software/video-digestion/frames/scene-detect";
import { writeStdout } from "@melodic-software/video-digestion/shared/terminal";
import {
  parseSubtitleManifest,
  processSubtitleSegments,
} from "@melodic-software/video-digestion/transcript/vtt-parser";

import { hasPlayerElement } from "../player-presence.js";

export const DEFAULT_VIDEO_PLAYER_SELECTOR = ".hotmart_video_player";

const VIDEO_ID_PREFIX = /^(\w+)-\d+-/;
const PNG_DATA_URL_PREFIX = /^data:image\/png;base64,/;
const SUBTITLE_BATCH_SIZE = 15;
const HLS_POLL_INTERVAL_MS = 500;
const HLS_FIELDS = ["masterUrlFull", "subtitlePlaylistUrlFull", "hasVjs"];

/**
 * @type {WeakMap<import('playwright').Page, {
 *   hlsMasterUrl: string|null,
 *   subtitleManifestBody: string|null,
 * }>}
 */
let capturedData = new WeakMap();

/** @type {WeakSet<import('playwright').Page>} */
let pagesWithInterceptors = new WeakSet();

function getOrCreateEntry(page) {
  const existing = capturedData.get(page);
  if (existing) return existing;
  const entry = { hlsMasterUrl: null, subtitleManifestBody: null };
  capturedData.set(page, entry);
  return entry;
}

const HOTMART_PLAYER_HOST = "player.hotmart.com";

function findHotmartFrame(page) {
  return page.frames().find((f) => {
    try {
      return new URL(f.url()).hostname === HOTMART_PLAYER_HOST;
    } catch {
      return false;
    }
  });
}

function captureMasterUrl(page, url) {
  if (url.includes("master-pkg-t-") && url.includes(".m3u8")) {
    getOrCreateEntry(page).hlsMasterUrl = url;
  }
}

async function fetchSubtitleBatch(hotmartFrame, batch) {
  return hotmartFrame.evaluate(async (urls) => {
    const responses = await Promise.allSettled(
      urls.map(async (url) => {
        const resp = await fetch(url);
        if (!resp.ok) return { ok: false, status: resp.status };
        return { ok: true, text: await resp.text() };
      }),
    );
    return responses.map((r) =>
      r.status === "fulfilled" ? r.value : { ok: false, error: "rejected" },
    );
  }, batch);
}

async function fetchSubtitleSegmentBatches(hotmartFrame, absoluteUrls) {
  const segmentBodies = [];
  let fetchFailed = 0;

  for (let start = 0; start < absoluteUrls.length; start += SUBTITLE_BATCH_SIZE) {
    const batch = absoluteUrls.slice(start, start + SUBTITLE_BATCH_SIZE);
    const results = await fetchSubtitleBatch(hotmartFrame, batch);
    for (const result of results) {
      if (result.ok && result.text.length > 0) {
        segmentBodies.push(result.text);
      } else {
        fetchFailed++;
      }
    }
  }

  return { segmentBodies, fetchFailed };
}

async function captureCanvasFrame(hotmartFrame, seekTime, maxWidth) {
  return hotmartFrame
    .evaluate(
      async ({ seekTime: time, mw }) => {
        const v = document.querySelector("video");
        if (!v) return null;

        v.currentTime = time;
        await /** @type {Promise<void>} */ (
          new Promise((resolve) => {
            // outside-limit: the browser names this event: https://developer.mozilla.org/docs/Web/API/HTMLMediaElement/seeked_event
            const seekDone = "seeked"; // spellchecker:disable-line
            const handler = () => {
              v.removeEventListener(seekDone, handler);
              resolve();
            };
            v.addEventListener(seekDone, handler);
            setTimeout(resolve, 3000);
          })
        );
        await new Promise((r) => setTimeout(r, 200));

        const canvas = document.createElement("canvas");
        canvas.width = Math.min(v.videoWidth, mw);
        canvas.height = Math.round((canvas.width / v.videoWidth) * v.videoHeight);
        const ctx2d = /** @type {CanvasRenderingContext2D} */ (canvas.getContext("2d"));
        ctx2d.drawImage(v, 0, 0, canvas.width, canvas.height);
        return canvas.toDataURL("image/png");
      },
      { seekTime, mw: maxWidth },
    )
    .catch(() => null);
}

async function captureCanvasFrames({ hotmartFrame, timestamps, outputDir, maxWidth }) {
  const frames = [];

  for (const seekTime of timestamps) {
    const frameData = await captureCanvasFrame(hotmartFrame, seekTime, maxWidth);
    if (frameData?.startsWith("data:image/png")) {
      const base64 = frameData.replace(PNG_DATA_URL_PREFIX, "");
      const buffer = Buffer.from(base64, "base64");
      const file = `interval_${String(frames.length + 1).padStart(4, "0")}.png`;
      const path = join(outputDir, file);
      writeFileSync(path, buffer);
      frames.push({
        path,
        file,
        timestampSec: seekTime,
        timestampSource: /** @type {const} */ ("interval"),
      });
    }
  }

  writeFrameTimes(outputDir, frames);
  return frames.length;
}

function mergeHlsFields(target, source) {
  for (const key of HLS_FIELDS) {
    if (source[key]) target[key] = source[key];
  }
}

async function readVideoSrcHls(hotmartFrame) {
  return hotmartFrame.evaluate(() => {
    const v = document.querySelector("video");
    if (!v) return { error: "no video" };
    const src = v.src || v.currentSrc;
    return src?.includes(".m3u8") ? { masterUrlFull: src } : {};
  });
}

async function readVjsHls(hotmartFrame, subtitleLang) {
  return hotmartFrame.evaluate((lang) => {
    const v = document.querySelector("video");
    const vjsEl =
      /** @type {(Element & {__vjs_player__?: any, player?: any}) | null | undefined} */ (
        v?.closest(".video-js")
      );
    const vjsPlayer = vjsEl?.__vjs_player__ ?? vjsEl?.player;
    if (!vjsPlayer) return {};

    const result = { hasVjs: true };
    try {
      const tech = vjsPlayer.tech({ IWillNotUseThisInPlugins: true });
      const vhs = tech?.vhs || tech?.hls;
      if (vhs?.playlists?.master?.uri) {
        result.masterUrlFull = vhs.playlists.master.uri;
      }
      const master =
        vhs?.playlists?.master || vhs?.masterPlaylistController_?.mainPlaylistLoader_?.master;
      if (master?.mediaGroups?.SUBTITLES) {
        for (const group of Object.values(master.mediaGroups.SUBTITLES)) {
          for (const [key, track] of Object.entries(group)) {
            if (key.toLowerCase().includes(lang) || track.language?.includes(lang)) {
              result.subtitlePlaylistUrlFull = track.resolvedUri || track.uri;
              return result;
            }
          }
        }
      }
    } catch {}
    return result;
  }, subtitleLang);
}

async function readHlsJsData(hotmartFrame, subtitleLang) {
  return hotmartFrame.evaluate((lang) => {
    const v = document.querySelector("video");
    const win = /** @type {Window & {hls?: any, Hls?: {instances?: any[]}}} */ (window);
    const hlsInstance =
      /** @type {(HTMLVideoElement & {_hls?: any}) | null} */ (v)?._hls ||
      win.hls ||
      win.Hls?.instances?.[0];
    if (!hlsInstance) return {};

    const result = {};
    try {
      if (hlsInstance.url?.includes(".m3u8")) {
        result.masterUrlFull = hlsInstance.url;
      }
      for (const track of hlsInstance.subtitleTracks || []) {
        if (track.lang?.includes(lang) || track.name?.toLowerCase().includes(lang)) {
          result.subtitlePlaylistUrlFull = track.url;
          break;
        }
      }
    } catch {}
    return result;
  }, subtitleLang);
}

async function scanWindowHls(hotmartFrame, subtitleLang) {
  return hotmartFrame.evaluate((lang) => {
    for (const key of Object.keys(window)) {
      try {
        const obj = window[key];
        if (!obj?.url?.includes?.(".m3u8") || typeof obj.destroy !== "function") continue;
        const result = { masterUrlFull: obj.url };
        for (const t of obj.subtitleTracks || []) {
          if (t.lang?.includes(lang)) {
            result.subtitlePlaylistUrlFull = t.url;
            break;
          }
        }
        return result;
      } catch {}
    }
    return {};
  }, subtitleLang);
}

async function readHlsDataFromFrame(hotmartFrame, subtitleLang) {
  try {
    const base = await readVideoSrcHls(hotmartFrame);
    if (base.error) return base;

    const result = {
      hasVjs: false,
      masterUrlFull: base.masterUrlFull ?? null,
      subtitlePlaylistUrlFull: null,
    };

    mergeHlsFields(result, await readVjsHls(hotmartFrame, subtitleLang));
    mergeHlsFields(result, await readHlsJsData(hotmartFrame, subtitleLang));
    if (!result.masterUrlFull) {
      mergeHlsFields(result, await scanWindowHls(hotmartFrame, subtitleLang));
    }

    return result;
  } catch (e) {
    return { error: `evaluate failed: ${e.message}` };
  }
}

function hasHlsSource(page, hlsData) {
  return Boolean(
    hlsData.masterUrlFull ||
      hlsData.subtitlePlaylistUrlFull ||
      capturedData.get(page)?.subtitleManifestBody,
  );
}

async function storeSubtitleManifest(hotmartFrame, hlsData, page) {
  if (!hlsData.subtitlePlaylistUrlFull) return null;

  const manifestBody = await hotmartFrame.evaluate(async (url) => {
    const resp = await fetch(url);
    if (!resp.ok) return null;
    return resp.text();
  }, hlsData.subtitlePlaylistUrlFull);

  if (!manifestBody) return null;

  const segCount = parseSubtitleManifest(manifestBody).length;
  writeStdout(`    ✓ Subtitle manifest fetched: ${segCount} segments`);

  const entry = getOrCreateEntry(page);
  entry.hlsMasterUrl = hlsData.masterUrlFull;
  entry.subtitleManifestBody = manifestBody;

  return segCount;
}

/**
 * @param {import('playwright').Page} page
 * @param {string} subtitleLang
 */
export function installInterceptors(page, subtitleLang) {
  if (pagesWithInterceptors.has(page)) return;

  page.on("request", (request) => {
    captureMasterUrl(page, request.url());
  });

  page.on("response", async (response) => {
    const url = response.url();
    if (response.status() !== 200) return;

    try {
      captureMasterUrl(page, url);

      if (url.includes(`textstream_${subtitleLang}`) && url.includes(".m3u8")) {
        const body = await response.text();
        getOrCreateEntry(page).subtitleManifestBody = body;
      }
    } catch {}
  });

  pagesWithInterceptors.add(page);
}

/**
 * @param {import('playwright').Page} page
 * @param {string} subtitleLang
 * @param {number} manifestTimeoutMs
 * @param {string} [videoPlayerSelector]
 * @returns {Promise<{ hasVideo: boolean, hotmartFrame?: import('playwright').Frame | null, hlsMasterUrl?: string, subtitleSegments?: number, warning?: string }>}
 */
export async function preparePage(
  page,
  subtitleLang,
  manifestTimeoutMs,
  videoPlayerSelector = DEFAULT_VIDEO_PLAYER_SELECTOR,
) {
  capturedData.delete(page);

  const hasHotmart = await hasHotmartPlayer(page, videoPlayerSelector);

  writeStdout(`    hasHotmart: ${hasHotmart}`);

  if (!hasHotmart) {
    return { hasVideo: false, hotmartFrame: null };
  }

  const allFrames = page.frames();
  writeStdout(
    `    Frames: ${allFrames.length} — ${allFrames.map((f) => f.url().split("?")[0].substring(0, 50)).join(", ")}`,
  );
  const hotmartFrame = findHotmartFrame(page);

  if (!hotmartFrame) {
    throw new Error("Hotmart video player detected in DOM but iframe not accessible.");
  }
  writeStdout("    ✓ Hotmart iframe found.");

  await hotmartFrame.waitForTimeout(2000);

  const videoState = await hotmartFrame
    .evaluate(() => {
      const v = document.querySelector("video");
      return v ? { paused: v.paused, currentTime: v.currentTime, readyState: v.readyState } : null;
    })
    .catch(() => null);

  writeStdout(`    Video state: ${JSON.stringify(videoState)}`);

  if (!videoState) {
    throw new Error("No <video> element found in Hotmart iframe.");
  }

  let hlsData = await readHlsDataFromFrame(hotmartFrame, subtitleLang);
  for (
    let waitedMs = 0;
    waitedMs < manifestTimeoutMs && !hlsData.error && !hasHlsSource(page, hlsData);
    waitedMs += HLS_POLL_INTERVAL_MS
  ) {
    await hotmartFrame.waitForTimeout(HLS_POLL_INTERVAL_MS);
    hlsData = await readHlsDataFromFrame(hotmartFrame, subtitleLang);
  }

  writeStdout(
    `    HLS data: master=${hlsData.masterUrlFull ? "found" : "none"}, sub=${hlsData.subtitlePlaylistUrlFull ? "found" : "none"}, vjs=${hlsData.hasVjs}`,
  );

  const subtitleSegments = await storeSubtitleManifest(hotmartFrame, hlsData, page);
  if (subtitleSegments !== null) {
    return {
      hasVideo: true,
      hotmartFrame,
      hlsMasterUrl: hlsData.masterUrlFull,
      subtitleSegments,
    };
  }

  if (hlsData.masterUrlFull) {
    getOrCreateEntry(page).hlsMasterUrl = hlsData.masterUrlFull;
  }

  return {
    hasVideo: true,
    hotmartFrame,
    hlsMasterUrl: hlsData.masterUrlFull ?? null,
    subtitleSegments: 0,
    warning:
      "Could not find subtitle playlist. Video may not have captions, or HLS player structure changed.",
  };
}

/**
 * @param {import('playwright').Page} page
 * @returns {Promise<string>}
 */
export async function getTranscript(page) {
  const captured = capturedData.get(page);

  if (!captured?.subtitleManifestBody) {
    throw new Error("No subtitle manifest captured. Ensure preparePage() ran and video played.");
  }

  const segmentUrls = parseSubtitleManifest(captured.subtitleManifestBody);
  if (segmentUrls.length === 0) {
    throw new Error("Subtitle manifest contained no WebVTT segment URLs.");
  }

  const firstSeg = segmentUrls[0];
  const segmentsAreAbsolute = firstSeg.startsWith("http");

  /** @type {string | null} */
  let hlsBase = null;
  if (!segmentsAreAbsolute) {
    if (captured.hlsMasterUrl) {
      hlsBase = captured.hlsMasterUrl.substring(0, captured.hlsMasterUrl.lastIndexOf("/") + 1);
    } else {
      const videoIdMatch = firstSeg.match(VIDEO_ID_PREFIX);
      if (videoIdMatch) {
        hlsBase = `https://vod-akm.play.hotmart.com/video/${videoIdMatch[1]}/hls/`;
      }
    }
  }

  const hotmartFrame = findHotmartFrame(page);
  if (!hotmartFrame) {
    throw new Error("Hotmart iframe not found — cannot fetch subtitle segments.");
  }

  const absoluteUrls = segmentUrls.map((seg) =>
    seg.startsWith("http") || !hlsBase ? seg : `${hlsBase}${seg}`,
  );

  writeStdout(
    `    Segments: ${segmentUrls.length}, absolute: ${segmentsAreAbsolute}, hlsBase: ${hlsBase ? "derived" : "none"}`,
  );
  writeStdout(`    First URL (truncated): ${absoluteUrls[0].substring(0, 100)}...`);

  const { segmentBodies, fetchFailed } = await fetchSubtitleSegmentBatches(
    hotmartFrame,
    absoluteUrls,
  );

  if (segmentBodies.length === 0) {
    throw new Error(
      `All ${absoluteUrls.length} subtitle segment fetches failed (${fetchFailed} errors). First URL pattern: ${absoluteUrls[0]?.substring(0, 80)}`,
    );
  }

  const { transcript, cueCount } = processSubtitleSegments(segmentBodies);

  if (!transcript || cueCount === 0) {
    throw new Error("Subtitle segments contained no parseable cues.");
  }

  return transcript;
}

/**
 * @param {import('playwright').Page} page
 * @returns {string}
 */
export function getHlsUrl(page) {
  const captured = capturedData.get(page);

  if (!captured?.hlsMasterUrl) {
    throw new Error("No HLS master URL captured. Ensure preparePage() ran and video played.");
  }

  return captured.hlsMasterUrl;
}

/**
 * @param {import('playwright').Page} page
 * @param {number} duration
 * @param {string} outputDir
 * @param {object} [options]
 * @param {number} [options.intervalSec]
 * @param {string} [options.intervalFps]
 * @param {number} [options.maxWidth=1280]
 * @returns {Promise<{method: string, count: number}>}
 */
export async function extractFrames(page, duration, outputDir, options = {}) {
  const { intervalSec = intervalSecondsFromFps(options.intervalFps) ?? 15, maxWidth = 1280 } =
    options;

  mkdirSync(outputDir, { recursive: true });
  writeStdout(`    Canvas: duration=${duration}, interval=${intervalSec}, outputDir=${outputDir}`);

  const hotmartFrame = findHotmartFrame(page);
  if (!hotmartFrame) {
    throw new Error("Hotmart iframe not found for frame extraction.");
  }

  const timestamps = [];
  for (let t = intervalSec; t < duration; t += intervalSec) timestamps.push(t);

  const count = await captureCanvasFrames({ hotmartFrame, timestamps, outputDir, maxWidth });
  return { method: "canvas-seek", count };
}

/**
 * @param {import('playwright').Page} page
 */
export function clearCapturedData(page) {
  capturedData.delete(page);
}

/**
 * @param {import('playwright').Page} page
 * @param {string} [videoPlayerSelector]
 * @returns {Promise<boolean>}
 */
export async function hasHotmartPlayer(page, videoPlayerSelector = DEFAULT_VIDEO_PLAYER_SELECTOR) {
  return hasPlayerElement(page, videoPlayerSelector);
}

/**
 * @param {import('playwright').Page} page
 * @returns {boolean}
 */
export function isInterceptorsInstalled(page) {
  if (!page || typeof page !== "object") {
    throw new TypeError("isInterceptorsInstalled(page) requires the Page to check.");
  }
  return pagesWithInterceptors.has(page);
}

/** @returns {WeakMap} */
export function getCapturedData() {
  return capturedData;
}

export function resetState() {
  capturedData = new WeakMap();
  pagesWithInterceptors = new WeakSet();
}
