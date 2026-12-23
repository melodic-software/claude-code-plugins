import fs from "node:fs";

const CONTACT_SHEET_FILE = /^sheet_\d+\.jpg$/i;

/**
 * @param {string} dir
 * @returns {string[]} sorted `sheet_NNN.jpg` names in `dir`
 */
export function listContactSheetFiles(dir) {
  return fs
    .readdirSync(dir)
    .filter((name) => CONTACT_SHEET_FILE.test(name))
    .sort();
}
