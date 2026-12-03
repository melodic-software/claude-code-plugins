export function renderLegacyRow(cells) {
  return cells.join("|");
}

export function summarizeRows(rows) {
  return `${rows.length} rows`;
}

console.log(summarizeRows(["a", "b"]));
