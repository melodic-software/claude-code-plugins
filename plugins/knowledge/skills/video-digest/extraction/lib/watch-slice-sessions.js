export const SESSION_FORMAT_HINT =
  "write each session as a `## <n>. <name>` heading followed by a " +
  "`**Boundary:** [m:ss] <label> → [m:ss] <label>` line ([h:mm:ss] also accepted); " +
  "a session table is not parsed";

const BOUNDARY_STAMP = /\[(\d+):(\d+)(?::(\d+))?\]/g;

/**
 * @param {string} boundaryLine
 * @returns {{ startSec: number, endSec: number|null }}
 */
export function parseBoundaryLine(boundaryLine) {
  const stamps = [...boundaryLine.matchAll(BOUNDARY_STAMP)].map((m) =>
    m[3] === undefined
      ? Number(m[1]) * 60 + Number(m[2])
      : Number(m[1]) * 3600 + Number(m[2]) * 60 + Number(m[3]),
  );
  return { startSec: stamps[0] ?? 0, endSec: stamps[1] ?? null };
}

/**
 * @param {string} claimInventoryBody
 * @returns {{ name: string, startSec: number, endSec: number|null }[]}
 */
export function parseSessionsFromClaimInventory(claimInventoryBody) {
  const sessions = [];
  const sections = claimInventoryBody.split(/^## \d+\.\s+/m).slice(1);
  for (const section of sections) {
    const nameLine = section.split("\n")[0]?.trim();
    const boundaryMatch = section.match(/\*\*Boundary:\*\*\s*(.+)/);
    if (!nameLine || !boundaryMatch?.[1].match(BOUNDARY_STAMP)) return [];
    const { startSec, endSec } = parseBoundaryLine(boundaryMatch[1]);
    sessions.push({ name: nameLine, startSec, endSec });
  }
  return sessions;
}

/**
 * @template {{ startSec: number, endSec: number|null }} Session
 * @param {readonly Session[]} sessions
 * @param {{ fromSec: number, toSec: number|null }|null|undefined} timeRange
 * @returns {Session[]}
 */
export function sessionsInTimeRange(sessions, timeRange) {
  if (!timeRange) return [...sessions];
  const rangeEnd = timeRange.toSec ?? Number.POSITIVE_INFINITY;
  return sessions.filter(
    (session) =>
      session.startSec < rangeEnd &&
      (session.endSec ?? Number.POSITIVE_INFINITY) > timeRange.fromSec,
  );
}
