import process from "node:process";
import { StringDecoder } from "node:string_decoder";

const TIMEOUT_KINDS = new Set(["idle", "deadline"]);

function validateOptions({ timeoutKind, timeoutMs, maxBytes, stopWhen }) {
  if (!TIMEOUT_KINDS.has(timeoutKind)) {
    throw new RangeError(
      `readStdinBounded: timeoutKind must be "idle" or "deadline", got ${JSON.stringify(timeoutKind)}`,
    );
  }
  if (typeof timeoutMs !== "number" || !Number.isFinite(timeoutMs) || timeoutMs <= 0) {
    throw new RangeError(
      `readStdinBounded: timeoutMs must be a positive finite number, got ${JSON.stringify(timeoutMs)}`,
    );
  }
  if (typeof maxBytes !== "number" || !Number.isInteger(maxBytes) || maxBytes <= 0) {
    throw new RangeError(
      `readStdinBounded: maxBytes must be a positive integer, got ${JSON.stringify(maxBytes)}`,
    );
  }
  if (stopWhen !== undefined && typeof stopWhen !== "function") {
    throw new TypeError("readStdinBounded: stopWhen must be a function when provided");
  }
}

function matchesStop(stopWhen, text) {
  if (!stopWhen) return false;
  try {
    return Boolean(stopWhen(text));
  } catch {
    return false;
  }
}

function detachStream(stream, onData, onEnd, onError) {
  stream.off("data", onData);
  stream.off("end", onEnd);
  stream.off("error", onError);
  if (typeof stream.pause === "function") stream.pause();
  if (typeof stream.unref === "function") stream.unref();
}

export function readStdinBounded({
  stream = process.stdin,
  timeoutKind,
  timeoutMs,
  maxBytes,
  stopWhen,
} = {}) {
  validateOptions({ timeoutKind, timeoutMs, maxBytes, stopWhen });

  return new Promise((resolve) => {
    const decoder = new StringDecoder("utf8");
    let text = "";
    let bytes = 0;
    let settled = false;
    let timer;

    const finish = (result) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      detachStream(stream, onData, onEnd, onError);
      resolve(result);
    };

    const armTimer = () => {
      clearTimeout(timer);
      timer = setTimeout(() => {
        finish({ status: "stalled", text: text + decoder.end(), bytes });
      }, timeoutMs);
    };

    const onData = (chunk) => {
      if (settled) return;
      const buf = typeof chunk === "string" ? Buffer.from(chunk, "utf8") : chunk;
      bytes += buf.length;
      if (bytes > maxBytes) {
        finish({ status: "oversized", text: "", bytes });
        return;
      }
      text += decoder.write(buf);
      if (matchesStop(stopWhen, text)) {
        finish({ status: "complete", text: text + decoder.end(), bytes });
        return;
      }
      if (timeoutKind === "idle") armTimer();
    };

    const onEnd = () => finish({ status: "complete", text: text + decoder.end(), bytes });
    const onError = (error) => finish({ status: "error", text: "", bytes, error });

    armTimer();
    stream.on("data", onData);
    stream.on("end", onEnd);
    stream.on("error", onError);
    if (typeof stream.resume === "function") stream.resume();
  });
}
