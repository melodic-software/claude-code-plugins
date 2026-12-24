import path from "node:path";

export const YOUTUBE_WATCH_EPIC_DIR = "youtube-watch";

const MAX_TITLE_CHARS = 40;

/**
 * @param {string} workRoot
 * @returns {string}
 */
export function watchEpicDir(workRoot) {
  return path.join(workRoot, ".work", YOUTUBE_WATCH_EPIC_DIR);
}

/**
 * @param {string} text
 * @returns {string}
 */
export function slugifyTitle(text) {
  return text
    .normalize("NFKD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "");
}

/**
 * @param {string} text
 * @param {number} maxChars
 * @returns {string}
 */
export function capSlug(text, maxChars) {
  return slugifyTitle(text).slice(0, maxChars).replace(/-+$/g, "");
}

const SAFE_SLICE_KEY_PATTERN = /^[A-Za-z0-9_-]+$/;

/**
 * @param {string} title
 * @param {string} videoId
 * @returns {string}
 */
export function deriveVideoSlug(title, videoId) {
  if (!SAFE_SLICE_KEY_PATTERN.test(videoId)) {
    throw new Error(
      `Unsafe slice key ${JSON.stringify(videoId)}: must match [A-Za-z0-9_-]+ (it becomes a directory segment under .work/)`,
    );
  }
  return `${capSlug(title, MAX_TITLE_CHARS) || "video"}-${videoId}`;
}

/**
 * @param {string} repoRoot
 * @param {string} videoSlug
 * @returns {string}
 */
export function resolveWorkSliceDir(repoRoot, videoSlug) {
  if (!SAFE_SLICE_KEY_PATTERN.test(videoSlug)) {
    throw new Error(
      `Unsafe slice slug ${JSON.stringify(videoSlug)}: must match [A-Za-z0-9_-]+ (one directory under .work/${YOUTUBE_WATCH_EPIC_DIR}/)`,
    );
  }
  return path.join(watchEpicDir(repoRoot), videoSlug);
}
