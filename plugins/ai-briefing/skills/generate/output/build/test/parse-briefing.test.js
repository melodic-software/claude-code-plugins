import assert from "node:assert/strict";
import { mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import test from "node:test";

import { parseBriefing } from "../lib/parse-briefing.js";

async function withBriefing(markdown, run) {
  const dir = await mkdtemp(path.join(tmpdir(), "ai-briefing-"));
  const briefingPath = path.join(dir, "meeting.md");
  await writeFile(briefingPath, markdown, "utf-8");
  try {
    return await run(briefingPath);
  } finally {
    await rm(dir, { force: true, recursive: true });
  }
}

test("parseBriefing strips metadata labels from bold header fields", async () => {
  await withBriefing(
    `# AI Briefing - Meeting #21

**Window:** 2026-05-01T00:00:00Z -> 2026-05-08T00:00:00Z (~7d)
**Sources:** 12 items across 3 feeds

## OpenAI
### HIGH
- **New model**: Useful launch detail. - https://example.com/model
`,
    async (briefingPath) => {
      const briefing = await parseBriefing(briefingPath);

      assert.equal(briefing.meta.meetingNumber, 21);
      assert.equal(briefing.meta.window, "2026-05-01T00:00:00Z -> 2026-05-08T00:00:00Z (~7d)");
      assert.equal(briefing.meta.sourcesLine, "12 items across 3 feeds");
    },
  );
});

test("parseBriefing tolerates malformed URLs in bullet sources", async () => {
  await withBriefing(
    `# AI Briefing - Meeting #21

**Window:** 2026-05-01T00:00:00Z -> 2026-05-08T00:00:00Z (~7d)
**Sources:** 1 item across 1 feed

## OpenAI
### HIGH
- **Bad URL item**: should not crash build. - github.com/org/repo
  - not-a-url
`,
    async (briefingPath) => {
      const briefing = await parseBriefing(briefingPath);
      assert.equal(briefing.meta.meetingNumber, 21);
    },
  );
});

test("parseBriefing names a briefing without a level-2 heading", async () => {
  await withBriefing(
    "# AI Briefing - Meeting #21\n\n- **News**: no section.\n",
    async (briefingPath) => {
      await assert.rejects(parseBriefing(briefingPath), {
        message: `${briefingPath} has no level-2 heading, so it has no news to show.`,
      });
    },
  );
});
