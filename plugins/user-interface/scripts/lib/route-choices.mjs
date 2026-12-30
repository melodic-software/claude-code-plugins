const STYLE_IMPOSING = ["frontend-design", "design-taste-frontend", "ui-ux-pro-max"];

const nameOf = (detect) =>
  detect.includes("@") ? detect.slice(0, detect.lastIndexOf("@")) : detect;
const OS = { win32: "windows", darwin: "macos", linux: "linux" };

function excluded(row, { stack, accountTools }) {
  if (row.status === "deferred") return "deferred";
  if (row.stack && !stack.includes(row.stack)) return `project is not on the ${row.stack} stack`;
  if (!accountTools && row.account !== "none") return "account-bound tools are turned off";
  return null;
}

function checks(row, listing) {
  return [
    listing,
    row.style && `the project is in the ${row.style} style`,
    STYLE_IMPOSING.includes(nameOf(row.detect)) &&
      'principles.md "Project first" allows a style-imposing tool here',
    row.account === "paid" && "no free row covers the concern",
  ].filter(Boolean);
}

const pointerKey = (row) => JSON.stringify([row.concern, row.id, row.pointer]);

function notOffered(row, { off, uncertain, platform }) {
  if (off.includes(row.id)) return "installed, turned off";
  if (Object.hasOwn(uncertain, row.id)) return "installed from another marketplace (see uncertain)";
  if (!row.pointer) return "not installed, no install page";
  if (!row.platforms.includes(OS[platform] ?? platform))
    return "not installed, not for this operating system";
  return null;
}

function place(row, choice, context) {
  const { installed, reachable, shipped } = context;
  const drop = (why) => {
    choice.dropped[why] ??= [];
    choice.dropped[why].push(row.id);
  };
  const shown = (check, more) => ({
    id: row.id,
    rank: row.rank,
    kind: row.kind,
    ...(row.account !== "none" && { account: row.account }),
    ...(row.status !== "confirmed" && { status: row.status }),
    ...(!shipped.has(pointerKey(row)) && { source: "team file" }),
    ...more,
    ...(check.length && { check }),
  });
  const use = (listing) =>
    choice.use.push(
      shown(
        checks(row, listing),
        row.account !== "none" && reachable[row.id] == null && { may_need_sign_in: true },
      ),
    );
  const offer = (listing) => {
    const why = notOffered(row, context);
    if (why) drop(why);
    else choice.offer.push(shown(checks(row, listing), { pointer: row.pointer }));
  };

  const why = excluded(row, context);
  if (why) {
    drop(why);
    return;
  }
  const bySession = installed === null || row.kind === "tool";
  const present = bySession || installed.includes(row.id);
  if (present && !(reachable[row.id] ?? true)) drop("installed, not connected");
  else if (present) use(bySession && "this session's own tool and skill listing has it");
  if (row.kind === "tool" || (present && installed !== null)) return;
  offer(installed === null && "this session's own tool and skill listing does not have it");
}

export function routeChoices(
  rows,
  { bundled, installed, off = [], reachable = {}, uncertain = {}, stack, accountTools, platform },
) {
  const shipped = new Set(bundled.map(pointerKey));
  const context = { installed, off, reachable, uncertain, stack, accountTools, platform, shipped };
  const out = {};
  for (const row of rows.toSorted((a, b) => a.rank - b.rank)) {
    out[row.concern] ??= { use: [], offer: [], dropped: {} };
    place(row, out[row.concern], context);
  }
  return out;
}
