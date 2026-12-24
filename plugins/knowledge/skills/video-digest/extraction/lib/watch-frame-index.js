import fs from "node:fs";

import { lanePath } from "./slice-lanes.js";

/**
 * @param {string} filePath
 * @returns {any}
 */
export function readJsonFile(filePath) {
  return JSON.parse(fs.readFileSync(filePath, "utf8"));
}

/**
 * @param {string} filePath
 * @returns {Record<string, any> | null}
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
 * @param {string} filePath
 * @param {unknown} value
 * @returns {void}
 */
export function writeJsonFile(filePath, value) {
  fs.writeFileSync(filePath, `${JSON.stringify(value, null, 2)}\n`, "utf8");
}

/**
 * @param {string} sliceDir
 * @param {string} lane
 * @param {...string} rest
 * @returns {any}
 */
export function readLaneJson(sliceDir, lane, ...rest) {
  return readJsonFile(lanePath(sliceDir, lane, ...rest));
}

/**
 * @typedef {{ file: string, [key: string]: any }} SelectedFrame
 */

/**
 * @param {{ selectedFrames: SelectedFrame[] }} selection
 * @returns {Record<string, SelectedFrame>}
 */
export function indexSelectedFrames(selection) {
  return Object.fromEntries(selection.selectedFrames.map((f) => [f.file, f]));
}
