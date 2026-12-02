export const STOP_REASONS = Object.freeze(["intent", "design", "security", "cost", "none"]);
export const PERSON_REASONS = Object.freeze(STOP_REASONS.filter((code) => code !== "none"));

const LANE = /^[a-z][a-z0-9-]{0,63}$/;

export function stopReason(code) {
  if (!STOP_REASONS.includes(code)) {
    throw new Error(`stop reason \`${code}\` is not one of ${STOP_REASONS.join(", ")}`);
  }
  return code;
}

export const isPersonReason = (code) => PERSON_REASONS.includes(code);

export function reasonMarker(lane, code) {
  if (!LANE.test(String(lane))) {
    throw new Error(`stop reason lane \`${lane}\` is not a lowercase lane name`);
  }
  return `<!-- stop-reason lane=${lane} reason=${stopReason(code)} -->`;
}

export const reasonLine = (code) => `Reason: \`${stopReason(code)}\``;

export function personReasonLines(lane, code) {
  if (!isPersonReason(code)) {
    throw new Error(`stop reason \`${code}\` never hands work to a person`);
  }
  return [reasonMarker(lane, code), reasonLine(code)];
}

const MARKER = /^<!-- stop-reason lane=([a-z][a-z0-9-]{0,63}) reason=([a-z]+) -->$/m;

export function parseReason(body) {
  const match = MARKER.exec(String(body ?? ""));
  return match && STOP_REASONS.includes(match[2]) ? { lane: match[1], reason: match[2] } : null;
}

/**
 * Why a producer set needs-human: a person reason, or `workflow` for a hold
 * that guards only against our own actors, which stops holding where its
 * consumer's own-actor switch is off. A needs-human with no marker holds.
 */
export const HOLD_REASONS = Object.freeze([...PERSON_REASONS, "workflow"]);

export function holdReasonMarker(lane, code) {
  if (!LANE.test(String(lane))) {
    throw new Error(`hold reason lane \`${lane}\` is not a lowercase lane name`);
  }
  if (!HOLD_REASONS.includes(code)) {
    throw new Error(`hold reason \`${code}\` is not one of ${HOLD_REASONS.join(", ")}`);
  }
  return `<!-- needs-human lane=${lane} reason=${code} -->`;
}

const HOLD_MARKER = /^<!-- needs-human lane=([a-z][a-z0-9-]{0,63}) reason=([a-z]+) -->$/m;

export function parseHoldReason(body) {
  const match = HOLD_MARKER.exec(String(body ?? ""));
  return match && HOLD_REASONS.includes(match[2]) ? { lane: match[1], reason: match[2] } : null;
}

/**
 * Whether `label` stands only for workflow reasons: one of our own actors
 * (`isOurs`) added it last, and every hold-reason marker our actors wrote since
 * its last removal reads `workflow`, with at least one. Only a marker on a
 * comment's first line counts, so model text a comment relays below its own
 * marker cannot supply one. A person's add, an unmarked add, or any other
 * reason in that span (a comment whose time does not read counts as in it)
 * holds, and so does a person reason on any line of our comments there: a
 * producer whose first line another contract fixes (an escalation marker)
 * writes its person reason lower, and a copied one can only hold. `events`
 * are in time order.
 */
export function workflowOnlyHold({ label, events, comments, isOurs }) {
  const named = (event, kind) => event?.event === kind && event.label?.name === label;
  const added = (events ?? []).filter((event) => named(event, "labeled")).at(-1);
  if (!added || !isOurs(added.actor)) {
    return false;
  }
  const since = Math.max(Number.NEGATIVE_INFINITY, ...(events ?? []).filter((event) => named(event, "unlabeled")).map((event) => Date.parse(event.created_at)).filter(Number.isFinite));
  const bodies = (comments ?? []).filter((comment) => isOurs(comment?.user) && !(Date.parse(comment.updated_at ?? comment.created_at) <= since)).map((comment) => String(comment.body ?? ""));
  if (bodies.some(namesPersonReason)) {
    return false;
  }
  const reasons = bodies.map((body) => parseHoldReason(body.split(/\r?\n/, 1)[0])?.reason).filter(Boolean);
  return reasons.length > 0 && reasons.every((reason) => reason === "workflow");
}

const ANY_HOLD_MARKER = new RegExp(HOLD_MARKER.source, "gm");
const ANY_STOP_MARKER = new RegExp(MARKER.source, "gm");
const namesPersonReason = (body) => {
  const text = body.replaceAll("\r", "");
  return [...text.matchAll(ANY_HOLD_MARKER), ...text.matchAll(ANY_STOP_MARKER)].some(([, , reason]) => PERSON_REASONS.includes(reason));
};
