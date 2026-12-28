import { fromRest, pathLifters } from "./approving-reviews.mjs";
import { isSha } from "./github-syntax.mjs";
import { switchOn } from "./hold-switches.mjs";
import { labelHolds } from "./label-holds.mjs";
import { newestPin, PIN_RE, pinHold, pinLine, pinOffNote, withPinEdit } from "./pin-holds.mjs";

export function unblockStops(statuses) {
  if (!Array.isArray(statuses)) {
    throw new Error("the head's statuses are not a list");
  }
  const seen = new Set();
  const stops = [];
  for (const status of statuses) {
    const context = status?.context;
    if (
      typeof context !== "string" ||
      !context.startsWith("pr-unblock/") ||
      status?.creator?.login !== "github-actions[bot]" ||
      seen.has(context)
    ) {
      continue;
    }
    seen.add(context);
    if (status.state === "failure" || status.state === "error") {
      stops.push({
        context,
        state: status.state,
        description: String(status.description ?? "").replaceAll(/[\t\r\n]/g, " "),
      });
    }
  }
  return stops;
}

export function switchHold(pull, { appId, enabled, repoEnabled, items = null } = {}) {
  const id = Number(appId);
  if (!/^[1-9][0-9]*$/.test(String(appId))) {
    return null;
  }
  const app = pull?.user?.type === "Bot" && pull?.user?.id === id;
  const pin = app || !Array.isArray(items) ? undefined : newestPin(items, true);
  if (!app && (pin === undefined || !PIN_RE.test(pinLine(pin)))) {
    return null;
  }
  if (enabled === "true" && repoEnabled === "true") {
    return null;
  }
  const switched =
    "the lanes kill switch is on (AUTOMATION_LANES_ENABLED or AUTOMATION_LANES_REPO_ENABLED is not 'true')";
  return app
    ? `#${pull.number}: ${switched}, so no lanes App pull request merges; it merges once both read 'true' and ci-status is re-run, which the lost-runs reconciler does when this is the run's only failure.`
    : `#${pull.number}: ${switched}, and the lanes App armed this pull request (its newest pin record is a pin), so it does not merge; it leaves the merge queue — re-enable auto-merge or re-queue once both read 'true' and pr-verify still passes its head.`;
}

export function queueHolds({ pull, tracker = null, lanes = {} } = {}) {
  const head = pull?.head?.sha;
  if (!Number.isInteger(pull?.number) || typeof head !== "string") {
    throw new Error("the pull request does not read");
  }
  return [...labelHolds(pull.labels, tracker, pull.number), switchHold(pull, lanes)].filter(
    Boolean,
  );
}

export async function queuedPinHold(
  { pull, comments, reviews, appId, pinHolds = false, notes = null } = {},
  github,
) {
  const head = pull?.head?.sha;
  if (
    !Number.isInteger(pull?.number) ||
    !isSha(head) ||
    !/^[1-9][0-9]*$/.test(String(appId)) ||
    !Array.isArray(comments) ||
    !Array.isArray(reviews)
  ) {
    return null;
  }
  const lanes = pull?.user?.type === "Bot" && pull?.user?.id === Number(appId);
  const reviewed = reviews.map(fromRest);
  const items = await withPinEdit(github, [...comments.map(fromRest), ...(lanes ? reviewed : [])], {
    unpins: !lanes,
  });
  const pin = newestPin(items, !lanes);
  if (pin === undefined || !("lastEditedAt" in pin)) {
    return null;
  }
  const held = pinHold(items, head, { unpins: !lanes });
  const people = new Set(reviewed.filter(({ isUser }) => isUser).map(({ userId }) => userId));
  if (held === null || pathLifters(reviewed, people, head).length) {
    return null;
  }
  if (!switchOn(pinHolds)) {
    notes?.push(pinOffNote(pull.number, held));
    return null;
  }
  return `#${pull.number}: ${held}.`;
}
