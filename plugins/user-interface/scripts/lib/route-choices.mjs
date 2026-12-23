/** Names of the tools `reference/principles.md` "Project first" limits, because each imposes a look. */
const STYLE_IMPOSING = ["frontend-design", "design-taste-frontend", "ui-ux-pro-max"];

const nameOf = (detect) => (detect.includes("@") ? detect.slice(0, detect.lastIndexOf("@")) : detect);
const OS = { win32: "windows", darwin: "macos", linux: "linux" };

/** Why no session can use or be offered this row, or null. */
function excluded(row, { stack, accountTools }) {
  if (row.status === "deferred") return "deferred";
  if (row.stack && !stack.includes(row.stack)) return `project is not on the ${row.stack} stack`;
  if (!accountTools && row.account !== "none") return "account-bound tools are turned off";
  return null;
}

/** The tests only the session can settle, as instructions. */
function checks(row, listing) {
  return [
    listing,
    row.style && `the project is in the ${row.style} style`,
    STYLE_IMPOSING.includes(nameOf(row.detect)) && 'principles.md "Project first" allows a style-imposing tool here',
    row.account === "paid" && "no free row covers the concern",
  ].filter(Boolean);
}

/** Per concern, in rank order: the rows a session may `use`, the rows it may `offer` to install, and
 * the ids `dropped` by reason. `check` lists what is left to confirm; a row without it qualifies.
 * `bundled` marks a row the team file supplied or repointed, so an offer can say who chose it. */
export function routeChoices(rows, { bundled, installed, off = [], reachable = {}, uncertain = {}, stack, accountTools, platform }) {
  const shipped = new Set(bundled.map((r) => JSON.stringify([r.concern, r.id, r.pointer])));
  const out = {};
  for (const row of rows.toSorted((a, b) => a.rank - b.rank)) {
    const choice = (out[row.concern] ??= { use: [], offer: [], dropped: {} });
    const drop = (why) => (choice.dropped[why] ??= []).push(row.id);
    const bySession = installed === null || row.kind === "tool";
    const present = bySession || installed.includes(row.id);
    const shown = (check, more) => ({
      id: row.id,
      rank: row.rank,
      kind: row.kind,
      ...(row.account !== "none" && { account: row.account }),
      ...(row.status !== "confirmed" && { status: row.status }),
      ...(!shipped.has(JSON.stringify([row.concern, row.id, row.pointer])) && { source: "team file" }),
      ...more,
      ...(check.length && { check }),
    });
    const why = excluded(row, { stack, accountTools });
    if (why) {
      drop(why);
      continue;
    }
    const connected = reachable[row.id] ?? true;
    if (present && !connected) drop("installed, not connected");
    else if (present) choice.use.push(shown(checks(row, bySession && "this session's own tool and skill listing has it"), row.account !== "none" && reachable[row.id] == null && { may_need_sign_in: true }));
    if (present && installed !== null) continue;
    if (row.kind === "tool") continue;
    if (off.includes(row.id)) drop("installed, turned off");
    else if (Object.hasOwn(uncertain, row.id)) drop("installed from another marketplace (see uncertain)");
    else if (!row.pointer) drop("not installed, no install page");
    else if (!row.platforms.includes(OS[platform] ?? platform)) drop("not installed, not for this operating system");
    else choice.offer.push(shown(checks(row, installed === null && "this session's own tool and skill listing does not have it"), { pointer: row.pointer }));
  }
  return out;
}
