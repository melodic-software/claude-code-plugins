import { rmSync } from "node:fs";
import { join } from "node:path";
import { readState, writeState } from "./state-file.mjs";

const file = (dataDir, product) => join(dataDir, "breaker", `${product}.json`);

export const readBreaker = (dataDir, product) => readState(file(dataDir, product));

export function openBreaker(dataDir, product, { failureClass, reason, now, resetAt, cooldownHours }) {
  const state = {
    product,
    class: failureClass,
    reason,
    opened_at: new Date(now).toISOString(),
    next_trial_at: resetAt ?? new Date(now + cooldownHours * 3_600_000).toISOString(),
  };
  writeState(file(dataDir, product), state);
  return state;
}

export const closeBreaker = (dataDir, product) => rmSync(file(dataDir, product), { force: true });

/** @returns the open state while its next trial is still ahead, else null. */
export function blockedBy(dataDir, product, now) {
  const state = readBreaker(dataDir, product);
  return state && Date.parse(state.next_trial_at) > now ? state : null;
}

/** @returns {{ open: boolean, reason: string | null, reset_at: string | null }} */
export function breakerStatus(dataDir, product, now) {
  const state = blockedBy(dataDir, product, now);
  return state
    ? { open: true, reason: state.reason ?? null, reset_at: state.next_trial_at ?? null }
    : { open: false, reason: null, reset_at: null };
}
