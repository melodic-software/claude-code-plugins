import { isSha } from "./github-syntax.mjs";

export const fromRest = (row) => ({
  id: row?.id,
  login: String(row?.user?.login ?? ""),
  userId: row?.user?.id,
  state: row?.state,
  commitId: row?.commit_id,
  isUser: row?.user?.type === "User",
  association: row?.author_association,
  at: String(row?.submitted_at ?? row?.created_at ?? ""),
  body: String(row?.body ?? ""),
  nodeId: row?.node_id,
});

export const APPROVAL_LIFTS =
  "an approving review of this head by a person on the trusted-actor list lifts it";
export const APPROVAL_CARRIES = `${APPROVAL_LIFTS}, and the approval carries over later merges that bring only the base's changes; then re-run ci-status`;

const reviewKey = (value) =>
  typeof value === "string" ? value : Number.isSafeInteger(value) ? String(value) : null;

export function autoDismissed(events) {
  const found = new Map();
  const revoked = new Set();
  for (const e of Array.isArray(events) ? events : []) {
    if (e?.event !== "review_dismissed") continue;
    const d = e.dismissed_review;
    const id = reviewKey(d?.review_id);
    if (id === null) continue;
    const stale =
      d?.state === "approved" &&
      d.dismissal_message === null &&
      e.actor?.type === "Bot" &&
      isSha(d.dismissal_commit_id);
    if (stale && !found.has(id)) found.set(id, d.dismissal_commit_id);
    else revoked.add(id);
  }
  for (const id of revoked) found.delete(id);
  return found;
}

export function liftsOf(reviews, humans, dismissed = new Map()) {
  const newest = new Map();
  for (const r of reviews ?? []) {
    if (
      !r?.isUser ||
      !humans.has(r.userId) ||
      !["APPROVED", "CHANGES_REQUESTED", "DISMISSED"].includes(r.state)
    )
      continue;
    const made = Date.parse(r.at);
    if (Number.isFinite(made) && (!newest.has(r.userId) || made >= newest.get(r.userId).made))
      newest.set(r.userId, { ...r, made });
  }
  return [...newest.values()].flatMap((r) => {
    const key = reviewKey(r.id);
    const restored = r.state === "DISMISSED" && key ? (dismissed.get(key) ?? null) : null;
    if (!isSha(r.commitId) || (r.state !== "APPROVED" && restored === null)) return [];
    return [{ login: r.login, sha: r.commitId, dismissal: restored }];
  });
}

export function byLogin(a, b) {
  if (a === b) return 0;
  return a < b ? -1 : 1;
}

export function pathLifters(items, humans, head) {
  const newest = new Map();
  for (const item of items) {
    if (!item.isUser || !humans.has(item.userId) || item.commitId !== head) {
      continue;
    }
    if (!["APPROVED", "CHANGES_REQUESTED", "DISMISSED"].includes(item.state)) {
      continue;
    }
    if (!newest.has(item.userId) || item.at >= newest.get(item.userId).at) {
      newest.set(item.userId, item);
    }
  }
  return [...newest.values()]
    .filter(({ state }) => state === "APPROVED")
    .map(({ login }) => login)
    .sort(byLogin);
}

export const humansOf = (actors) =>
  new Set(
    actors
      .filter((actor) => actor?.kind === "human" && Number.isInteger(actor?.id))
      .map(({ id }) => id),
  );
