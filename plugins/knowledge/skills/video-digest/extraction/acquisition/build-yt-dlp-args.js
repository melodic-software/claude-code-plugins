import { resolveEnvWithLegacy } from "../lib/env-compat.js";

export const YT_DLP_SUB_LANGS = "en-orig,en.*,-live_chat";
export const YT_DLP_SKIP_TRANSLATED_SUBS = "skip=translated_subs";
export const YT_DLP_SUB_FORMAT = "vtt";
export const YT_DLP_VIDEO_FORMAT = "bestvideo[height<=1080]+bestaudio/best[height<=1080]";
export const YT_DLP_AUDIO_FORMAT = "bestaudio/best";
export const YT_DLP_RETRIES = "3";
export const YT_DLP_FRAGMENT_RETRIES = "3";
export const YT_DLP_SLEEP_REQUESTS_SEC = "1";
export const YT_DLP_SLEEP_SUBTITLES_SEC = "2";

export const YT_DLP_COOKIES_FILE_ENV = "VIDEO_DIGEST_YT_DLP_COOKIES_FILE";
export const YT_DLP_COOKIES_FROM_BROWSER_ENV = "VIDEO_DIGEST_YT_DLP_COOKIES_FROM_BROWSER";
export const YT_DLP_JS_RUNTIMES_ENV = "VIDEO_DIGEST_YT_DLP_JS_RUNTIMES";

export const LEGACY_YT_DLP_COOKIES_FILE_ENV = "YOUTUBE_YT_DLP_COOKIES_FILE";
export const LEGACY_YT_DLP_COOKIES_FROM_BROWSER_ENV = "YOUTUBE_YT_DLP_COOKIES_FROM_BROWSER";
export const LEGACY_YT_DLP_JS_RUNTIMES_ENV = "YOUTUBE_YT_DLP_JS_RUNTIMES";

/**
 * @param {string|null|undefined} extractorArgs
 * @returns {string|null|undefined}
 */
export function allowTranslatedSubs(extractorArgs) {
  return extractorArgs?.replace(`;${YT_DLP_SKIP_TRANSLATED_SUBS}`, "");
}

/**
 * @typedef {'full' | 'video-only' | 'audio-only' | 'transcript' | 'captions-only'} AcquisitionMode
 */

/**
 * @typedef {{ cookiesFile?: string, cookiesFromBrowser?: string }} YtDlpAuthOverride
 */

/**
 * @typedef {Object} YtDlpSourceOptions
 * @property {boolean} [writeComments]
 * @property {string|null} [extractorArgs]
 * @property {string|null} [allowedExtractors]
 * @property {string} [subLangs]
 * @property {boolean} [omitAutoSubs]
 * @property {boolean} [ignoreNoFormatsError]
 * @property {string} [convertSubs]
 * @property {boolean} [allowBrowserCookieProfileFallback]
 */

/**
 * @param {NodeJS.ProcessEnv} [env]
 * @param {YtDlpAuthOverride} [authOverride]
 * @param {boolean} [allowBrowserCookieProfileFallback]
 * @returns {string[]}
 */
export function resolveYtDlpAuthArgs(
  env = process.env,
  authOverride = {},
  allowBrowserCookieProfileFallback = false,
) {
  /** @type {string[]} */
  const args = [];

  const cookiesFile =
    authOverride.cookiesFile === undefined
      ? resolveEnvWithLegacy(YT_DLP_COOKIES_FILE_ENV, LEGACY_YT_DLP_COOKIES_FILE_ENV, env)?.trim()
      : authOverride.cookiesFile;
  const cookiesBrowser =
    authOverride.cookiesFromBrowser === undefined
      ? resolveEnvWithLegacy(
          YT_DLP_COOKIES_FROM_BROWSER_ENV,
          LEGACY_YT_DLP_COOKIES_FROM_BROWSER_ENV,
          env,
        )?.trim()
      : authOverride.cookiesFromBrowser;

  if (cookiesFile) {
    args.push("--cookies", cookiesFile);
  } else if (cookiesBrowser && allowBrowserCookieProfileFallback) {
    args.push("--cookies-from-browser", cookiesBrowser);
  }

  const jsRuntimes = resolveEnvWithLegacy(
    YT_DLP_JS_RUNTIMES_ENV,
    LEGACY_YT_DLP_JS_RUNTIMES_ENV,
    env,
  )?.trim();
  if (jsRuntimes !== "off" && jsRuntimes !== "0") {
    args.push("--js-runtimes", jsRuntimes || "node");
  }
  return args;
}

/**
 * @param {string} url
 * @param {object} options
 * @param {AcquisitionMode} [options.mode='full']
 * @param {string} options.outputTemplate
 * @param {string} options.workDir
 * @param {number|string} [options.sleepSubtitlesSec]
 * @param {NodeJS.ProcessEnv} [options.env]
 * @param {YtDlpAuthOverride} [options.authOverride]
 * @param {YtDlpSourceOptions} [options.source]
 * @param {string|null} [options.downloadSection]
 * @returns {string[]}
 */
export function buildYtDlpArgs(
  url,
  {
    mode = "full",
    outputTemplate,
    workDir,
    sleepSubtitlesSec = YT_DLP_SLEEP_SUBTITLES_SEC,
    env = process.env,
    authOverride = {},
    source = {},
    downloadSection = null,
  },
) {
  /** @type {string[]} */
  const args = [
    "--no-progress",
    "--no-playlist",
    "--paths",
    `temp:${workDir}`,
    "-o",
    outputTemplate,
    "--retries",
    YT_DLP_RETRIES,
    "--fragment-retries",
    YT_DLP_FRAGMENT_RETRIES,
    "--sleep-requests",
    YT_DLP_SLEEP_REQUESTS_SEC,
    "--write-info-json",
  ];

  if (source.writeComments) {
    args.push("--write-comments");
  }
  if (source.extractorArgs) {
    args.push("--extractor-args", source.extractorArgs);
  }
  if (source.allowedExtractors) {
    args.push("--use-extractors", source.allowedExtractors);
  }

  const includeCaptions = mode === "full" || mode === "transcript" || mode === "captions-only";
  if (includeCaptions) {
    args.push("--sleep-subtitles", String(sleepSubtitlesSec), "--write-subs");
    if (!source.omitAutoSubs) {
      args.push("--write-auto-subs");
    }
    args.push(
      "--sub-langs",
      source.subLangs ?? YT_DLP_SUB_LANGS,
      "--sub-format",
      YT_DLP_SUB_FORMAT,
    );
    if (source.convertSubs) {
      args.push("--convert-subs", source.convertSubs);
    }
  }

  if (source.ignoreNoFormatsError) {
    args.push("--ignore-no-formats-error");
  }

  if (mode === "transcript" || mode === "captions-only") {
    args.push("--skip-download");
  } else if (mode === "audio-only") {
    args.push("-f", YT_DLP_AUDIO_FORMAT);
  } else {
    args.push("-f", YT_DLP_VIDEO_FORMAT, "--remux-video", "mp4");
    if (downloadSection) {
      args.push("--download-sections", downloadSection);
    }
  }

  args.push(
    ...resolveYtDlpAuthArgs(env, authOverride, Boolean(source.allowBrowserCookieProfileFallback)),
  );
  args.push("--", url);
  return args;
}
