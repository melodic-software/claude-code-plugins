import type { EngineInterface } from "claude-code";
import { expect, test } from "claude-code/testing";

import { writeSnapshotFile } from "./snapshot-writer.js";

const LIMIT = 1 << 20;
const UNUSED_ENGINE = {} as unknown as EngineInterface;

test("size limit: the body is measured in UTF-8 bytes", async () => {
  const reason = async (text: string) => {
    const res = await writeSnapshotFile(UNUSED_ENGINE, "/snapshots/s.json", text);
    return res.status === "failed" ? res.reason : res.status;
  };
  for (const [char, bytes] of [
    ["a", 1],
    ["é", 2],
    ["→", 3],
    ["😀", 4],
    ["\ud800", 3],
    ["\udc00", 3],
  ] as const) {
    const atLimit = char.repeat(Math.floor(LIMIT / bytes)) + "a".repeat(LIMIT % bytes);
    expect(await reason(atLimit)).toBe(
      "body must be a JSON object whose captured_at is YYYY-MM-DDTHH:MM:SSZ",
    );
    expect(await reason(`${atLimit}a`)).toBe("body is over 1 MiB");
  }
});
