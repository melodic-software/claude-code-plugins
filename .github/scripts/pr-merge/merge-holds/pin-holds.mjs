import { APPROVAL_LIFTS } from "./approving-reviews.mjs";
import { COMMENT_EDITED_QUERY, unedited } from "./comment-edits.mjs";
import { escapeAnnotation } from "./github-syntax.mjs";
import { LANES_APP_LOGIN } from "./pull-request-authors.mjs";

export const PIN_RE = /^<!-- babysit-merge-pin sha=([0-9a-f]{40})(?: rung=(C2|C3))? -->$/;
export const UNPIN_RE = /^<!-- babysit-merge-unpin sha=([0-9a-f]{40}) -->$/;

export const pinOffNote = (number, held) =>
  `#${number}: pin holds are off (merge.pin-hold), so nothing holds it for this: ${escapeAnnotation(held)}.`;

export function pinHold(items, head, { unpins = false } = {}) {
  const pin = newestPin(items, unpins);
  if (pin === undefined) {
    return null;
  }
  const again = `${APPROVAL_LIFTS}, or the unattended merge path pins this head when it enqueues it; then re-queue`;
  const unpin = UNPIN_RE.test(pinLine(pin));
  if (!unedited(pin)) {
    return `the lanes App's newest ${unpin ? "unpin" : "pin"} comment was edited, or its edit time did not read, so the head its arm judged does not read; ${again}`;
  }
  if (unpin) {
    return null;
  }
  const sha = PIN_RE.exec(pinLine(pin))[1];
  return sha === head
    ? null
    : `its head is not ${sha}, the head the lanes App pinned when it armed auto-merge, so the arm's checks never judged this head; ${again}`;
}

export const pinLine = (item) => item.body.split("\n", 1)[0].replace(/\r$/, "");
export const newestPin = (items, unpins) =>
  items
    .filter(
      (item) =>
        item.login === LANES_APP_LOGIN &&
        (PIN_RE.test(pinLine(item)) || (unpins && UNPIN_RE.test(pinLine(item)))),
    )
    .sort((a, b) => a.at.localeCompare(b.at))
    .at(-1);

export async function withPinEdit(github, items, { unpins = false } = {}) {
  const pin = newestPin(items, unpins);
  if (pin === undefined || typeof pin.nodeId !== "string" || !pin.nodeId) {
    return items;
  }
  let node;
  try {
    node = (
      await github("POST", "/graphql", {
        query: COMMENT_EDITED_QUERY,
        variables: { id: pin.nodeId },
      })
    )?.data?.node;
  } catch {
    return items;
  }
  if (!node || typeof node !== "object" || !("lastEditedAt" in node)) {
    return items;
  }
  return items.map((item) => (item === pin ? { ...item, lastEditedAt: node.lastEditedAt } : item));
}
