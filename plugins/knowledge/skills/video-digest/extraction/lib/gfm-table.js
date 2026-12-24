/**
 * @param {unknown} value
 * @returns {string}
 */
export function escapeGfmTableCell(value) {
  if (value === null || value === undefined) return "";
  return String(value)
    .replace(/\r?\n+/g, " ")
    .replace(/\\?\|/g, "\\|")
    .trim();
}
