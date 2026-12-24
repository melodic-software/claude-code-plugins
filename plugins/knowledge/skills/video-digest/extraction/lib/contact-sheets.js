import fs from "node:fs";

const CONTACT_SHEET_FILE = /^sheet_\d+\.jpg$/i;

/**
 * @param {string} dir
 * @returns {string[]}
 */
export function listContactSheetFiles(dir) {
  return fs
    .readdirSync(dir)
    .filter((name) => CONTACT_SHEET_FILE.test(name))
    .sort();
}
