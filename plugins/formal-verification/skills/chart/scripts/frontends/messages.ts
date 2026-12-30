import { EC, type Message, type Part, type TraceState } from "../ir.ts";
import { linesOf, parseState } from "./dot.ts";

const START = /@!@!@STARTMSG (\d+):(\d+) @!@!@$/;
const END = /^@!@!@ENDMSG \d+ @!@!@$/;

const isCutMarker = (lastLine: string) => lastLine.startsWith("@!@!@");

function cutMessage(open: Message[]) {
  for (let i = open.length - 1; i > 0 && !open[i].body.length; i--) open[i - 1].body.pop();
  return open[0]?.body.length ? open[0] : undefined;
}

function* withoutCutLine(lines: Iterable<string>): Generator<string> {
  let held: string | undefined;
  for (const line of lines) {
    if (held !== undefined) yield held;
    held = line;
  }
  if (held && !isCutMarker(held)) yield held;
}

const startOf = (line: string) => {
  const start = START.exec(line);
  if (!start) return undefined;
  const message: Message = { code: Number(start[1]), level: Number(start[2]), body: [] };
  if (start.index) message.beforeMarker = line.slice(0, start.index);
  return message;
};

export function* readMessages(tlcOut: string | Iterable<string>): Generator<Part> {
  const open: Message[] = [];
  for (const line of withoutCutLine(linesOf(tlcOut))) {
    const message = startOf(line);
    if (message) {
      open.at(-1)?.body.push(message);
      open.push(message);
    } else if (END.test(line)) {
      const done = open.pop();
      if (done && !open.length) yield done;
    } else if (open.length) open[open.length - 1].body.push(line);
    else yield line;
  }
  const cut = cutMessage(open);
  if (cut) yield cut;
}

export const textOf = ({ body }: Message) =>
  body.filter((part) => typeof part === "string").join("\n");

export const actionOf = (m: Message) => /^\d+: (?:Back to state: )?<([^\s>]+)/.exec(textOf(m))?.[1];

export const messageState = (m: Message) => {
  const lines = textOf(m).split("\n");
  const body: string[] = [];
  for (let i = 1; i < lines.length && lines[i].trim(); i++) body.push(lines[i]);
  return parseState(body.join("\n"));
};

export const traceStateOf = (m: Message): TraceState | undefined => {
  const action = m.code === EC.TLC_STATE_PRINT2 ? actionOf(m) : undefined;
  if (action !== undefined) return { action, vars: messageState(m) };
  if (m.code === EC.TLC_INVARIANT_VIOLATED_INITIAL || m.code === EC.TLC_PROPERTY_VIOLATED_INITIAL)
    return { action: "", vars: messageState(m) };
  return undefined;
};
