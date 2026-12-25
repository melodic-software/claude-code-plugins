import type { EngineInterface } from "claude-code";

export const stats = {
  renders: 0,
  roomSends: 0,
  valueOnly: 0,
  chars: 0,
  buildMs: 0,
  maxBuildMs: 0,
  askMs: 0,
};
const pending: string[] = [];
const perMinute = new Map<number, number>();

export function note(line: string): void {
  pending.push(line);
  if (pending.length > 200) pending.shift();
}

export function messageOf(error: unknown): string {
  return error instanceof Error ? error.message : String(error);
}

export function failed(piece: string, what: string, error: unknown): void {
  note(`the ${piece} piece's ${what} failed: ${messageOf(error)}`);
}

const failedBefore = new Set<string>();
export function failedOnce(piece: string, what: string, error: unknown): void {
  if (failedBefore.has(`${piece} ${what}`)) return;
  failedBefore.add(`${piece} ${what}`);
  failed(piece, what, error);
}

export function countValueOnly(ms: number): void {
  stats.valueOnly += 1;
  const minute = Math.floor(ms / 60_000);
  perMinute.set(minute, (perMinute.get(minute) ?? 0) + 1);
  for (const key of perMinute.keys()) if (key < minute - 59) perMinute.delete(key);
}

export function busiestMinute(ms: number): number {
  const minute = Math.floor(ms / 60_000);
  let most = 0;
  for (const [key, count] of perMinute) if (key >= minute - 59) most = Math.max(most, count);
  return most;
}

export function flush($: EngineInterface): void {
  for (const line of pending.splice(0)) $.ui.log(`bedroom: ${line}`, { to: "debug" });
}
