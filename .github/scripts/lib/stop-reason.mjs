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

export function workflowOnlyHold({ label, events, comments, isOurs }) {
  const named = (event, kind) => event?.event === kind && event.label?.name === label;
  const added = (events ?? []).filter((event) => named(event, "labeled")).at(-1);
  if (!added || !isOurs(added.actor)) {
    return false;
  }
  const since = Math.max(
    Number.NEGATIVE_INFINITY,
    ...(events ?? [])
      .filter((event) => named(event, "unlabeled"))
      .map((event) => Date.parse(event.created_at))
      .filter(Number.isFinite),
  );
  const bodies = (comments ?? [])
    .filter(
      (comment) =>
        isOurs(comment?.user) && !(Date.parse(comment.updated_at ?? comment.created_at) <= since),
    )
    .map((comment) => String(comment.body ?? ""));
  if (bodies.some(namesPersonReason)) {
    return false;
  }
  const reasons = bodies
    .map((body) => parseHoldReason(body.split(/\r?\n/, 1)[0])?.reason)
    .filter(Boolean);
  return reasons.length > 0 && reasons.every((reason) => reason === "workflow");
}

const ANY_HOLD_MARKER = new RegExp(HOLD_MARKER.source, "gm");
const ANY_STOP_MARKER = new RegExp(MARKER.source, "gm");
const namesPersonReason = (body) => {
  const text = body.replaceAll("\r", "");
  return [...text.matchAll(ANY_HOLD_MARKER), ...text.matchAll(ANY_STOP_MARKER)].some(
    ([, , reason]) => PERSON_REASONS.includes(reason),
  );
};
