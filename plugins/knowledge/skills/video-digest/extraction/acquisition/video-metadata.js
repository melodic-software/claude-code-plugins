/**
 * @typedef {Object} VideoChapter
 * @property {number} startSec
 * @property {string} title
 */

/**
 * @typedef {Object} VideoComment
 * @property {string} text
 * @property {boolean} is_pinned
 */

/**
 * @typedef {Object} VideoMetadata
 * @property {string} id
 * @property {string} title
 * @property {string} description
 * @property {VideoChapter[]} chapters
 * @property {object|null} heatmap
 * @property {VideoComment[]} comments
 * @property {number|null} durationSec
 */

/**
 * @param {unknown} value
 * @returns {number}
 */
function toSeconds(value) {
  if (typeof value === "number" && Number.isFinite(value)) return value;
  if (typeof value === "string") {
    const parsed = Number.parseFloat(value);
    if (Number.isFinite(parsed)) return parsed;
  }
  return 0;
}

/**
 * @param {unknown} value
 * @returns {string}
 */
function stringOrEmpty(value) {
  return typeof value === "string" ? value : "";
}

/**
 * @template T
 * @param {unknown} rawEntries
 * @param {(record: Record<string, unknown>) => T | null} parseEntry
 * @returns {T[]}
 */
function parseEntries(rawEntries, parseEntry) {
  if (!Array.isArray(rawEntries)) return [];

  return rawEntries
    .map((entry) => (entry && typeof entry === "object" ? parseEntry(entry) : null))
    .filter((parsed) => parsed !== null);
}

/**
 * @param {unknown} rawChapters
 * @returns {VideoChapter[]}
 */
export function parseChapters(rawChapters) {
  return parseEntries(rawChapters, (record) => {
    const title = stringOrEmpty(record.title).trim();
    if (!title) return null;
    return {
      startSec: toSeconds(record.start_time ?? record.startTime),
      title,
    };
  });
}

/**
 * @param {unknown} rawComments
 * @returns {VideoComment[]}
 */
export function parseComments(rawComments) {
  return parseEntries(rawComments, (record) => {
    const text = stringOrEmpty(record.text).trim();
    if (!text) return null;
    return {
      text,
      is_pinned: Object.is(record.is_pinned, true),
    };
  });
}

/**
 * @param {unknown} infoJson
 * @returns {VideoMetadata}
 */
export function parseVideoMetadata(infoJson) {
  const record =
    infoJson && typeof infoJson === "object"
      ? /** @type {Record<string, unknown>} */ (infoJson)
      : {};

  return {
    id: stringOrEmpty(record.id),
    title: stringOrEmpty(record.title),
    description: stringOrEmpty(record.description),
    chapters: parseChapters(record.chapters),
    heatmap:
      record.heatmap && typeof record.heatmap === "object"
        ? /** @type {object} */ (record.heatmap)
        : null,
    comments: parseComments(record.comments),
    durationSec: toSeconds(record.duration) || null,
  };
}

/**
 * @param {VideoComment[]} comments
 * @returns {string|null}
 */
export function findPinnedComment(comments) {
  const pinned = comments.find((comment) => comment.is_pinned);
  return pinned?.text ?? null;
}
