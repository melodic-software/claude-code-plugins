export const LANE = "maintenance-scan-architecture";

const isCount = (value) => Number.isSafeInteger(value) && value >= 0;
const LABEL = /^source: [^\s,][^,]*$/;
const MAX_SELECT = 1000;

export function scansOf(block) {
  const scans = block?.scans;
  if (!Array.isArray(scans) || scans.length === 0) throw new Error(`lanes.${LANE}.scans holds no scan entry; this lane files only under an entry's label and cap`);
  const labels = new Set();
  return scans.map((entry, index) => {
    const where = `lanes.${LANE}.scans[${index}]`;
    if (typeof entry?.label !== "string" || !LABEL.test(entry.label)) throw new Error(`${where}.label is no one source: label`);
    if (labels.has(entry.label)) throw new Error(`${where}.label ${entry.label} repeats an earlier entry's label`);
    labels.add(entry.label);
    if (!isCount(entry["max-open"])) throw new Error(`${where}.max-open is no non-negative integer`);
    if (typeof entry.select !== "string" || entry.select.trim() === "" || entry.select.length > MAX_SELECT || /[\r\n]/.test(entry.select)) {
      throw new Error(`${where}.select is no one-line selection rule of at most ${MAX_SELECT} characters`);
    }
    return { label: entry.label, cap: entry["max-open"], select: entry.select.trim() };
  });
}

export function readScans(text) {
  const scans = text ? JSON.parse(text) : null;
  if (!Array.isArray(scans)) throw new Error("SCANS is not the gate's scans output");
  for (const scan of scans) {
    if (!isCount(scan?.cap) || !isCount(scan?.room) || scan.room > scan.cap) throw new Error(`SCANS entry ${JSON.stringify(scan?.label)} holds no cap and room within it`);
  }
  return scansOf({ scans: scans.map(({ label, cap, select }) => ({ label, "max-open": cap, select })) }).map((scan, index) => ({ ...scan, room: scans[index].room }));
}
