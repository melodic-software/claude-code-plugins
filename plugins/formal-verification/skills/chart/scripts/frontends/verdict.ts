import { EC, type Message, type Part } from "../ir.ts";
import { textOf } from "./messages.ts";

export type Break =
  { kind: "deadlock" } | { kind: "temporal" } | { kind: "invariant" | "property"; name: string };

const NAMED = new Map<number, ["invariant" | "property", RegExp]>([
  [EC.TLC_INVARIANT_VIOLATED_INITIAL, ["invariant", /^Invariant (.+) is violated by the initial/]],
  [EC.TLC_INVARIANT_VIOLATED_BEHAVIOR, ["invariant", /^Invariant (.+) is violated\.$/m]],
  [EC.TLC_PROPERTY_VIOLATED_INITIAL, ["property", /^Property (.+) is violated by the initial/]],
  [EC.TLC_ACTION_PROPERTY_VIOLATED_BEHAVIOR, ["property", /^Action property (.+) is violated\.$/m]],
]);

const DISTINCT = new Map<number, RegExp>([
  [EC.TLC_INIT_GENERATED1, /(\d+) distinct states? generated/],
  [EC.TLC_INIT_GENERATED2, /with (\d+) of them distinct/],
  [EC.TLC_STATS, /(\d+) distinct states found/],
]);

const breakOf = (m: Message): Break | undefined => {
  if (m.code === EC.TLC_DEADLOCK_REACHED) return { kind: "deadlock" };
  if (m.code === EC.TLC_TEMPORAL_PROPERTY_VIOLATED) return { kind: "temporal" };
  const named = NAMED.get(m.code);
  const name = named?.[1].exec(textOf(m))?.[1];
  return named && name ? { kind: named[0], name } : undefined;
};

export function readVerdict(messages: Iterable<Part>) {
  let broke: Break | undefined;
  let distinct = 0;
  let initial = 0;
  let symmetry = false;
  for (const m of messages) {
    if (typeof m === "string") continue;
    symmetry ||= m.code === EC.TLC_FEATURE_UNSUPPORTED_LIVENESS_SYMMETRY;
    const count = DISTINCT.get(m.code)?.exec(textOf(m));
    if (count) distinct = Math.max(distinct, Number(count[1]));
    if (m.code === EC.TLC_INIT_GENERATED1 || m.code === EC.TLC_INIT_GENERATED2)
      initial = Number(/(\d+) (?:distinct )?states? generated/.exec(textOf(m))?.[1] ?? 0);
    broke ??= breakOf(m);
  }
  return { broke, distinct, initial, symmetry };
}
