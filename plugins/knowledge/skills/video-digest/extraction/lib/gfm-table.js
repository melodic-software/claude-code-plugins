/**
 * Shared GFM table-cell sanitizer so notes and metadata rendered into pipe tables
 * cannot split columns (`MD056/table-column-count`) or break table rows.
 */

/**
 * Collapse line breaks to spaces and escape pipe characters for a GFM table cell.
 *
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
