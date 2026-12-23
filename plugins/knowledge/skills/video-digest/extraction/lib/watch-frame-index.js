import fs from "node:fs";

import { lanePath } from "./slice-lanes.js";

/**
 * Parse a JSON artifact from disk.
 *
 * @param {string} filePath
 * @returns {any}
 */
export function readJsonFile(filePath) {
  return JSON.parse(fs.readFileSync(filePath, "utf8"));
}

/**
 * Parse a JSON artifact that must hold one object.
 *
 * @param {string} filePath
 * @returns {Record<string, any> | null} null when it is unreadable or holds anything else
 */
export function readJsonObject(filePath) {
  try {
    const parsed = readJsonFile(filePath);
    return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : null;
  } catch {
    return null;
  }
}

/**
 * Write a JSON artifact to disk, pretty-printed with a trailing newline.
 *
 * @param {string} filePath
 * @param {unknown} value
 * @returns {void}
 */
export function writeJsonFile(filePath, value) {
  fs.writeFileSync(filePath, `${JSON.stringify(value, null, 2)}\n`, "utf8");
}

/**
 * Parse a JSON artifact addressed by slice lane.
 *
 * @param {string} sliceDir - slice root (absolute or relative; caller resolves when needed)
 * @param {string} lane - a value from {@link import('./slice-lanes.js').LANES}
 * @param {...string} rest - nested path segments inside the lane
 * @returns {any}
 */
export function readLaneJson(sliceDir, lane, ...rest) {
  return readJsonFile(lanePath(sliceDir, lane, ...rest));
}

/**
 * @typedef {{ file: string, [key: string]: any }} SelectedFrame
 */

/**
 * Index a `key-frames/selection.json` document's frames by their `file` name.
 *
 * @param {{ selectedFrames: SelectedFrame[] }} selection
 * @returns {Record<string, SelectedFrame>}
 */
export function indexSelectedFrames(selection) {
  return Object.fromEntries(selection.selectedFrames.map((f) => [f.file, f]));
}
